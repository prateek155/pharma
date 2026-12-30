const express = require('express');
const { z } = require('zod');
const env = require('../config/env');
const { STOREFRONT_TEMPLATES } = require('../config/featureRegistry');
const { CACHE_TTL, cacheGet, cacheSet, cacheDel } = require('../config/redis');
const repo = require('../db/repository');
const { executeDailySalesSync } = require('../services/dailySalesSyncService');
const {
  authenticate,
  requireRole,
  requirePasswordUpdated,
  requireProfileCompleted,
  requireFeature,
} = require('../middleware/auth');

const router = express.Router();
router.use(authenticate, requireRole('owner'));

const profileSchema = z.object({
  email: z.string().email().max(160),
  address: z.string().max(400).optional(),
  pincode: z.string().max(20).optional(),
  shop_registration_no: z.string().min(3).max(100),
  license_no: z.string().min(3).max(100),
  license_holder_name: z.string().max(140).optional().nullable(),
  license_type: z.string().max(120).optional().nullable(),
  issuing_authority: z.string().max(220).optional().nullable(),
  license_issue_date: z.string().max(30).optional().nullable(),
  license_valid_until: z.string().max(30).optional().nullable(),
  pharmacist_name: z.string().max(140).optional().nullable(),
  pharmacist_qualification: z.string().max(100).optional().nullable(),
  pharmacist_reg_no: z.string().max(100).optional().nullable(),
  pharmacist_authority: z.string().max(200).optional().nullable(),
  pharmacist_status: z.string().max(60).optional().nullable(),
  license_doc_id: z.string().max(120).optional().nullable(),
  shop_photo_doc_id: z.string().max(120).optional().nullable(),
  pharmacist_photo_doc_id: z.string().max(120).optional().nullable(),
  whatsapp_number: z.string().max(20).optional().nullable(),
  whatsapp_message: z.string().max(240).optional().nullable(),
  storefront_template: z.string().max(40).optional(),
  app_notifications_enabled: z.boolean().optional(),
  whatsapp_notifications_enabled: z.boolean().optional(),
});

const medicineSchema = z.object({
  name: z.string().min(1).max(180),
  generic_name: z.string().max(180).optional().nullable(),
  brand_name: z.string().max(160).optional().nullable(),
  category: z.string().max(100).optional().nullable(),
  batch_no: z.string().max(80).optional().nullable(),
  manufacturer: z.string().max(140).optional().nullable(),
  quantity: z.coerce.number().int().min(0),
  unit: z.string().max(40).default('Strip'),
  low_stock_threshold: z.coerce.number().int().min(0).default(10),
  purchase_price: z
    .union([z.coerce.number().min(0), z.literal(''), z.null()])
    .optional()
    .transform((v) => (v === '' || v === undefined || v === null ? null : Number(v))),
  mrp: z.coerce.number().min(0).default(0),
  selling_price: z.coerce.number().min(0).optional(),
  gst_percent: z.coerce.number().min(0).max(28).default(0),
  expiry_date: z.string().optional().nullable(),
  rack_location: z.string().max(60).optional().nullable(),
  prescription_required: z.boolean().optional(),
});

const billSchema = z.object({
  bill_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
  customer_name: z.string().max(140).optional(),
  customer_phone: z.string().max(30).optional(),
  doctor_name: z.string().max(140).optional(),
  payment_method: z.enum(['CASH', 'UPI', 'CARD', 'CREDIT', 'MIXED']).default('CASH'),
  discount_amount: z.coerce.number().min(0).default(0),
  notes: z.string().max(400).optional(),
  items: z
    .array(
      z.object({
        medicine_id: z.string().optional().nullable(),
        medicine_name: z.string().min(1).max(180),
        batch_no: z.string().max(80).optional().nullable(),
        quantity: z.coerce.number().int().min(1),
        unit_price: z.coerce.number().min(0),
        gst_percent: z.coerce.number().min(0).max(28).default(0),
      })
    )
    .min(1),
});

router.get('/dashboard', requireFeature('dashboard'), async (req, res, next) => {
  try {
    return res.json(await repo.getOwnerDashboard(req.user.pharmacy_id));
  } catch (err) {
    return next(err);
  }
});

