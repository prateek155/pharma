const express = require('express');
const bcrypt = require('bcryptjs');
const { z } = require('zod');
const env = require('../config/env');
const {
  FEATURE_REGISTRY,
  STOREFRONT_TEMPLATES,
  VALID_TEMPLATE_IDS,
} = require('../config/featureRegistry');
const { getFirebaseServices } = require('../config/firebase');
const { CACHE_TTL, cacheGet, cacheSet, cacheDel } = require('../config/redis');
const repo = require('../db/repository');
const { authenticate, requireRole } = require('../middleware/auth');
const {
  readNotificationControl,
  writeNotificationControl,
} = require('../services/notificationControlService');
const { sendFcmNotification } = require('../services/fcmService');

const router = express.Router();
router.use(authenticate, requireRole('super_admin'));

const createPharmacySchema = z.object({
  name: z.string().min(2).max(160),
  ownerName: z.string().min(2).max(120),
  contactNo: z.string().min(6).max(30),
  city: z.string().min(2).max(100),
  state: z.string().min(2).max(100),
  email: z.string().trim().email('Please enter a valid owner email address.').max(160),
  password: z.string().min(6).max(128),
  planCode: z.string().max(40).optional(),
  planExpiresAt: z.string().optional().nullable(),
  customSlug: z.string().max(80).optional().nullable(),
  isPremiumSlug: z.boolean().optional(),
});

const subscriptionSchema = z.object({
  pharmacy_id: z.string().min(1),
  plan_name: z.string().min(2).max(80).default('Standard Monthly'),
  billing_month: z.string().regex(/^\d{4}-\d{2}$/),
  amount: z.number().nonnegative(),
  currency: z.string().default('INR'),
  status: z.enum(['PAID', 'PENDING', 'OVERDUE', 'WAIVED']).default('PAID'),
  payment_mode: z.enum(['UPI', 'BANK_TRANSFER', 'CASH', 'CARD', 'OTHER']).default('UPI'),
  reference_no: z.string().max(100).optional(),
  notes: z.string().max(400).optional(),
});

router.get('/dashboard', async (req, res, next) => {
  try {
    const months = Number(req.query.months || 6);
    return res.json(await repo.getSuperAdminDashboard(months));
  } catch (err) {
    return next(err);
  }
});

// Expiry Management across all pharmacies
router.get('/expiry', async (req, res, next) => {
  try {
    const days = req.query.days || 30;
    const items = await repo.getExpiringMedicines(days);
    return res.json({ days, items });
  } catch (err) {
    return next(err);
  }
});

// Complete Platform Report (JSON + downloadable CSV)
router.get('/reports/complete', async (req, res, next) => {
  try {
    const report = await repo.getCompletePlatformReport();
    if (String(req.query.format || '').toLowerCase() === 'csv') {
      const esc = (v) => `"${String(v ?? '').replace(/"/g, '""')}"`;
      const header = [
        'Pharmacy Name', 'Owner Name', 'Contact', 'Email', 'City', 'State',
        'Added Date', 'Shop Reg No', 'License No', 'Profile Complete',
        'Subdomain Status', 'Medicine Count', 'Total Stock Units',
        'Paid Subscription Revenue (INR)', 'App Notifications', 'WhatsApp Notifications',
      ];
      const lines = [header.map(esc).join(',')];
      for (const p of report.pharmacies) {
        lines.push([
          p.name, p.ownerName, p.contactNo, p.email, p.city, p.state,
          String(p.addedAt || '').slice(0, 10), p.shopRegistrationNo, p.licenseNo,
          p.profileCompleted ? 'Yes' : 'No', p.subdomainStatus,
          p.medicineCount, p.totalStockUnits, p.totalPaidSubscription,
          p.appNotificationsEnabled ? 'Allowed' : 'Off',
          p.whatsappNotificationsEnabled ? 'Allowed' : 'Off',
        ].map(esc).join(','));
      }
      res.setHeader('Content-Type', 'text/csv; charset=utf-8');
      res.setHeader('Content-Disposition', 'attachment; filename="pharmahub-complete-report.csv"');
      return res.send(lines.join('\n'));
    }
    return res.json(report);
  } catch (err) {
    return next(err);
  }
});

