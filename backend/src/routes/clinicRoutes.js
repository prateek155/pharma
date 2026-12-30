const express = require('express');
const { z } = require('zod');
const { CACHE_TTL, cacheGet, cacheSet, cacheDel } = require('../config/redis');
const { authenticate, requireRole } = require('../middleware/auth');
const clinicRepo = require('../db/clinicRepository');
const repo = require('../db/repository');

const router = express.Router();
router.use(authenticate, requireRole('clinic_owner'));

function requireClinicFeature(featureKey) {
  return async (req, res, next) => {
    try {
      const clinic = req.clinic || (await clinicRepo.getClinicById(req.user.clinic_id));
      if (!clinic) return res.status(404).json({ error: 'Clinic/Lab record not found.' });
      const access = await clinicRepo.buildClinicAccessInfo(clinic);
      if (!access.enabledFeatures.includes(featureKey)) {
        return res.status(403).json({
          code: 'FEATURE_LOCKED',
          feature: featureKey,
          planCode: access.planCode,
          planName: access.planName,
          error: `This feature is not included in your current ${access.planName} plan. Contact Admin to upgrade.`,
        });
      }
      req.clinic = clinic;
      req.clinicAccess = access;
      return next();
    } catch (err) {
      return next(err);
    }
  };
}

// 1. Dashboard
router.get('/dashboard', requireClinicFeature('dashboard'), async (req, res, next) => {
  try {
    return res.json(await clinicRepo.getClinicDashboard(req.user.clinic_id));
  } catch (err) {
    return next(err);
  }
});

// 2. Profile (ALWAYS accessible)
router.get('/profile', async (req, res, next) => {
  try {
    const cacheKey = `clinic:profile:${req.user.clinic_id}`;
    const cached = await cacheGet(cacheKey);
    if (cached) return res.json({ ...cached, cached: true });

    const clinic = await clinicRepo.getClinicById(req.user.clinic_id);
    if (!clinic) return res.status(404).json({ error: 'Clinic not found.' });
    const access = await clinicRepo.buildClinicAccessInfo(clinic);
    const payload = { clinic, access };
    await cacheSet(cacheKey, payload, CACHE_TTL.CLINIC_PROFILE);
    return res.json(payload);
  } catch (err) {
    return next(err);
  }
});

const profileSchema = z.object({
  name: z.string().min(2).max(160).optional(),
  entity_type: z.enum(['CLINIC', 'LAB', 'BOTH']).optional(),
  email: z.string().email().max(160).optional(),
  contact_no: z.string().min(6).max(30).optional(),
  address: z.string().max(400).optional(),
  pincode: z.string().max(20).optional(),
  city: z.string().max(100).optional(),
  state: z.string().max(100).optional(),
  registration_no: z.string().max(100).optional(),
  whatsapp_number: z.string().max(20).optional().nullable(),
  whatsapp_message: z.string().max(240).optional().nullable(),
  about: z.string().max(600).optional().nullable(),
});

router.put('/profile', async (req, res, next) => {
  try {
    const parsed = profileSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid profile.' });
    }
    const patch = { ...parsed.data };
    if (patch.whatsapp_number !== undefined) {
      const digits = String(patch.whatsapp_number || '').replace(/[^0-9]/g, '');
      patch.whatsapp_number = digits.length >= 6 ? digits : null;
    }
    const updated = await clinicRepo.updateClinicProfile(req.user.clinic_id, patch);
    if (!updated) return res.status(404).json({ error: 'Clinic not found.' });

    await cacheDel(`clinic:profile:${updated.id}`);
    await cacheDel(`public-clinic:info:${updated.slug}`);
    const access = await clinicRepo.buildClinicAccessInfo(updated);

    await repo.logAudit({
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'CLINIC_PROFILE_UPDATED',
      entityType: 'clinic',
      entityId: updated.id,
      description: `Updated clinic/lab profile for "${updated.name}"`,
      ipAddress: req.ip,
    });
    return res.json({ clinic: updated, access });
  } catch (err) {
    return next(err);
  }
});

