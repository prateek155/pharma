const express = require('express');
const bcrypt = require('bcryptjs');
const jwt = require('jsonwebtoken');
const { z } = require('zod');
const env = require('../config/env');
const { getFirebaseServices } = require('../config/firebase');
const repo = require('../db/repository');
const clinicRepo = require('../db/clinicRepository');
const { authenticate } = require('../middleware/auth');
const {
  checkOwnerLoginLock,
  recordOwnerFailedLogin,
  clearOwnerFailedLogin,
} = require('../services/authSecurityService');
const { sendPasswordResetEmail } = require('../services/emailService');

const router = express.Router();

const loginSchema = z.object({
  loginId: z.string().min(2).max(160),
  password: z.string().min(4).max(128),
  portal: z.enum(['super_admin', 'owner', 'clinic_owner']).optional(),
});

const changePasswordSchema = z.object({
  currentPassword: z.string().min(4).max(128).optional(),
  newPassword: z
    .string()
    .min(8, 'Password must be at least 8 characters')
    .max(128),
});

const forgotSchema = z.object({
  identifier: z.string().min(2).max(160),
});

const resetSchema = z.object({
  token: z.string().min(10),
  newPassword: z.string().min(8).max(128),
});

function issueJwt(user) {
  return jwt.sign(
    {
      sub: user.id,
      role: user.role,
      pharmacyId: user.pharmacy_id || null,
    },
    env.jwtSecret,
    { expiresIn: env.jwtExpiresIn }
  );
}

function formatWait(seconds) {
  const m = Math.floor(seconds / 60);
  const s = seconds % 60;
  return m > 0 ? `${m}m ${s}s` : `${s}s`;
}