// Doctors Directory (Manual add + extracted across pharmacy bills)
router.get('/doctors', async (_req, res, next) => {
  try {
    const cacheKey = 'super-admin:doctors';
    const cached = await cacheGet(cacheKey);
    if (cached) return res.json({ doctors: cached, cached: true });
    const doctors = await repo.listDoctorsFromBills();
    await cacheSet(cacheKey, doctors, 300);
    return res.json({ doctors });
  } catch (err) {
    return next(err);
  }
});

const createDoctorSchema = z.object({
  doctorName: z.string().min(2).max(140),
  city: z.string().min(2).max(100),
  phone: z.string().min(6).max(30),
  specialization: z.string().min(2).max(120),
});

router.post('/doctors', async (req, res, next) => {
  try {
    const parsed = createDoctorSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid doctor details.' });
    }
    const doctor = await repo.createDoctor({
      ...parsed.data,
      createdBy: req.user.id,
    });
    await cacheDel('super-admin:doctors');
    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'DOCTOR_ADDED',
      entityType: 'doctor',
      entityId: doctor.id,
      description: `Added doctor "${doctor.doctorName}" (${doctor.specialization}, ${doctor.city})`,
      ipAddress: req.ip,
    });
    return res.status(201).json({ doctor });
  } catch (err) {
    return next(err);
  }
});

// Pharmacies (supports State & City filtering/sorting + pagination 20/50 per page)
router.get('/pharmacies', async (req, res, next) => {
  try {
    const result = await repo.listPharmaciesPaginated({
      page: req.query.page || 1,
      limit: req.query.limit || 20,
      state: req.query.state || '',
      city: req.query.city || '',
      status: req.query.status || '',
      search: req.query.search || '',
      sortBy: req.query.sortBy || 'created_at',
      sortDir: req.query.sortDir || 'desc',
    });
    return res.json(result);
  } catch (err) {
    return next(err);
  }
});

router.post('/pharmacies', async (req, res, next) => {
  try {
    const parsed = createPharmacySchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid pharmacy details.' });
    }
    const input = parsed.data;
    const normalizedEmail = input.email.trim().toLowerCase();

    // Optional Firebase Auth user creation when Firebase Admin is configured
    let firebaseUid = null;
    const { auth } = getFirebaseServices();
    if (auth) {
      try {
        const fbUser = await auth.createUser({
          email: normalizedEmail,
          password: input.password,
          displayName: input.ownerName,
        });
        await auth.setCustomUserClaims(fbUser.uid, { role: 'owner' });
        firebaseUid = fbUser.uid;
      } catch (err) {
        console.warn('[Firebase Auth] Skipped creating remote user:', err.message);
      }
    }

    const { pharmacy, owner } = await repo.createPharmacyWithOwner({
      name: input.name,
      ownerName: input.ownerName,
      contactNo: input.contactNo,
      city: input.city,
      stateName: input.state,
      email: normalizedEmail,
      loginId: normalizedEmail,
      password: input.password,
      firebaseUid,
      createdBy: req.user.id,
      planCode: input.planCode || 'starter_99',
      planExpiresAt: input.planExpiresAt || null,
      customSlug: input.customSlug || null,
      isPremiumSlug: Boolean(input.isPremiumSlug),
    });

    await repo.logAudit({
      pharmacyId: pharmacy.id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'PHARMACY_CREATED',
      entityType: 'pharmacy',
      entityId: pharmacy.id,
      description: `Added pharmacy "${pharmacy.name}" (${pharmacy.city}, ${pharmacy.state}) with login email "${owner.login_id}" and 24h forced password change`,
      metadata: { slug: pharmacy.slug, email: owner.email, loginId: owner.login_id, deadline: owner.password_change_deadline },
      ipAddress: req.ip,
    });

    return res.status(201).json({
      pharmacy: { ...pharmacy, public_url: `https://${pharmacy.slug}.${env.appDomain}` },
      owner,
      message: 'Pharmacy added. Owner must change password within 24 hours and complete profile before subdomain release.',
    });
  } catch (err) {
    return next(err);
  }
});