// 3. Services Listing with Price
const serviceSchema = z.object({
  name: z.string().min(2).max(180),
  category: z.string().max(100).default('Consultation'),
  price: z.coerce.number().min(0),
  duration_mins: z.coerce.number().int().min(5).max(360).default(20),
  description: z.string().max(400).optional(),
  is_available: z.boolean().optional(),
});

router.get('/services', requireClinicFeature('services'), async (req, res, next) => {
  try {
    return res.json({ services: await clinicRepo.listClinicServices(req.user.clinic_id) });
  } catch (err) {
    return next(err);
  }
});

router.post('/services', requireClinicFeature('services'), async (req, res, next) => {
  try {
    const parsed = serviceSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid service.' });
    const service = await clinicRepo.createClinicService(req.user.clinic_id, parsed.data);
    await cacheDel(`public-clinic:services:${req.clinic.slug}`);
    return res.status(201).json({ service });
  } catch (err) {
    return next(err);
  }
});

// Bulk Import Services / Lab Tests (CSV parsed rows or JSON array, max 500 per request)
router.post('/services/bulk-import', requireClinicFeature('services'), async (req, res, next) => {
  try {
    const list = Array.isArray(req.body?.services) ? req.body.services : [];
    if (!list.length) {
      return res.status(400).json({ error: 'Provide at least one service or lab test row to import.' });
    }
    const created = [];
    const errors = [];
    for (let i = 0; i < Math.min(list.length, 500); i++) {
      const parsed = serviceSchema.safeParse(list[i]);
      if (!parsed.success) {
        errors.push({ row: i + 1, error: parsed.error.issues[0]?.message || 'Invalid row' });
        continue;
      }
      const svc = await clinicRepo.createClinicService(req.user.clinic_id, parsed.data);
      created.push(svc);
    }
    await cacheDel(`public-clinic:services:${req.clinic.slug}`);
    return res.status(201).json({
      importedCount: created.length,
      failedCount: errors.length,
      errors,
    });
  } catch (err) {
    return next(err);
  }
});

router.put('/services/:id', requireClinicFeature('services'), async (req, res, next) => {
  try {
    const parsed = serviceSchema.partial().safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid update.' });
    const service = await clinicRepo.updateClinicService(req.user.clinic_id, req.params.id, parsed.data);
    if (!service) return res.status(404).json({ error: 'Service not found.' });
    await cacheDel(`public-clinic:services:${req.clinic.slug}`);
    return res.json({ service });
  } catch (err) {
    return next(err);
  }
});

router.delete('/services/:id', requireClinicFeature('services'), async (req, res, next) => {
  try {
    const removed = await clinicRepo.deleteClinicService(req.user.clinic_id, req.params.id);
    if (!removed) return res.status(404).json({ error: 'Service not found.' });
    await cacheDel(`public-clinic:services:${req.clinic.slug}`);
    return res.json({ message: 'Service removed.' });
  } catch (err) {
    return next(err);
  }
});

// 4. Staff Management
const staffSchema = z.object({
  name: z.string().min(2).max(140),
  role_title: z.string().max(100).default('Staff'),
  qualification: z.string().max(120).optional(),
  phone: z.string().min(6).max(30),
  monthly_salary: z.coerce.number().min(0).default(0),
});

router.get('/staff', requireClinicFeature('staff_management'), async (req, res, next) => {
  try {
    return res.json({ staff: await clinicRepo.listClinicStaff(req.user.clinic_id) });
  } catch (err) {
    return next(err);
  }
});

router.post('/staff', requireClinicFeature('staff_management'), async (req, res, next) => {
  try {
    const parsed = staffSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid staff.' });
    const member = await clinicRepo.createClinicStaff(req.user.clinic_id, parsed.data);
    return res.status(201).json({ staff: member });
  } catch (err) {
    return next(err);
  }
});

router.put('/staff/:id', requireClinicFeature('staff_management'), async (req, res, next) => {
  try {
    const parsed = staffSchema.partial().safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid update.' });
    const member = await clinicRepo.updateClinicStaff(req.user.clinic_id, req.params.id, parsed.data);
    if (!member) return res.status(404).json({ error: 'Staff member not found.' });
    return res.json({ staff: member });
  } catch (err) {
    return next(err);
  }
});

