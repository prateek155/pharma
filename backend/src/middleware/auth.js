const jwt = require('jsonwebtoken');
const env = require('../config/env');
const { getFirebaseServices } = require('../config/firebase');
const repo = require('../db/repository');

/**
 * Verifies either a Firebase ID token (when Firebase Admin is configured)
 * or a signed PharmaHub JWT token issued by /api/auth/login.
 */
async function authenticate(req, res, next) {
  try {
    const authHeader = req.headers.authorization || '';
    const token = authHeader.startsWith('Bearer ')
      ? authHeader.slice(7).trim()
      : req.query.token
        ? String(req.query.token)
        : null;

    if (!token) {
      return res.status(401).json({ error: 'Authentication required.' });
    }

    let user = null;

    // 1. Try Firebase ID token first if Firebase Admin is initialized
    const { auth } = getFirebaseServices();
    if (auth && token.split('.').length === 3) {
      try {
        const decodedFirebase = await auth.verifyIdToken(token);
        user = await repo.findUserByFirebaseUid(decodedFirebase.uid);
        if (!user && decodedFirebase.email) {
          user = await repo.findUserByLoginIdOrEmail(decodedFirebase.email);
        }
      } catch (_) {
        // Fall through to backend JWT verification
      }
    }

    // 2. Verify backend-issued JWT
    if (!user) {
      const payload = jwt.verify(token, env.jwtSecret);
      user = await repo.findUserById(payload.sub);
    }

    if (!user || !user.is_active) {
      return res.status(401).json({ error: 'Invalid or deactivated account.' });
    }

    req.user = repo.sanitizeUser(user);
    return next();
  } catch (err) {
    return res.status(401).json({ error: 'Invalid or expired session token.' });
  }
}

function requireRole(...roles) {
  return (req, res, next) => {
    if (!req.user || !roles.includes(req.user.role)) {
      return res.status(403).json({ error: 'Forbidden: insufficient permissions.' });
    }
    return next();
  };
}

/**
 * Enforces the mandatory 24-hour password change rule BEFORE an owner
 * can add/modify any medicine, billing, or pharmacy data.
 */
function requirePasswordUpdated(req, res, next) {
  if (req.user.role !== 'owner') return next();
  if (!req.user.must_change_password) return next();

  const deadline = req.user.password_change_deadline
    ? new Date(req.user.password_change_deadline).getTime()
    : null;
  const expired = deadline ? Date.now() > deadline : false;

  return res.status(403).json({
    code: expired ? 'PASSWORD_DEADLINE_EXPIRED' : 'PASSWORD_CHANGE_REQUIRED',
    error: expired
      ? 'Your 24-hour password change deadline has expired. Change your password immediately to restore access.'
      : 'Please change your temporary password before adding or modifying any data.',
    deadline: req.user.password_change_deadline,
  });
}

/**
 * Ensures the pharmacy owner has completed their profile (email, license no.,
 * shop registration no., and uploaded encrypted .webp pharmacist photo)
 * before managing medicines or billing records.
 */
async function requireProfileCompleted(req, res, next) {
  if (req.user.role !== 'owner') return next();
  if (!req.user.pharmacy_id) {
    return res.status(403).json({ error: 'No pharmacy linked to this account.' });
  }
  const pharmacy = await repo.getPharmacyById(req.user.pharmacy_id);
  if (!pharmacy) {
    return res.status(404).json({ error: 'Pharmacy record not found.' });
  }
  if (!pharmacy.profile_completed) {
    return res.status(403).json({
      code: 'PROFILE_INCOMPLETE',
      error: 'Please complete your pharmacy profile (email, shop registration, license number & pharmacist photo) first.',
    });
  }
  req.pharmacy = pharmacy;
  return next();
}

/**
 * Enforces plan-based feature gating server-side.
 * If the pharmacy's current plan does not include `featureKey`, returns 403 FEATURE_LOCKED.
 */
function requireFeature(featureKey) {
  return async (req, res, next) => {
    try {
      if (req.user?.role !== 'owner') return next();
      if (!req.user.pharmacy_id) {
        return res.status(403).json({ error: 'No pharmacy linked to this account.' });
      }
      const pharmacy = req.pharmacy || (await repo.getPharmacyById(req.user.pharmacy_id));
      if (!pharmacy) return res.status(404).json({ error: 'Pharmacy record not found.' });
      const access = await repo.buildPharmacyAccessInfo(pharmacy);
      if (!access.enabledFeatures.includes(featureKey)) {
        return res.status(403).json({
          code: 'FEATURE_LOCKED',
          feature: featureKey,
          planCode: access.planCode,
          planName: access.planName,
          error: `This feature is not included in your current ${access.planName} plan. Contact Admin to upgrade.`,
        });
      }
      req.pharmacyAccess = access;
      return next();
    } catch (err) {
      return next(err);
    }
  };
}

module.exports = {
  authenticate,
  requireRole,
  requirePasswordUpdated,
  requireProfileCompleted,
  requireFeature,
};