// Release or suspend public read-only subdomain
router.post('/pharmacies/:id/subdomain', async (req, res, next) => {
  try {
    const { action } = req.body || {};
    const pharmacy = await repo.getPharmacyById(req.params.id);
    if (!pharmacy) return res.status(404).json({ error: 'Pharmacy not found.' });

    if (action === 'RELEASE') {
      if (!pharmacy.profile_completed) {
        return res.status(400).json({
          error: 'Cannot release subdomain until the pharmacy owner completes their profile and uploads the mandatory pharmacist photo.',
        });
      }
      const updated = await repo.setSubdomainStatus(pharmacy.id, 'ACTIVE', req.user.id);
      await cacheDel(`public:pharmacy:${pharmacy.slug}`);
      await cacheDel(`public:medicines:${pharmacy.slug}`);
      await cacheDel(`owner:profile:${pharmacy.id}`);

      await repo.logAudit({
        pharmacyId: pharmacy.id,
        actorId: req.user.id,
        actorRole: req.user.role,
        actorName: req.user.full_name,
        action: 'SUBDOMAIN_RELEASED',
        entityType: 'pharmacy',
        entityId: pharmacy.id,
        description: `Released public read-only subdomain ${pharmacy.slug}.${env.appDomain}`,
        ipAddress: req.ip,
      });

      return res.json({
        pharmacy: { ...updated, public_url: `https://${updated.slug}.${env.appDomain}` },
        message: `Subdomain https://${updated.slug}.${env.appDomain} is now LIVE (read-only).`,
      });
    }

    if (action === 'SUSPEND') {
      const updated = await repo.setSubdomainStatus(pharmacy.id, 'SUSPENDED', req.user.id);
      await cacheDel(`public:pharmacy:${pharmacy.slug}`);
      await cacheDel(`public:medicines:${pharmacy.slug}`);
      await cacheDel(`owner:profile:${pharmacy.id}`);
      await repo.logAudit({
        pharmacyId: pharmacy.id,
        actorId: req.user.id,
        actorRole: req.user.role,
        actorName: req.user.full_name,
        action: 'SUBDOMAIN_SUSPENDED',
        entityType: 'pharmacy',
        entityId: pharmacy.id,
        description: `Suspended public subdomain ${pharmacy.slug}.${env.appDomain}`,
        ipAddress: req.ip,
      });
      return res.json({ pharmacy: updated, message: 'Subdomain suspended.' });
    }

    return res.status(400).json({ error: 'Invalid action. Use RELEASE or SUSPEND.' });
  } catch (err) {
    return next(err);
  }
});

// Admin updates pharmacy plan & manual expiry date
router.patch('/pharmacies/:id/plan', async (req, res, next) => {
  try {
    const planCode = String(req.body?.planCode || '').trim().toLowerCase();
    const planExpiresAt = req.body?.planExpiresAt || null;
    const plan = await repo.getPlanByCode(planCode);
    if (!plan) return res.status(404).json({ error: 'Selected plan does not exist.' });

    const updated = await repo.updatePharmacyPlan(req.params.id, { planCode: plan.code, planExpiresAt });
    if (!updated) return res.status(404).json({ error: 'Pharmacy not found.' });

    await cacheDel(`owner:profile:${updated.id}`);
    await cacheDel(`public:pharmacy:${updated.slug}`);
    await repo.logAudit({
      pharmacyId: updated.id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'PHARMACY_PLAN_UPDATED',
      entityType: 'pharmacy',
      entityId: updated.id,
      description: `Updated plan for "${updated.name}" to ${plan.name} (expires: ${updated.plan_expires_at || 'none'})`,
      ipAddress: req.ip,
    });
    return res.json({
      pharmacy: { ...updated, public_url: `https://${updated.slug}.${env.appDomain}` },
      access: await repo.buildPharmacyAccessInfo(updated),
      message: `Plan updated to ${plan.name}.`,
    });
  } catch (err) {
    return next(err);
  }
});

