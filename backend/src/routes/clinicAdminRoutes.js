const express = require('express');
const bcrypt = require('bcryptjs');
const { z } = require('zod');
const env = require('../config/env');
const { CLINIC_FEATURE_REGISTRY } = require('../config/clinicFeatureRegistry');
const { cacheDel } = require('../config/redis');
const { authenticate, requireRole } = require('../middleware/auth');
const clinicRepo = require('../db/clinicRepository');
const repo = require('../db/repository');

const router = express.Router();
router.use(authenticate, requireRole('super_admin'));

async function verifyAdminPassword(userId, rawPassword) {
  const fullAdmin = await repo.findUserById(userId);
  if (!fullAdmin || fullAdmin.role !== 'super_admin') return false;
  return bcrypt.compare(String(rawPassword || ''), fullAdmin.password_hash);
}

// Clinics & Labs list / create
router.get('/clinics', async (_req, res, next) => {
  try {
    return res.json({ clinics: await clinicRepo.listClinics() });
  } catch (err) {
    return next(err);
  }
});

const createClinicSchema = z.object({
  name: z.string().min(2).max(160),
  entityType: z.enum(['CLINIC', 'LAB', 'BOTH']).default('CLINIC'),
  ownerName: z.string().min(2).max(120),
  contactNo: z.string().min(6).max(30),
  city: z.string().min(2).max(100),
  state: z.string().min(2).max(100),
  email: z.string().trim().email(),
  password: z.string().min(6).max(128),
  planCode: z.string().max(40).optional(),
  planExpiresAt: z.string().optional().nullable(),
  customSlug: z.string().max(80).optional().nullable(),
  isPremiumSlug: z.boolean().optional(),
});

router.post('/clinics', async (req, res, next) => {
  try {
    const parsed = createClinicSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid clinic data.' });
    }
    const i = parsed.data;
    const { clinic, owner } = await clinicRepo.createClinicWithOwner({
      name: i.name,
      entityType: i.entityType,
      ownerName: i.ownerName,
      contactNo: i.contactNo,
      city: i.city,
      stateName: i.state,
      email: i.email,
      password: i.password,
      planCode: i.planCode || 'clinic_basic',
      planExpiresAt: i.planExpiresAt || null,
      customSlug: i.customSlug || null,
      isPremiumSlug: Boolean(i.isPremiumSlug),
      createdBy: req.user.id,
    });

    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'CLINIC_CREATED',
      entityType: 'clinic',
      entityId: clinic.id,
      description: `Added ${clinic.entity_type} "${clinic.name}" (${clinic.city}, ${clinic.state}) slug: ${clinic.slug}`,
      ipAddress: req.ip,
    });

    return res.status(201).json({
      clinic,
      owner,
      message: `${clinic.entity_type} added cleanly with isolated credentials.`,
    });
  } catch (err) {
    return next(err);
  }
});

router.post('/clinics/:id/subdomain', async (req, res, next) => {
  try {
    const action = String(req.body?.action || '').toUpperCase();
    const clinic = await clinicRepo.getClinicById(req.params.id);
    if (!clinic) return res.status(404).json({ error: 'Clinic not found.' });
    if (action !== 'RELEASE' && action !== 'SUSPEND') {
      return res.status(400).json({ error: 'Use RELEASE or SUSPEND.' });
    }
    const nextStatus = action === 'RELEASE' ? 'ACTIVE' : 'SUSPENDED';
    const updated = await clinicRepo.setClinicSubdomainStatus(clinic.id, nextStatus, req.user.id);
    await cacheDel(`clinic:profile:${clinic.id}`);
    await cacheDel(`public-clinic:info:${clinic.slug}`);
    await cacheDel(`public-clinic:services:${clinic.slug}`);

    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: action === 'RELEASE' ? 'CLINIC_SUBDOMAIN_RELEASED' : 'CLINIC_SUBDOMAIN_SUSPENDED',
      entityType: 'clinic',
      entityId: clinic.id,
      description: `${action === 'RELEASE' ? 'Released' : 'Suspended'} clinic subdomain ${clinic.slug}.${env.appDomain}`,
      ipAddress: req.ip,
    });

    return res.json({
      clinic: updated,
      message:
        action === 'RELEASE'
          ? `Clinic storefront /c/${updated.slug} is now LIVE!`
          : 'Clinic subdomain suspended.',
    });
  } catch (err) {
    return next(err);
  }
});