// Profile view & completion (gated by 24h password update only)
router.get('/profile', async (req, res, next) => {
  try {
    const cacheKey = `owner:profile:${req.user.pharmacy_id}`;
    const cached = await cacheGet(cacheKey);
    if (cached) return res.json({ ...cached, cached: true });

    const pharmacy = await repo.getPharmacyById(req.user.pharmacy_id);
    const documents = await repo.listPharmacyDocuments(req.user.pharmacy_id);
    const access = await repo.buildPharmacyAccessInfo(pharmacy);
    const payload = {
      pharmacy: pharmacy
        ? { ...pharmacy, public_url: `https://${pharmacy.slug}.${env.appDomain}` }
        : null,
      documents,
      access,
      templates: STOREFRONT_TEMPLATES,
    };
    await cacheSet(cacheKey, payload, CACHE_TTL.OWNER_PROFILE);
    return res.json(payload);
  } catch (err) {
    return next(err);
  }
});

router.put('/profile', requirePasswordUpdated, async (req, res, next) => {
  try {
    const parsed = profileSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid profile data.' });
    }
    const existingPharma = await repo.getPharmacyById(req.user.pharmacy_id);
    if (!existingPharma) return res.status(404).json({ error: 'Pharmacy not found.' });
    const access = await repo.buildPharmacyAccessInfo(existingPharma);
    const patch = { ...parsed.data };

    // Clean WhatsApp phone digits if provided
    if (patch.whatsapp_number !== undefined) {
      const cleanedWa = String(patch.whatsapp_number || '').replace(/[^0-9]/g, '');
      patch.whatsapp_number = cleanedWa.length >= 6 ? cleanedWa : null;
    }
    // Check premium template entitlement before saving
    if (patch.storefront_template) {
      const tpl = STOREFRONT_TEMPLATES.find((t) => t.id === patch.storefront_template);
      if (tpl?.isPremium && !access.enabledFeatures.includes('premium_templates')) {
        return res.status(403).json({
          code: 'FEATURE_LOCKED',
          feature: 'premium_templates',
          error: `"${tpl.name}" requires the Premium Website Templates feature. Upgrade your plan to unlock it.`,
        });
      }
    }

    const updated = await repo.updatePharmacyProfile(req.user.pharmacy_id, patch);
    if (!updated) return res.status(404).json({ error: 'Pharmacy not found.' });
    await cacheDel(`public:pharmacy:${updated.slug}`);
    await cacheDel(`owner:profile:${updated.id}`);

    await repo.logAudit({
      pharmacyId: updated.id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: updated.profile_completed ? 'PROFILE_COMPLETED' : 'PROFILE_UPDATED',
      entityType: 'pharmacy',
      entityId: updated.id,
      description: updated.profile_completed
        ? 'Completed pharmacy profile & verification details (ready for subdomain release)'
        : 'Updated pharmacy profile details',
      ipAddress: req.ip,
    });

    return res.json({
      pharmacy: { ...updated, public_url: `https://${updated.slug}.${env.appDomain}` },
    });
  } catch (err) {
    return next(err);
  }
});

// Audit Logs feature removed from Owner side (available to Super Admin only).

// Weekly Update History (own pharmacy)
router.get('/weekly-history', requireFeature('history'), async (req, res, next) => {
  try {
    const history = await repo.getPharmacyWeeklyHistory(req.user.pharmacy_id, 24);
    return res.json({ history });
  } catch (err) {
    return next(err);
  }
});

// Medicines CRUD (read allowed, mutations require password change + profile completed)
router.get('/medicines', requireFeature('medicines'), async (req, res, next) => {
  try {
    const search = String(req.query.search || '').trim();
    const lowStockOnly = req.query.lowStock === 'true';
    const cacheKey = `owner:medicines:${req.user.pharmacy_id}`;
    if (!search && !lowStockOnly) {
      const cached = await cacheGet(cacheKey);
      if (cached) return res.json({ medicines: cached, cached: true });
    }
    const meds = await repo.listMedicines(req.user.pharmacy_id, {
      search,
      lowStockOnly,
    });
    if (!search && !lowStockOnly) {
      await cacheSet(cacheKey, meds, CACHE_TTL.OWNER_MEDICINES);
    }
    return res.json({ medicines: meds });
  } catch (err) {
    return next(err);
  }
});