// Admin updates pharmacy public website template anytime
router.patch('/pharmacies/:id/template', async (req, res, next) => {
  try {
    const templateId = String(req.body?.templateId || '').trim();
    if (!VALID_TEMPLATE_IDS.has(templateId)) {
      return res.status(400).json({ error: 'Invalid storefront template ID.' });
    }
    const updated = await repo.updatePharmacyTemplate(req.params.id, templateId);
    if (!updated) return res.status(404).json({ error: 'Pharmacy not found.' });

    await cacheDel(`owner:profile:${updated.id}`);
    await cacheDel(`public:pharmacy:${updated.slug}`);
    await repo.logAudit({
      pharmacyId: updated.id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'STOREFRONT_TEMPLATE_UPDATED',
      entityType: 'pharmacy',
      entityId: updated.id,
      description: `Switched public website template for "${updated.name}" to "${templateId}"`,
      ipAddress: req.ip,
    });
    return res.json({
      pharmacy: { ...updated, public_url: `https://${updated.slug}.${env.appDomain}` },
      message: `Storefront template changed to ${templateId}.`,
    });
  } catch (err) {
    return next(err);
  }
});

// Admin assigns or changes pharmacy subdomain slug (e.g., premium domain)
router.patch('/pharmacies/:id/slug', async (req, res, next) => {
  try {
    const newSlug = String(req.body?.slug || '').trim();
    const isPremiumSlug = Boolean(req.body?.isPremiumSlug);
    const result = await repo.updatePharmacySlug(req.params.id, newSlug, isPremiumSlug);
    if (!result) return res.status(404).json({ error: 'Pharmacy not found.' });

    await cacheDel(`owner:profile:${result.pharmacy.id}`);
    await cacheDel(`public:pharmacy:${result.oldSlug}`);
    await cacheDel(`public:medicines:${result.oldSlug}`);
    await cacheDel(`public:pharmacy:${result.pharmacy.slug}`);
    await cacheDel(`public:medicines:${result.pharmacy.slug}`);

    await repo.logAudit({
      pharmacyId: result.pharmacy.id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'SUBDOMAIN_SLUG_CHANGED',
      entityType: 'pharmacy',
      entityId: result.pharmacy.id,
      description: `Changed subdomain for "${result.pharmacy.name}" from "${result.oldSlug}" to "${result.pharmacy.slug}"`,
      ipAddress: req.ip,
    });
    return res.json({
      pharmacy: { ...result.pharmacy, public_url: `https://${result.pharmacy.slug}.${env.appDomain}` },
      message: `Subdomain updated to ${result.pharmacy.slug}.${env.appDomain}`,
    });
  } catch (err) {
    return next(err);
  }
});

// Plans & Feature Access (Dynamic FEATURE_REGISTRY auto-exposes future features!)
router.get('/plans', async (_req, res, next) => {
  try {
    const plans = await repo.listPlans();
    return res.json({
      plans,
      featureRegistry: FEATURE_REGISTRY,
      templates: STOREFRONT_TEMPLATES,
    });
  } catch (err) {
    return next(err);
  }
});

const planUpdateSchema = z.object({
  name: z.string().min(2).max(80),
  price_monthly: z.coerce.number().min(0),
  description: z.string().max(400).optional(),
  features: z.array(z.string()).default([]),
  sort_order: z.coerce.number().int().optional(),
  adminPassword: z.string().min(1, 'Admin password is required to save plan changes.'),
});

async function verifyAdminPassword(userId, rawPassword) {
  const fullAdmin = await repo.findUserById(userId);
  if (!fullAdmin || fullAdmin.role !== 'super_admin') return false;
  return bcrypt.compare(String(rawPassword || ''), fullAdmin.password_hash);
}

router.post('/plans', async (req, res, next) => {
  try {
    const code = String(req.body?.code || '').trim().toLowerCase().replace(/[^a-z0-9_]/g, '_');
    if (!code || code.length < 2) {
      return res.status(400).json({ error: 'Valid plan code (min 2 chars) is required.' });
    }
    const parsed = planUpdateSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid plan details.' });
    }
    const ok = await verifyAdminPassword(req.user.id, parsed.data.adminPassword);
    if (!ok) {
      return res.status(401).json({
        code: 'INVALID_ADMIN_PASSWORD',
        error: 'Incorrect Super Admin password. Plan changes were not saved.',
      });
    }
    const saved = await repo.upsertPlan({ ...parsed.data, code }, req.user.id);
    await cacheDel('owner:profile:*');
    await cacheDel('public:pharmacy:*');
    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'PLAN_CREATED',
      entityType: 'plan',
      entityId: saved.code,
      description: `Created plan "${saved.name}" (₹${saved.price_monthly}/mo) with ${saved.features.length} features`,
      ipAddress: req.ip,
    });
    return res.status(201).json({ plan: saved, message: `Plan "${saved.name}" saved.` });
  } catch (err) {
    return next(err);
  }
});