router.delete('/staff/:id', requireClinicFeature('staff_management'), async (req, res, next) => {
  try {
    const removed = await clinicRepo.deleteClinicStaff(req.user.clinic_id, req.params.id);
    if (!removed) return res.status(404).json({ error: 'Staff member not found.' });
    return res.json({ message: 'Staff removed.' });
  } catch (err) {
    return next(err);
  }
});

// 5. Weekly Timings (Sunday to Saturday)
router.get('/timings', requireClinicFeature('timings'), async (req, res, next) => {
  try {
    return res.json({ timings: await clinicRepo.getClinicTimings(req.user.clinic_id) });
  } catch (err) {
    return next(err);
  }
});

router.put('/timings', requireClinicFeature('timings'), async (req, res, next) => {
  try {
    const arr = Array.isArray(req.body?.timings) ? req.body.timings : [];
    if (!arr.length) return res.status(400).json({ error: 'Timings array is required.' });
    const saved = await clinicRepo.saveClinicTimings(req.user.clinic_id, arr);
    await cacheDel(`public-clinic:info:${req.clinic.slug}`);
    return res.json({ timings: saved, message: 'Weekly timings saved.' });
  } catch (err) {
    return next(err);
  }
});

// 6. Online Bookings from Subdomain
router.get('/bookings', requireClinicFeature('online_booking'), async (req, res, next) => {
  try {
    return res.json({ bookings: await clinicRepo.listClinicBookings(req.user.clinic_id) });
  } catch (err) {
    return next(err);
  }
});

router.patch('/bookings/:id/status', requireClinicFeature('online_booking'), async (req, res, next) => {
  try {
    const updated = await clinicRepo.updateClinicBookingStatus(
      req.user.clinic_id,
      req.params.id,
      req.body?.status
    );
    if (!updated) return res.status(404).json({ error: 'Booking not found.' });
    return res.json({ booking: updated });
  } catch (err) {
    return next(err);
  }
});

// 7. Manual Payment Records (Add & Edit)
const paymentSchema = z.object({
  booking_id: z.string().optional().nullable(),
  patient_name: z.string().min(2).max(140),
  service_name: z.string().max(180).optional(),
  amount: z.coerce.number().min(0),
  payment_mode: z.enum(['CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'OTHER']).default('CASH'),
  status: z.enum(['PAID', 'PENDING', 'REFUNDED']).default('PAID'),
  payment_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
  reference_no: z.string().max(100).optional().nullable(),
  notes: z.string().max(400).optional().nullable(),
});

router.get('/payments', requireClinicFeature('payments'), async (req, res, next) => {
  try {
    return res.json({ payments: await clinicRepo.listClinicPayments(req.user.clinic_id) });
  } catch (err) {
    return next(err);
  }
});

router.post('/payments', requireClinicFeature('payments'), async (req, res, next) => {
  try {
    const parsed = paymentSchema.safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid payment.' });
    const payment = await clinicRepo.createClinicPayment(req.user.clinic_id, parsed.data, req.user.id);
    return res.status(201).json({ payment });
  } catch (err) {
    return next(err);
  }
});

router.put('/payments/:id', requireClinicFeature('payments'), async (req, res, next) => {
  try {
    const parsed = paymentSchema.partial().safeParse(req.body);
    if (!parsed.success) return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid update.' });
    const payment = await clinicRepo.updateClinicPayment(req.user.clinic_id, req.params.id, parsed.data);
    if (!payment) return res.status(404).json({ error: 'Payment record not found.' });
    return res.json({ payment });
  } catch (err) {
    return next(err);
  }
});

router.delete('/payments/:id', requireClinicFeature('payments'), async (req, res, next) => {
  try {
    const removed = await clinicRepo.deleteClinicPayment(req.user.clinic_id, req.params.id);
    if (!removed) return res.status(404).json({ error: 'Payment record not found.' });
    return res.json({ message: 'Payment record deleted.' });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