router.post('/medicines', requirePasswordUpdated, requireProfileCompleted, requireFeature('medicines'), async (req, res, next) => {
  try {
    const parsed = medicineSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid medicine data.' });
    }
    const med = await repo.createMedicine(req.user.pharmacy_id, parsed.data, req.user.id);
    await cacheDel(`public:medicines:${req.pharmacy.slug}`);
    await cacheDel(`owner:medicines:${req.user.pharmacy_id}`);

    await repo.logAudit({
      pharmacyId: req.user.pharmacy_id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'MEDICINE_ADDED',
      entityType: 'medicine',
      entityId: med.id,
      description: `Added medicine "${med.name}" (Qty: ${med.quantity})`,
      ipAddress: req.ip,
    });

    return res.status(201).json({ medicine: med });
  } catch (err) {
    return next(err);
  }
});

router.put('/medicines/:id', requirePasswordUpdated, requireProfileCompleted, requireFeature('medicines'), async (req, res, next) => {
  try {
    const parsed = medicineSchema.partial().safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid update data.' });
    }
    const med = await repo.updateMedicine(req.user.pharmacy_id, req.params.id, parsed.data, req.user.id);
    if (!med) return res.status(404).json({ error: 'Medicine not found.' });
    await cacheDel(`public:medicines:${req.pharmacy.slug}`);
    await cacheDel(`owner:medicines:${req.user.pharmacy_id}`);

    await repo.logAudit({
      pharmacyId: req.user.pharmacy_id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'MEDICINE_UPDATED',
      entityType: 'medicine',
      entityId: med.id,
      description: `Updated medicine "${med.name}" (Qty: ${med.quantity})`,
      ipAddress: req.ip,
    });

    return res.json({ medicine: med });
  } catch (err) {
    return next(err);
  }
});

router.delete('/medicines/:id', requirePasswordUpdated, requireProfileCompleted, requireFeature('medicines'), async (req, res, next) => {
  try {
    const med = await repo.deleteMedicine(req.user.pharmacy_id, req.params.id, req.user.id);
    if (!med) return res.status(404).json({ error: 'Medicine not found.' });
    await cacheDel(`public:medicines:${req.pharmacy.slug}`);
    await cacheDel(`owner:medicines:${req.user.pharmacy_id}`);

    await repo.logAudit({
      pharmacyId: req.user.pharmacy_id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'MEDICINE_DELETED',
      entityType: 'medicine',
      entityId: med.id,
      description: `Deleted medicine "${med.name}"`,
      ipAddress: req.ip,
    });

    return res.json({ message: 'Medicine removed.' });
  } catch (err) {
    return next(err);
  }
});

// Daily Billing Records
router.get('/bills', async (req, res, next) => {
  try {
    const bills = await repo.listBills(req.user.pharmacy_id, {
      date: req.query.date || null,
    });
    return res.json({ bills });
  } catch (err) {
    return next(err);
  }
});

router.post('/bills', requirePasswordUpdated, requireProfileCompleted, async (req, res, next) => {
  try {
    const parsed = billSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid bill data.' });
    }
    const bill = await repo.createBill(req.user.pharmacy_id, parsed.data, req.user.id);
    await cacheDel(`public:medicines:${req.pharmacy.slug}`);
    await cacheDel(`owner:medicines:${req.user.pharmacy_id}`);

    await repo.logAudit({
      pharmacyId: req.user.pharmacy_id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'BILL_CREATED',
      entityType: 'bill',
      entityId: bill.id,
      description: `Created daily bill ${bill.invoice_no} for ${bill.customer_name} (₹${bill.total_amount})`,
      ipAddress: req.ip,
    });

    return res.status(201).json({ bill });
  } catch (err) {
    return next(err);
  }
});

// Register / refresh Owner FCM device token for push notifications
router.post('/fcm-token', async (req, res, next) => {
  try {
    const token = String(req.body?.token || '').trim();
    if (!token) return res.status(400).json({ error: 'FCM token is required.' });
    await repo.saveUserFcmToken(req.user.id, token);
    return res.json({ message: 'FCM token registered.' });
  } catch (err) {
    return next(err);
  }
});