router.put('/plans/:code', async (req, res, next) => {
  try {
    const parsed = planUpdateSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid plan update.' });
    }
    const ok = await verifyAdminPassword(req.user.id, parsed.data.adminPassword);
    if (!ok) {
      return res.status(401).json({
        code: 'INVALID_ADMIN_PASSWORD',
        error: 'Incorrect Super Admin password. Plan changes were not saved.',
      });
    }
    const saved = await repo.upsertPlan({ ...parsed.data, code: req.params.code }, req.user.id);
    // Invalidate all owner profile & public pharmacy caches so every store gets updated features instantly
    await cacheDel('owner:profile:*');
    await cacheDel('public:pharmacy:*');
    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'PLAN_FEATURES_UPDATED',
      entityType: 'plan',
      entityId: saved.code,
      description: `Updated plan "${saved.name}" (₹${saved.price_monthly}/mo) — ${saved.features.length} enabled features`,
      metadata: { features: saved.features },
      ipAddress: req.ip,
    });
    return res.json({
      plan: saved,
      message: `Plan "${saved.name}" updated & applied across all pharmacies on this plan.`,
    });
  } catch (err) {
    return next(err);
  }
});

// Premium Subdomains Pool (Admin CRUD — delete seeded 4 & add custom anytime)
router.get('/premium-subdomains', async (_req, res, next) => {
  try {
    const list = await repo.listPremiumSubdomains();
    const enriched = [];
    for (const d of list) {
      const assignedTo = await repo.getPharmacyBySlug(d.slug);
      enriched.push({
        ...d,
        fullDomain: `${d.slug}.${env.appDomain}`,
        assignedTo: assignedTo ? { id: assignedTo.id, name: assignedTo.name } : null,
      });
    }
    return res.json({ domains: enriched });
  } catch (err) {
    return next(err);
  }
});

router.post('/premium-subdomains', async (req, res, next) => {
  try {
    const created = await repo.createPremiumSubdomain(req.body || {}, req.user.id);
    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'PREMIUM_DOMAIN_ADDED',
      entityType: 'premium_subdomain',
      entityId: created.id,
      description: `Added premium domain "${created.slug}.${env.appDomain}" (₹${created.price} ${created.billing_cycle})`,
      ipAddress: req.ip,
    });
    return res.status(201).json({
      domain: { ...created, fullDomain: `${created.slug}.${env.appDomain}` },
      message: `Premium domain "${created.slug}.${env.appDomain}" added.`,
    });
  } catch (err) {
    return next(err);
  }
});

router.delete('/premium-subdomains/:id', async (req, res, next) => {
  try {
    const removed = await repo.deletePremiumSubdomain(req.params.id);
    if (!removed) return res.status(404).json({ error: 'Premium domain not found.' });
    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'PREMIUM_DOMAIN_DELETED',
      entityType: 'premium_subdomain',
      entityId: removed.id,
      description: `Removed premium domain "${removed.slug}.${env.appDomain}"`,
      ipAddress: req.ip,
    });
    return res.json({ message: `Removed "${removed.slug}.${env.appDomain}".` });
  } catch (err) {
    return next(err);
  }
});

// All Users (with summary KPIs, role/password-gate filters & pagination 20/50)
router.get('/users', async (req, res, next) => {
  try {
    const result = await repo.listAllUsersPaginated({
      page: req.query.page || 1,
      limit: req.query.limit || 20,
      role: req.query.role || '',
      passwordGate: req.query.passwordGate || '',
      search: req.query.search || '',
    });
    return res.json(result);
  } catch (err) {
    return next(err);
  }
});