router.patch('/clinics/:id/plan', async (req, res, next) => {
  try {
    const planCode = String(req.body?.planCode || '').trim().toLowerCase();
    const plan = await clinicRepo.getClinicPlanByCode(planCode);
    if (!plan) return res.status(404).json({ error: 'Clinic plan not found.' });
    const updated = await clinicRepo.updateClinicPlan(req.params.id, {
      planCode: plan.code,
      planExpiresAt: req.body?.planExpiresAt || null,
    });
    if (!updated) return res.status(404).json({ error: 'Clinic not found.' });
    await cacheDel(`clinic:profile:${updated.id}`);
    await cacheDel(`public-clinic:info:${updated.slug}`);
    return res.json({
      clinic: updated,
      access: await clinicRepo.buildClinicAccessInfo(updated),
      message: `Plan updated to ${plan.name}.`,
    });
  } catch (err) {
    return next(err);
  }
});

// Clinic Plans & Feature Registry (Password-verified!)
router.get('/plans', async (_req, res, next) => {
  try {
    return res.json({
      plans: await clinicRepo.listClinicPlans(),
      featureRegistry: CLINIC_FEATURE_REGISTRY,
    });
  } catch (err) {
    return next(err);
  }
});

const clinicPlanSchema = z.object({
  name: z.string().min(2).max(80),
  price_monthly: z.coerce.number().min(0),
  description: z.string().max(400).optional(),
  features: z.array(z.string()).default([]),
  sort_order: z.coerce.number().int().optional(),
  adminPassword: z.string().min(1, 'Admin password is required.'),
});

router.post('/plans', async (req, res, next) => {
  try {
    const code = String(req.body?.code || '').trim().toLowerCase().replace(/[^a-z0-9_]/g, '_');
    const parsed = clinicPlanSchema.safeParse(req.body);
    if (!code || code.length < 2 || !parsed.success) {
      return res.status(400).json({ error: parsed.error?.issues[0]?.message || 'Invalid clinic plan.' });
    }
    const ok = await verifyAdminPassword(req.user.id, parsed.data.adminPassword);
    if (!ok) {
      return res.status(401).json({
        code: 'INVALID_ADMIN_PASSWORD',
        error: 'Incorrect Super Admin password. Clinic plan not saved.',
      });
    }
    const plan = await clinicRepo.upsertClinicPlan({ ...parsed.data, code }, req.user.id);
    await cacheDel('clinic:profile:*');
    await cacheDel('public-clinic:info:*');
    return res.status(201).json({ plan, message: `Clinic plan "${plan.name}" created.` });
  } catch (err) {
    return next(err);
  }
});

router.put('/plans/:code', async (req, res, next) => {
  try {
    const parsed = clinicPlanSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid clinic plan.' });
    }
    const ok = await verifyAdminPassword(req.user.id, parsed.data.adminPassword);
    if (!ok) {
      return res.status(401).json({
        code: 'INVALID_ADMIN_PASSWORD',
        error: 'Incorrect Super Admin password. Clinic plan changes not saved.',
      });
    }
    const plan = await clinicRepo.upsertClinicPlan({ ...parsed.data, code: req.params.code }, req.user.id);
    await cacheDel('clinic:profile:*');
    await cacheDel('public-clinic:info:*');
    return res.json({ plan, message: `Clinic plan "${plan.name}" updated across all clinics/labs.` });
  } catch (err) {
    return next(err);
  }
});

// Separate Clinic Inquiries
router.get('/inquiries', async (_req, res, next) => {
  try {
    return res.json({ inquiries: await clinicRepo.listClinicInquiries() });
  } catch (err) {
    return next(err);
  }
});

router.patch('/inquiries/:id', async (req, res, next) => {
  try {
    const updated = await clinicRepo.updateClinicInquiry(req.params.id, {
      status: req.body?.status,
      admin_notes: req.body?.admin_notes,
    });
    if (!updated) return res.status(404).json({ error: 'Clinic inquiry not found.' });
    return res.json({ inquiry: updated });
  } catch (err) {
    return next(err);
  }
});

// Separate Clinic Subscriptions
router.get('/subscriptions', async (req, res, next) => {
  try {
    return res.json({ subscriptions: await clinicRepo.listClinicSubscriptions(req.query.clinicId || null) });
  } catch (err) {
    return next(err);
  }
});

router.post('/subscriptions', async (req, res, next) => {
  try {
    const created = await clinicRepo.createClinicSubscription(req.body || {}, req.user.id);
    if (!created) return res.status(404).json({ error: 'Clinic not found.' });
    if (req.body?.plan_code || req.body?.planExpiresAt) {
      await clinicRepo.updateClinicPlan(created.clinic_id, {
        planCode: req.body?.plan_code || created.plan_code,
        planExpiresAt: req.body?.planExpiresAt || undefined,
      });
      await cacheDel(`clinic:profile:${created.clinic_id}`);
    }
    return res.status(201).json({ subscription: created });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