router.post('/login', async (req, res, next) => {
  try {
    const parsed = loginSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: 'Invalid login credentials format.' });
    }
    const { loginId, password, portal } = parsed.data;
    const isAdminPortal = portal === 'super_admin';

    // Owner portal rate-limit check BEFORE looking up / verifying password (5 attempts -> 10 min wait)
    if (!isAdminPortal) {
      const lock = await checkOwnerLoginLock(loginId, req.ip);
      if (lock.locked) {
        return res.status(429).json({
          error: `Too many failed login attempts. Please wait ${formatWait(lock.retryAfterSeconds)} before trying again.`,
          code: 'LOGIN_LOCKED',
          retryAfterSeconds: lock.retryAfterSeconds,
        });
      }
    }

    const user = await repo.findUserByLoginIdOrEmail(loginId);

    if (!user || !user.is_active) {
      if (!isAdminPortal) {
        const fail = await recordOwnerFailedLogin(loginId, req.ip);
        if (fail.locked) {
          return res.status(429).json({
            error: `Maximum ${env.ownerLoginMaxAttempts} failed attempts reached. Account login locked for ${env.ownerLoginLockMinutes} minutes.`,
            code: 'LOGIN_LOCKED',
            retryAfterSeconds: fail.retryAfterSeconds,
          });
        }
        return res.status(401).json({
          error: `Invalid login ID or password. ${fail.remainingAttempts} attempt(s) remaining before 10-minute lock.`,
          remainingAttempts: fail.remainingAttempts,
        });
      }
      return res.status(401).json({ error: 'Invalid login ID or password.' });
    }

    const ok = await bcrypt.compare(password, user.password_hash);
    if (!ok) {
      if (user.role === 'owner' || user.role === 'clinic_owner') {
        const fail = await recordOwnerFailedLogin(loginId, req.ip);
        if (fail.locked) {
          return res.status(429).json({
            error: `Maximum ${env.ownerLoginMaxAttempts} failed attempts reached. Please wait ${env.ownerLoginLockMinutes} minutes before trying again.`,
            code: 'LOGIN_LOCKED',
            retryAfterSeconds: fail.retryAfterSeconds,
          });
        }
        return res.status(401).json({
          error: `Invalid login ID or password. ${fail.remainingAttempts} attempt(s) remaining before 10-minute lock.`,
          remainingAttempts: fail.remainingAttempts,
        });
      }
      return res.status(401).json({ error: 'Invalid login ID or password.' });
    }

    // Strict portal isolation: prevent cross-login between Pharmacy, Clinic/Lab & Admin
    if (portal && user.role !== portal) {
      const targetName =
        user.role === 'clinic_owner'
          ? 'Clinic & Lab'
          : user.role === 'owner'
            ? 'Pharmacy Owner'
            : 'Super Admin';
      return res.status(403).json({
        code: 'WRONG_PORTAL',
        error: `This account belongs to the ${targetName} portal. Please sign in on the correct portal.`,
      });
    }

    // Success -> clear failed attempts counter
    if (user.role === 'owner' || user.role === 'clinic_owner') {
      await clearOwnerFailedLogin(loginId, req.ip);
    }

    await repo.markUserLogin(user.id);
    const safeUser = repo.sanitizeUser(user);
    const pharmacy = safeUser.pharmacy_id ? await repo.getPharmacyById(safeUser.pharmacy_id) : null;
    const clinic = safeUser.clinic_id ? await clinicRepo.getClinicById(safeUser.clinic_id) : null;
    const token = issueJwt(safeUser);

    await repo.logAudit({
      pharmacyId: safeUser.pharmacy_id,
      actorId: safeUser.id,
      actorRole: safeUser.role,
      actorName: safeUser.full_name,
      action: 'LOGIN',
      entityType: 'user',
      entityId: safeUser.id,
      description: `${safeUser.full_name} (${safeUser.role}) logged in`,
      ipAddress: req.ip,
    });

    const deadlineMs = safeUser.password_change_deadline
      ? new Date(safeUser.password_change_deadline).getTime()
      : null;
    const access =
      safeUser.role === 'clinic_owner'
        ? await clinicRepo.buildClinicAccessInfo(clinic)
        : pharmacy
          ? await repo.buildPharmacyAccessInfo(pharmacy)
          : null;

    return res.json({
      token,
      user: safeUser,
      pharmacy: pharmacy
        ? { ...pharmacy, public_url: `https://${pharmacy.slug}.${env.appDomain}` }
        : null,
      clinic: clinic
        ? { ...clinic, public_url: `https://${clinic.slug}.${env.appDomain}` }
        : null,
      access,
      gates: {
        mustChangePassword: Boolean(safeUser.must_change_password),
        passwordDeadlineExpired: Boolean(safeUser.must_change_password && deadlineMs && Date.now() > deadlineMs),
        profileCompleted: pharmacy
          ? Boolean(pharmacy.profile_completed)
          : clinic
            ? Boolean(clinic.profile_completed)
            : true,
      },
    });
  } catch (err) {
    return next(err);
  }
});