// Send Bulk FCM + Portal Reminder to ALL pharmacies that missed this week's update
router.post('/notifications/send-bulk-missed', async (req, res, next) => {
  try {
    const month = req.body?.month || new Date().toISOString().slice(0, 7);
    const title = String(req.body?.title || 'Weekly Medicine Update Reminder').trim();
    const message = String(
      req.body?.message ||
        'Reminder: Please update your weekly medicine stock catalog on PharmaHub to stay compliant.'
    ).trim();

    const matrix = await repo.getMonthlyComplianceMatrix(month);
    const missed = matrix.pharmacies.filter((p) => !p.updatedThisWeek);

    const io = req.app.get('io');
    const sentList = [];
    for (const p of missed) {
      const owner = await repo.getPharmacyOwnerUser(p.pharmacyId);
      const fcmResult = await sendFcmNotification({
        token: owner?.fcm_token || null,
        title,
        body: message,
        data: { pharmacyId: p.pharmacyId, type: 'weekly_compliance_reminder' },
      });
      const saved = await repo.createNotification({
        pharmacyId: p.pharmacyId,
        recipientUserId: owner?.id || null,
        senderId: req.user.id,
        senderName: req.user.full_name,
        title,
        message,
        fcmStatus: fcmResult.sent ? 'fcm_sent' : 'stored_in_app',
        fcmMessageId: fcmResult.messageId || null,
      });
      if (io) {
        io.to(`pharmacy:${p.pharmacyId}`).emit('notification:new', saved);
      }
      sentList.push({ pharmacyId: p.pharmacyId, pharmacyName: p.pharmacyName, fcmStatus: saved.fcm_status });
    }

    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'BULK_REMINDER_SENT',
      entityType: 'notification',
      entityId: month,
      description: `Sent weekly update reminder to ${sentList.length} missed pharmacy store(s)`,
      ipAddress: req.ip,
    });

    return res.status(201).json({
      count: sentList.length,
      sent: sentList,
      message: sentList.length
        ? `Reminder sent to ${sentList.length} missed pharmacy store(s).`
        : 'All pharmacies are already up to date this week!',
    });
  } catch (err) {
    return next(err);
  }
});

// Complete Pharmacy Details (reuses shared 15d profile & 15m medicine Redis caches)
router.get('/pharmacies/:id/details', async (req, res, next) => {
  try {
    const pharmacyId = req.params.id;
    const profileKey = `owner:profile:${pharmacyId}`;
    const medsKey = `owner:medicines:${pharmacyId}`;

    let cachedProfile = await cacheGet(profileKey);
    const profileCached = Boolean(cachedProfile);
    if (!cachedProfile) {
      const pharmacy = await repo.getPharmacyById(pharmacyId);
      if (!pharmacy) return res.status(404).json({ error: 'Pharmacy not found.' });
      const documents = await repo.listPharmacyDocuments(pharmacyId);
      cachedProfile = {
        pharmacy: {
          ...pharmacy,
          public_url: `https://${pharmacy.slug}.${env.appDomain}`,
        },
        documents,
      };
      await cacheSet(profileKey, cachedProfile, CACHE_TTL.OWNER_PROFILE);
    }

    let medicines = await cacheGet(medsKey);
    const medicinesCached = Boolean(medicines);
    if (!medicines) {
      medicines = await repo.listMedicines(pharmacyId);
      await cacheSet(medsKey, medicines, CACHE_TTL.OWNER_MEDICINES);
    }

    const [owner, weeklyHistory, recentAuditLogs, subscriptions, notifications] = await Promise.all([
      repo.getPharmacyOwnerUser(pharmacyId),
      repo.getPharmacyWeeklyHistory(pharmacyId, 24),
      repo.listAuditLogs({ pharmacyId, limit: 30 }),
      repo.listSubscriptions(pharmacyId),
      repo.listPharmacyNotifications(pharmacyId, 20),
    ]);

    const nowMs = Date.now();
    const soonMs = nowMs + 30 * 86400000;
    const expiringSoonCount = medicines.filter((m) => {
      if (!m.expiry_date) return false;
      const t = new Date(m.expiry_date).getTime();
      return t >= nowMs && t <= soonMs;
    }).length;

    return res.json({
      pharmacy: cachedProfile.pharmacy,
      owner: repo.sanitizeUser ? repo.sanitizeUser(owner) : owner,
      access: await repo.buildPharmacyAccessInfo(cachedProfile.pharmacy),
      templates: STOREFRONT_TEMPLATES,
      medicineStats: {
        totalMedicines: medicines.length,
        totalUnitsInStock: medicines.reduce((s, m) => s + Number(m.quantity || 0), 0),
        lowStockCount: medicines.filter((m) => Number(m.quantity) <= Number(m.low_stock_threshold)).length,
        expiringSoonCount,
      },
      medicines: medicines.slice(0, 50),
      weeklyHistory,
      recentAuditLogs,
      subscriptions,
      notifications,
      documents: cachedProfile.documents,
      cache: { profileCached, medicinesCached },
    });
  } catch (err) {
    return next(err);
  }
});