// Owner notifications inbox (messages sent by Super Admin via FCM / portal)
router.get('/notifications', requireFeature('notifications'), async (req, res, next) => {
  try {
    const notifications = await repo.listPharmacyNotifications(req.user.pharmacy_id, 50);
    const unreadCount = notifications.filter((n) => !n.is_read).length;
    return res.json({ notifications, unreadCount });
  } catch (err) {
    return next(err);
  }
});

router.post('/notifications/:id/read', requireFeature('notifications'), async (req, res, next) => {
  try {
    const updated = await repo.markNotificationRead(req.user.pharmacy_id, req.params.id);
    if (!updated) return res.status(404).json({ error: 'Notification not found.' });
    return res.json({ notification: updated });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// BULK MEDICINE IMPORT (array of medicines from CSV/JSON)
// ============================================================================
router.post('/medicines/bulk-import', requirePasswordUpdated, requireProfileCompleted, requireFeature('bulk_import'), async (req, res, next) => {
  try {
    const list = Array.isArray(req.body?.medicines) ? req.body.medicines : [];
    if (!list.length) {
      return res.status(400).json({ error: 'Provide at least one medicine row to import.' });
    }
    const created = [];
    const errors = [];
    for (let i = 0; i < Math.min(list.length, 500); i++) {
      const parsed = medicineSchema.safeParse(list[i]);
      if (!parsed.success) {
        errors.push({ row: i + 1, error: parsed.error.issues[0]?.message || 'Invalid row' });
        continue;
      }
      const med = await repo.createMedicine(req.user.pharmacy_id, parsed.data, req.user.id);
      created.push(med);
    }
    await cacheDel(`public:medicines:${req.pharmacy.slug}`);
    await cacheDel(`owner:medicines:${req.user.pharmacy_id}`);
    await repo.logAudit({
      pharmacyId: req.user.pharmacy_id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'MEDICINE_BULK_IMPORTED',
      entityType: 'medicine',
      entityId: req.user.pharmacy_id,
      description: `Bulk imported ${created.length} medicine(s)`,
      ipAddress: req.ip,
    });
    return res.status(201).json({
      importedCount: created.length,
      failedCount: errors.length,
      errors,
    });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// SUPPLIERS (Owner manages who they buy medicines from)
// ============================================================================
router.get('/suppliers', requireFeature('suppliers'), async (req, res, next) => {
  try {
    const cacheKey = `owner:suppliers:${req.user.pharmacy_id}`;
    const cached = await cacheGet(cacheKey);
    if (cached) return res.json({ suppliers: cached, cached: true });
    const suppliers = await repo.listSuppliers(req.user.pharmacy_id);
    await cacheSet(cacheKey, suppliers, 300);
    return res.json({ suppliers });
  } catch (err) {
    return next(err);
  }
});

router.post('/suppliers', requireFeature('suppliers'), async (req, res, next) => {
  try {
    const supplier_name = String(req.body?.supplier_name || '').trim();
    const shop_name = String(req.body?.shop_name || '').trim();
    const phone = String(req.body?.phone || '').trim();
    if (!supplier_name || !shop_name || phone.length < 6) {
      return res.status(400).json({ error: 'Supplier name, shop name, and valid phone are required.' });
    }
    const supplier = await repo.createSupplier(req.user.pharmacy_id, {
      supplier_name,
      shop_name,
      phone,
    });
    await cacheDel(`owner:suppliers:${req.user.pharmacy_id}`);
    return res.status(201).json({ supplier });
  } catch (err) {
    return next(err);
  }
});

router.delete('/suppliers/:id', requireFeature('suppliers'), async (req, res, next) => {
  try {
    const removed = await repo.deleteSupplier(req.user.pharmacy_id, req.params.id);
    if (!removed) return res.status(404).json({ error: 'Supplier not found.' });
    await cacheDel(`owner:suppliers:${req.user.pharmacy_id}`);
    return res.json({ message: 'Supplier removed.' });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// STAFF MANAGEMENT (Members, Daily Attendance, Monthly Salary Records)
// ============================================================================
router.get('/staff', requireFeature('staff_management'), async (req, res, next) => {
  try {
    const cacheKey = `owner:staff:${req.user.pharmacy_id}`;
    const cached = await cacheGet(cacheKey);
    if (cached) return res.json({ staff: cached, cached: true });
    const staff = await repo.listStaff(req.user.pharmacy_id);
    await cacheSet(cacheKey, staff, 300);
    return res.json({ staff });
  } catch (err) {
    return next(err);
  }
});

router.post('/staff', requireFeature('staff_management'), async (req, res, next) => {
  try {
    const name = String(req.body?.name || '').trim();
    const phone = String(req.body?.phone || '').trim();
    const role_title = String(req.body?.role_title || 'Assistant').trim();
    const monthly_salary = Number(req.body?.monthly_salary || 0);
    if (!name || phone.length < 6) {
      return res.status(400).json({ error: 'Staff name and valid phone number are required.' });
    }
    const member = await repo.createStaff(req.user.pharmacy_id, {
      name,
      role_title,
      phone,
      monthly_salary,
    });
    await cacheDel(`owner:staff:${req.user.pharmacy_id}`);
    await cacheDel(`owner:attendance:${req.user.pharmacy_id}:*`);
    return res.status(201).json({ staff: member });
  } catch (err) {
    return next(err);
  }
});

router.delete('/staff/:id', requireFeature('staff_management'), async (req, res, next) => {
  try {
    const removed = await repo.deleteStaff(req.user.pharmacy_id, req.params.id);
    if (!removed) return res.status(404).json({ error: 'Staff member not found.' });
    await cacheDel(`owner:staff:${req.user.pharmacy_id}`);
    await cacheDel(`owner:attendance:${req.user.pharmacy_id}:*`);
    return res.json({ message: 'Staff member removed.' });
  } catch (err) {
    return next(err);
  }
});

router.get('/staff/attendance', requireFeature('staff_management'), async (req, res, next) => {
  try {
    const date = req.query.date || new Date().toISOString().slice(0, 10);
    const cacheKey = `owner:attendance:${req.user.pharmacy_id}:${date}`;
    const cached = await cacheGet(cacheKey);
    if (cached) return res.json({ date, attendance: cached, cached: true });
    const attendance = await repo.listAttendance(req.user.pharmacy_id, date);
    await cacheSet(cacheKey, attendance, 180);
    return res.json({ date, attendance });
  } catch (err) {
    return next(err);
  }
});

router.get('/staff/attendance/summary', requireFeature('staff_management'), async (req, res, next) => {
  try {
    const data = await repo.getAttendanceSummary(req.user.pharmacy_id, {
      from: req.query.from,
      to: req.query.to,
    });
    return res.json(data);
  } catch (err) {
    return next(err);
  }
});

router.post('/staff/attendance', requireFeature('staff_management'), async (req, res, next) => {
  try {
    const staff_id = String(req.body?.staff_id || '').trim();
    const status = String(req.body?.status || '').toUpperCase();
    const attendance_date = req.body?.attendance_date || new Date().toISOString().slice(0, 10);
    if (!staff_id || !['PRESENT', 'ABSENT', 'HALF_DAY'].includes(status)) {
      return res.status(400).json({ error: 'staff_id and status (PRESENT, ABSENT, HALF_DAY) required.' });
    }
    const record = await repo.markAttendance(req.user.pharmacy_id, {
      staff_id,
      attendance_date,
      status,
    });
    await cacheDel(`owner:attendance:${req.user.pharmacy_id}:${attendance_date}`);
    return res.json({ attendance: record });
  } catch (err) {
    return next(err);
  }
});

router.get('/staff/salaries', requireFeature('staff_management'), async (req, res, next) => {
  try {
    const cacheKey = `owner:salaries:${req.user.pharmacy_id}`;
    const cached = await cacheGet(cacheKey);
    if (cached) return res.json({ salaries: cached, cached: true });
    const salaries = await repo.listSalaries(req.user.pharmacy_id);
    await cacheSet(cacheKey, salaries, 300);
    return res.json({ salaries });
  } catch (err) {
    return next(err);
  }
});

router.post('/staff/salaries', requireFeature('staff_management'), async (req, res, next) => {
  try {
    const staff_id = String(req.body?.staff_id || '').trim();
    const salary_month = String(req.body?.salary_month || '').trim();
    const amount = Number(req.body?.amount || 0);
    const status = String(req.body?.status || 'PAID').toUpperCase();
    if (!staff_id || !/^\d{4}-\d{2}$/.test(salary_month) || !['PAID', 'PENDING'].includes(status)) {
      return res.status(400).json({ error: 'staff_id, salary_month (YYYY-MM), and valid status required.' });
    }
    const record = await repo.upsertSalaryRecord(req.user.pharmacy_id, {
      staff_id,
      salary_month,
      amount,
      status,
      paid_date: req.body?.paid_date || null,
      payment_mode: req.body?.payment_mode || 'CASH',
      notes: req.body?.notes || null,
    });
    await cacheDel(`owner:salaries:${req.user.pharmacy_id}`);
    return res.status(201).json({ salary: record });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// DAILY SALES REGISTER (fast sheet entry + 10:00 PM IST auto stock deduction)
// ============================================================================
const dailySaleSchema = z.object({
  medicine_id: z.string().min(1),
  sold_qty: z.coerce.number().int().min(1),
  entry_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
  customer_name: z.string().max(140).optional(),
});

const dailySaleBillSchema = z.object({
  entry_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional(),
  customer_name: z.string().max(140).optional(),
  items: z
    .array(
      z.object({
        medicine_id: z.string().min(1),
        sold_qty: z.coerce.number().int().min(1),
      })
    )
    .min(1)
    .max(50),
});

router.get('/daily-sales', requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const data = await repo.listDailySalesEntries(req.user.pharmacy_id, {
      date: req.query.date || null,
      search: req.query.search || '',
    });
    return res.json(data);
  } catch (err) {
    return next(err);
  }
});

router.get('/daily-sales/medicines', requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const medicines = await repo.listMedicinesWithAvailable(req.user.pharmacy_id, {
      search: req.query.search || '',
    });
    return res.json({ medicines });
  } catch (err) {
    return next(err);
  }
});

router.get('/daily-sales/export', requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const data = await repo.listDailySalesEntries(req.user.pharmacy_id, {
      date: req.query.date || null,
      search: req.query.search || '',
    });
    const escapeCsv = (val) => {
      const s = String(val ?? '');
      return /[",\n]/.test(s) ? `"${s.replace(/"/g, '""')}"` : s;
    };
    const header = ['Bill No', 'Date', 'Time', 'Customer', 'Medicine Name', 'Type', 'Unit', 'Stock Before', 'Sold Qty', 'Remaining', 'Rate', 'Total Amount', 'Status'];
    const lines = [header.join(',')];
    for (const e of data.entries) {
      lines.push(
        [
          e.bill_no || e.id,
          e.entry_date,
          e.created_at,
          e.customer_name || 'Walk-in Customer',
          e.medicine_name_snapshot,
          e.medicine_type_snapshot,
          e.unit_snapshot,
          e.stock_before,
          e.sold_qty,
          e.stock_after_preview,
          e.unit_price_snapshot ?? 0,
          e.total_price ?? 0,
          e.sync_status,
        ]
          .map(escapeCsv)
          .join(',')
      );
    }
    res.setHeader('Content-Type', 'text/csv; charset=utf-8');
    res.setHeader('Content-Disposition', `attachment; filename="daily-sales-${data.date}.csv"`);
    return res.send(lines.join('\n'));
  } catch (err) {
    return next(err);
  }
});

router.post('/daily-sales/bill', requirePasswordUpdated, requireProfileCompleted, requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const parsed = dailySaleBillSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid bill items.' });
    }
    const bill = await repo.createDailySalesBill(req.user.pharmacy_id, parsed.data, req.user.id);
    return res.status(201).json({ bill });
  } catch (err) {
    return next(err);
  }
});

router.delete('/daily-sales/bill/:billGroupId', requirePasswordUpdated, requireProfileCompleted, requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const removed = await repo.deleteDailySalesBill(req.user.pharmacy_id, req.params.billGroupId);
    if (!removed) return res.status(404).json({ error: 'Bill not found.' });
    return res.json({ message: 'Bill undone and stock restored.', ...removed });
  } catch (err) {
    return next(err);
  }
});

router.post('/daily-sales', requirePasswordUpdated, requireProfileCompleted, requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const parsed = dailySaleSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid sales entry.' });
    }
    const entry = await repo.createDailySalesEntry(req.user.pharmacy_id, parsed.data, req.user.id);
    return res.status(201).json({ entry });
  } catch (err) {
    return next(err);
  }
});

router.put('/daily-sales/:id', requirePasswordUpdated, requireProfileCompleted, requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const sold_qty = Number(req.body?.sold_qty);
    const updated = await repo.updateDailySalesEntry(req.user.pharmacy_id, req.params.id, { sold_qty });
    return res.json({ entry: updated });
  } catch (err) {
    return next(err);
  }
});

router.delete('/daily-sales/:id', requirePasswordUpdated, requireProfileCompleted, requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const removed = await repo.deleteDailySalesEntry(req.user.pharmacy_id, req.params.id);
    if (!removed) return res.status(404).json({ error: 'Entry not found.' });
    return res.json({ message: 'Entry removed.', entry: removed });
  } catch (err) {
    return next(err);
  }
});

router.post('/daily-sales/sync-now', requirePasswordUpdated, requireProfileCompleted, requireFeature('daily_sales'), async (req, res, next) => {
  try {
    const result = await executeDailySalesSync({
      pharmacyId: req.user.pharmacy_id,
      maxDate: repo.getIstDateString(),
      triggerSource: 'manual_owner',
      actorId: req.user.id,
      io: req.app.get('io'),
    });
    if (result.entriesSynced > 0) {
      await repo.logAudit({
        pharmacyId: req.user.pharmacy_id,
        actorId: req.user.id,
        actorRole: req.user.role,
        actorName: req.user.full_name,
        action: 'DAILY_SALES_SYNCED',
        entityType: 'medicine',
        entityId: req.user.pharmacy_id,
        description: `Synced ${result.entriesSynced} daily sales entries (${result.unitsDeducted} units deducted)`,
        ipAddress: req.ip,
      });
    }
    return res.json({
      message:
        result.entriesSynced > 0
          ? `Stock updated! ${result.entriesSynced} entries (${result.unitsDeducted} units) synced.`
          : 'No pending entries to sync.',
      ...result,
    });
  } catch (err) {
    return next(err);
  }
});

// ============================================================================
// PERMANENT ACCOUNT DELETION REQUEST (logs out user & alerts Super Admin)
// ============================================================================
router.post('/account/delete-request', async (req, res, next) => {
  try {
    const pharmacyBefore = await repo.getPharmacyById(req.user.pharmacy_id);
    const deletion = await repo.requestAccountDeletion({
      userId: req.user.id,
      pharmacyId: req.user.pharmacy_id,
      reason: String(req.body?.reason || 'Owner requested permanent account deletion'),
    });

    await cacheDel(`owner:profile:${req.user.pharmacy_id}`);
    await cacheDel(`owner:medicines:${req.user.pharmacy_id}`);
    if (pharmacyBefore?.slug) {
      await cacheDel(`public:pharmacy:${pharmacyBefore.slug}`);
      await cacheDel(`public:medicines:${pharmacyBefore.slug}`);
    }

    await repo.logAudit({
      pharmacyId: req.user.pharmacy_id,
      actorId: req.user.id,
      actorRole: req.user.role,
      actorName: req.user.full_name,
      action: 'ACCOUNT_DELETION_REQUESTED',
      entityType: 'pharmacy',
      entityId: req.user.pharmacy_id,
      description: `Owner permanently deleted / deactivated account for "${deletion.pharmacy_name}"`,
      ipAddress: req.ip,
    });

    const io = req.app.get('io');
    if (io) {
      io.to('admin:lobby').emit('account:deletion_requested', deletion);
    }

    return res.status(200).json({
      message: 'Account deletion request submitted to Admin and your session has been terminated.',
      deletion,
    });
  } catch (err) {
    return next(err);
  }
});

module.exports = router;