router.get('/me', authenticate, async (req, res, next) => {
  try {
    const pharmacy = req.user.pharmacy_id
      ? await repo.getPharmacyById(req.user.pharmacy_id)
      : null;
    const clinic = req.user.clinic_id
      ? await clinicRepo.getClinicById(req.user.clinic_id)
      : null;
    const deadlineMs = req.user.password_change_deadline
      ? new Date(req.user.password_change_deadline).getTime()
      : null;
    const access =
      req.user.role === 'clinic_owner'
        ? await clinicRepo.buildClinicAccessInfo(clinic)
        : pharmacy
          ? await repo.buildPharmacyAccessInfo(pharmacy)
          : null;

    return res.json({
      user: req.user,
      pharmacy: pharmacy
        ? { ...pharmacy, public_url: `https://${pharmacy.slug}.${env.appDomain}` }
        : null,
      clinic: clinic
        ? { ...clinic, public_url: `https://${clinic.slug}.${env.appDomain}` }
        : null,
      access,
      gates: {
        mustChangePassword: Boolean(req.user.must_change_password),
        passwordDeadlineExpired: Boolean(req.user.must_change_password && deadlineMs && Date.now() > deadlineMs),
        profileCompleted: pharmacy
          ? Boolean(pharmacy.profile_completed)
          : clinic
            ? Boolean(clinic.profile_completed)
            : true,
      },
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/change-password', authenticate, async (req, res, next) => {
  try {
    const parsed = changePasswordSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid password.' });
    }

    const fullUser = await repo.findUserById(req.user.id);
    if (!fullUser) return res.status(404).json({ error: 'User not found.' });

    if (!fullUser.must_change_password) {
      if (!parsed.data.currentPassword) {
        return res.status(400).json({ error: 'Current password is required.' });
      }
      const match = await bcrypt.compare(parsed.data.currentPassword, fullUser.password_hash);
      if (!match) {
        return res.status(400).json({ error: 'Current password is incorrect.' });
      }
    }

    const updated = await repo.updateUserPassword(fullUser.id, parsed.data.newPassword);

    const { auth } = getFirebaseServices();
    if (auth && fullUser.firebase_uid) {
      await auth.updateUser(fullUser.firebase_uid, { password: parsed.data.newPassword }).catch(() => {});
    }

    await repo.logAudit({
      pharmacyId: updated.pharmacy_id,
      actorId: updated.id,
      actorRole: updated.role,
      actorName: updated.full_name,
      action: 'PASSWORD_CHANGED',
      entityType: 'user',
      entityId: updated.id,
      description: `${updated.full_name} updated account password`,
      ipAddress: req.ip,
    });

    return res.json({ message: 'Password updated successfully.', user: updated });
  } catch (err) {
    return next(err);
  }
});

router.post('/forgot-password', async (req, res, next) => {
  try {
    const parsed = forgotSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: 'Enter a valid login ID or registered email.' });
    }
    const user = await repo.findUserByLoginIdOrEmail(parsed.data.identifier);
    if (!user) {
      return res.json({
        message: 'If that account exists, a password reset email has been sent to the registered address.',
      });
    }
    const reset = await repo.createPasswordResetRequest(user.id);

    // Send real email to the user's registered email address
    const emailTo = user.email || (user.login_id?.includes('@') ? user.login_id : null);
    let emailStatus = { sent: false, mode: 'missing_email' };
    try {
      emailStatus = await sendPasswordResetEmail({
        to: emailTo,
        name: user.full_name,
        rawToken: reset.rawToken,
        expiresAt: reset.expiresAt,
      });
    } catch (mailErr) {
      console.error('[Email] Failed to send reset email:', mailErr.message);
      emailStatus = { sent: false, mode: 'smtp_error' };
    }

    await repo.logAudit({
      pharmacyId: user.pharmacy_id,
      actorId: user.id,
      actorRole: user.role,
      actorName: user.full_name,
      action: 'PASSWORD_RESET_REQUESTED',
      entityType: 'user',
      entityId: user.id,
      description: emailStatus.sent
        ? `Sent password reset email to ${emailTo}`
        : `Requested password reset token (${emailStatus.mode})`,
      ipAddress: req.ip,
    });

    return res.json({
      message: emailStatus.sent
        ? 'A password reset token has been sent to your registered email address.'
        : 'Password reset request processed. Please check your registered email (or configure SMTP in server .env).',
      emailSent: Boolean(emailStatus.sent),
      ...(env.devAuthMode && !env.isProduction
        ? { devResetToken: reset.rawToken, expiresAt: reset.expiresAt }
        : {}),
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/reset-password', async (req, res, next) => {
  try {
    const parsed = resetSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: 'Valid token and new password (min 8 chars) required.' });
    }
    const updated = await repo.consumePasswordResetToken(parsed.data.token, parsed.data.newPassword);
    if (!updated) {
      return res.status(400).json({ error: 'Invalid or expired reset token.' });
    }
    await repo.logAudit({
      pharmacyId: updated.pharmacy_id,
      actorId: updated.id,
      actorRole: updated.role,
      actorName: updated.full_name,
      action: 'PASSWORD_RESET_COMPLETED',
      entityType: 'user',
      entityId: updated.id,
      description: 'Reset password using verified token',
      ipAddress: req.ip,
    });
    return res.json({ message: 'Password reset successful. You can now log in.' });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