// Pharmacy App & WhatsApp Notification Permissions
router.get('/notification-permissions', async (_req, res, next) => {
  try {
    return res.json(await repo.getNotificationPermissions());
  } catch (err) {
    return next(err);
  }
});

// Send Reminder / Custom Message via FCM + Portal Inbox + Socket.IO
router.post('/notifications/send', async (req, res, next) => {
  try {
    const pharmacyId = String(req.body?.pharmacyId || '').trim();
    const title = String(req.body?.title || 'Message from Super Admin').trim().slice(0, 160);
    const message = String(req.body?.message || '').trim().slice(0, 1000);
    if (!pharmacyId || !message) {
      return res.status(400).json({ error: 'pharmacyId and message are required.' });
    }

    const pharmacy = await repo.getPharmacyById(pharmacyId);
    if (!pharmacy) return res.status(404).json({ error: 'Pharmacy not found.' });

    const owner = await repo.getPharmacyOwnerUser(pharmacyId);
    const fcmResult = await sendFcmNotification({
      token: owner?.fcm_token || null,
      title,
      body: message,
      data: { pharmacyId, type: 'admin_message' },
    });

    const saved = await repo.createNotification({
      pharmacyId,
      recipientUserId: owner?.id || null,
      senderId: req.user.id,
      senderName: req.user.full_name,
      title,
      message,
      fcmStatus: fcmResult.sent ? 'fcm_sent' : 'stored_in_app',
      fcmMessageId: fcmResult.messageId || null,
    });

    const io = req.app.get('io');
    if (io) {
      io.to(`pharmacy:${pharmacyId}`).emit('notification:new', saved);
    }

    await repo.logAudit({
      pharmacyId,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'NOTIFICATION_SENT_FCM',
      entityType: 'notification',
      entityId: saved.id,
      description: `Sent notification to ${pharmacy.name} (${saved.fcm_status}): "${message.slice(0, 80)}"`,
      ipAddress: req.ip,
    });

    return res.status(201).json({
      notification: saved,
      fcm: fcmResult,
      message: fcmResult.sent
        ? 'Message delivered via FCM push & owner portal.'
        : 'Message saved & delivered live to owner portal (FCM ready when Firebase credentials & device token are configured).',
    });
  } catch (err) {
    return next(err);
  }
});

// Audit Logs (Whole Platform — Date/Time sorting, CSV export & pagination 20/50 per page)
router.get('/audit-logs', async (req, res, next) => {
  try {
    if (String(req.query.format || '').toLowerCase() === 'csv') {
      const allLogs = await repo.listAuditLogs({
        pharmacyId: req.query.pharmacyId || null,
        action: req.query.action || null,
        search: req.query.search || null,
        sort: req.query.sort || 'desc',
        limit: 500,
      });
      const esc = (v) => `"${String(v ?? '').replace(/"/g, '""')}"`;
      const header = ['Timestamp', 'Actor', 'Role', 'Action', 'Entity Type', 'Entity ID', 'IP Address', 'Description'];
      const lines = [header.map(esc).join(',')];
      for (const l of allLogs) {
        lines.push([
          l.created_at, l.actor_name, l.actor_role, l.action,
          l.entity_type, l.entity_id || '', l.ip_address || '', l.description,
        ].map(esc).join(','));
      }
      res.setHeader('Content-Type', 'text/csv; charset=utf-8');
      res.setHeader('Content-Disposition', 'attachment; filename="pharmahub-audit-logs.csv"');
      return res.send(lines.join('\n'));
    }

    const result = await repo.listAuditLogsPaginated({
      pharmacyId: req.query.pharmacyId || null,
      action: req.query.action || null,
      search: req.query.search || null,
      sort: req.query.sort || 'desc',
      page: req.query.page || 1,
      limit: req.query.limit || 20,
    });
    const allForActions = await repo.listAuditLogs({ limit: 500 });
    const actions = [...new Set(allForActions.map((l) => l.action).filter(Boolean))].sort();
    return res.json({ ...result, actions });
  } catch (err) {
    return next(err);
  }
});

// Monthly Medicine Update Compliance History (with summary KPIs & pagination 20/50 per page)
router.get('/compliance', async (req, res, next) => {
  try {
    const month = req.query.month || new Date().toISOString().slice(0, 7);
    const full = await repo.getMonthlyComplianceMatrix(month);
    const safeLimit = [20, 50].includes(Number(req.query.limit))
      ? Number(req.query.limit)
      : Math.min(Math.max(Number(req.query.limit) || 20, 1), 100);
    const safePage = Math.max(Number(req.query.page) || 1, 1);
    const total = full.pharmacies.length;
    const offset = (safePage - 1) * safeLimit;
    return res.json({
      month: full.month,
      weeks: full.weeks,
      summary: full.summary,
      pharmacies: full.pharmacies.slice(offset, offset + safeLimit),
      pagination: {
        page: safePage,
        limit: safeLimit,
        total,
        totalPages: Math.max(1, Math.ceil(total / safeLimit)),
      },
    });
  } catch (err) {
    return next(err);
  }
});

// Notification Control File
router.get('/notification-control', async (_req, res, next) => {
  try {
    return res.json({ config: await readNotificationControl() });
  } catch (err) {
    return next(err);
  }
});

router.put('/notification-control', async (req, res, next) => {
  try {
    const updated = await writeNotificationControl(req.body || {}, req.user.full_name);
    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'NOTIFICATION_CONTROL_UPDATED',
      entityType: 'config',
      entityId: 'notification-control.json',
      description: 'Updated platform notification control file',
      ipAddress: req.ip,
    });
    return res.json({ config: updated, message: 'Notification control file saved.' });
  } catch (err) {
    return next(err);
  }
});

// Inquiries
router.get('/inquiries', async (_req, res, next) => {
  try {
    return res.json({ inquiries: await repo.listInquiries() });
  } catch (err) {
    return next(err);
  }
});

router.patch('/inquiries/:id', async (req, res, next) => {
  try {
    const updated = await repo.updateInquiry(req.params.id, {
      status: req.body?.status,
      admin_notes: req.body?.admin_notes,
    });
    if (!updated) return res.status(404).json({ error: 'Inquiry not found.' });
    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'INQUIRY_UPDATED',
      entityType: 'inquiry',
      entityId: updated.id,
      description: `Updated inquiry from ${updated.pharmacy_name} to ${updated.status}`,
      ipAddress: req.ip,
    });
    return res.json({ inquiry: updated });
  } catch (err) {
    return next(err);
  }
});

// Manual Monthly Subscriptions
router.get('/subscriptions', async (req, res, next) => {
  try {
    return res.json({ subscriptions: await repo.listSubscriptions(req.query.pharmacyId || null) });
  } catch (err) {
    return next(err);
  }
});

router.post('/subscriptions', async (req, res, next) => {
  try {
    const parsed = subscriptionSchema.safeParse({
      ...req.body,
      amount: Number(req.body?.amount),
    });
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid subscription record.' });
    }
    const created = await repo.createSubscription(parsed.data, req.user.id);
    if (!created) return res.status(404).json({ error: 'Pharmacy not found.' });

    if (req.body?.planCode || req.body?.planExpiresAt) {
      await repo.updatePharmacyPlan(created.pharmacy_id, {
        planCode: req.body?.planCode || created.plan_name,
        planExpiresAt: req.body?.planExpiresAt || undefined,
      });
      await cacheDel(`owner:profile:${created.pharmacy_id}`);
      const ph = await repo.getPharmacyById(created.pharmacy_id);
      if (ph?.slug) await cacheDel(`public:pharmacy:${ph.slug}`);
    }

    await repo.logAudit({
      pharmacyId: created.pharmacy_id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'SUBSCRIPTION_RECORDED',
      entityType: 'subscription',
      entityId: created.id,
      description: `Recorded manual subscription ${created.billing_month} (${created.currency} ${created.amount}) — ${created.status}`,
      ipAddress: req.ip,
    });

    return res.status(201).json({ subscription: created });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
