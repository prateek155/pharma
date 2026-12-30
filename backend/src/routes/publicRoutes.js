const express = require('express');
const { z } = require('zod');
const env = require('../config/env');
const { slugifyPharmacyName } = require('../config/crypto');
const {
  RESERVED_SUBDOMAINS,
  STOREFRONT_TEMPLATES,
  VALID_TEMPLATE_IDS,
} = require('../config/featureRegistry');
const { CACHE_TTL, cacheGet, cacheSet } = require('../config/redis');
const { fetchAndDecryptDocument } = require('../services/documentVaultService');
const repo = require('../db/repository');
const clinicRepo = require('../db/clinicRepository');

const router = express.Router();

const inquirySchema = z.object({
  pharmacy_name: z.string().min(2).max(160),
  owner_name: z.string().min(2).max(120),
  contact_no: z.string().min(6).max(30),
  email: z.string().email().optional().or(z.literal('')),
  city: z.string().min(2).max(100),
  state: z.string().min(2).max(100),
  plan_name: z.string().max(80).optional().nullable(),
  billing_cycle: z.string().max(40).optional().nullable(),
  plan_price: z.string().max(40).optional().nullable(),
  message: z.string().max(1000).optional(),
});

router.get('/health', (_req, res) => {
  res.json({
    status: 'ok',
    service: 'PharmaHub API',
    mode: repo.useMock() ? 'dev-mock-store' : 'neon-postgresql',
    domain: env.appDomain,
    timestamp: new Date().toISOString(),
  });
});

// Check subdomain availability & premium pricing
router.get('/subdomain/check', async (req, res, next) => {
  try {
    const slug = slugifyPharmacyName(String(req.query.slug || ''));
    if (!slug || slug.length < 2) {
      return res.status(400).json({ error: 'Enter at least 2 characters to check availability.' });
    }
    if (RESERVED_SUBDOMAINS.has(slug)) {
      return res.json({
        slug,
        available: false,
        reserved: true,
        isPremium: false,
        reason: 'This subdomain name is reserved by the platform.',
      });
    }
    const existingPharmacy = await repo.getPharmacyBySlug(slug);
    const existingClinic = await clinicRepo.getClinicBySlug(slug);
    if (existingPharmacy || existingClinic) {
      return res.json({
        slug,
        available: false,
        reserved: false,
        isPremium: Boolean(existingPharmacy?.is_premium_slug || existingClinic?.is_premium_slug),
        reason: 'This subdomain is already taken.',
      });
    }
    const premiumEntry = await repo.getPremiumSubdomainBySlug(slug);
    return res.json({
      slug,
      available: true,
      reserved: false,
      isPremium: Boolean(premiumEntry),
      price: premiumEntry ? premiumEntry.price : 0,
      billingCycle: premiumEntry ? premiumEntry.billing_cycle : 'FREE',
      notes: premiumEntry?.notes || null,
      fullDomain: `${slug}.${env.appDomain}`,
    });
  } catch (err) {
    return next(err);
  }
});

// List available premium subdomains
router.get('/premium-subdomains', async (_req, res, next) => {
  try {
    const pool = await repo.listPremiumSubdomains();
    const enriched = [];
    for (const d of pool) {
      const taken = await repo.getPharmacyBySlug(d.slug);
      enriched.push({
        id: d.id,
        slug: d.slug,
        fullDomain: `${d.slug}.${env.appDomain}`,
        price: d.price,
        billingCycle: d.billing_cycle,
        notes: d.notes,
        available: !taken,
      });
    }
    return res.json({ domains: enriched });
  } catch (err) {
    return next(err);
  }
});

// Available storefront templates metadata
router.get('/templates', (_req, res) => {
  res.json({ templates: STOREFRONT_TEMPLATES });
});

// Public inquiry submission from landing page
router.post('/inquiries', async (req, res, next) => {
  try {
    const parsed = inquirySchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid inquiry.' });
    }
    const created = await repo.createInquiry({
      ...parsed.data,
      email: parsed.data.email || null,
    });
    return res.status(201).json({
      message: 'Thank you! Our team will contact you shortly.',
      inquiryId: created.id,
    });
  } catch (err) {
    return next(err);
  }
});

/**
 * STRICTLY READ-ONLY public pharmacy catalog endpoint.
 * Accessible via `<slug>.pharmahub.in` or `GET /api/public/storefront/:slug`.
 * NEVER exposes passwords, emails, audit logs, billing records, or encrypted documents.
 */
async function handleReadOnlyStorefront(req, res, next) {
  try {
    const slug = String(req.params.slug || req.pharmacySubdomainSlug || '').trim().toLowerCase();
    if (!slug) return res.status(400).json({ error: 'Pharmacy subdomain slug is required.' });

    const pharmacyCacheKey = `public:pharmacy:${slug}`;
    const medicinesCacheKey = `public:medicines:${slug}`;
    const search = String(req.query.search || '').trim();

    let pharmacyCached = false;
    let medicinesCached = false;

    let cachedPharmacyEntry = await cacheGet(pharmacyCacheKey);
    if (cachedPharmacyEntry) {
      pharmacyCached = true;
    } else {
      const pharmacy = await repo.getPharmacyBySlug(slug);
      if (!pharmacy || pharmacy.subdomain_status !== 'ACTIVE' || !pharmacy.is_active) {
        return res.status(404).json({
          error: 'This pharmacy public page is not released or currently unavailable.',
        });
      }

      const access = await repo.buildPharmacyAccessInfo(pharmacy);
      const hasWhatsappFeature = access.enabledFeatures.includes('whatsapp_button');
      const hasPremiumTemplates = access.enabledFeatures.includes('premium_templates');
      const requestedTemplate = String(pharmacy.storefront_template || 'classic_blue');
      const templateMeta = STOREFRONT_TEMPLATES.find((t) => t.id === requestedTemplate);
      const effectiveTemplate =
        templateMeta && (!templateMeta.isPremium || hasPremiumTemplates)
          ? templateMeta.id
          : 'classic_blue';

      cachedPharmacyEntry = {
        pharmacyId: pharmacy.id,
        fallbackUpdatedAt: pharmacy.updated_at,
        publicPharmacy: {
          name: pharmacy.name,
          slug: pharmacy.slug,
          publicUrl: `https://${pharmacy.slug}.${env.appDomain}`,
          ownerName: pharmacy.owner_name,
          contactNo: pharmacy.contact_no,
          whatsappNumber: hasWhatsappFeature ? pharmacy.whatsapp_number || null : null,
          whatsappMessage: hasWhatsappFeature ? pharmacy.whatsapp_message || null : null,
          storefrontTemplate: effectiveTemplate,
          address: pharmacy.address,
          city: pharmacy.city,
          state: pharmacy.state,
          pincode: pharmacy.pincode,
          shopRegistrationNo: pharmacy.shop_registration_no,
          licenseNo: pharmacy.license_no,
          licenseHolderName: pharmacy.license_holder_name || pharmacy.owner_name || null,
          licenseType: pharmacy.license_type || 'Drugs & Cosmetic License (Form 20/21)',
          issuingAuthority: pharmacy.issuing_authority || null,
          licenseIssueDate: pharmacy.license_issue_date || null,
          licenseValidUntil: pharmacy.license_valid_until || null,
          pharmacistName: pharmacy.pharmacist_name || pharmacy.owner_name || null,
          pharmacistQualification: pharmacy.pharmacist_qualification || null,
          pharmacistRegNo: pharmacy.pharmacist_reg_no || null,
          pharmacistAuthority: pharmacy.pharmacist_authority || null,
          pharmacistStatus: pharmacy.pharmacist_status || 'Currently Appointed',
          pharmacistPhotoUrl: pharmacy.pharmacist_photo_doc_id
            ? `/api/public/storefront/${encodeURIComponent(pharmacy.slug)}/pharmacist-photo`
            : null,
          verified: Boolean(pharmacy.profile_completed),
          releasedAt: pharmacy.subdomain_released_at,
        },
      };
      await cacheSet(pharmacyCacheKey, cachedPharmacyEntry, CACHE_TTL.PUBLIC_PHARMACY);
    }

    let medicineBundle = null;
    if (!search) {
      medicineBundle = await cacheGet(medicinesCacheKey);
      if (medicineBundle) {
        medicinesCached = true;
      }
    }

    if (!medicineBundle) {
      const medicines = await repo.listMedicines(cachedPharmacyEntry.pharmacyId, {
        search,
        publicOnly: true,
      });
      const history = await repo.getPharmacyWeeklyHistory(cachedPharmacyEntry.pharmacyId, 1);
      medicineBundle = {
        lastUpdatedAt: history[0]?.last_updated_at || cachedPharmacyEntry.fallbackUpdatedAt,
        summary: {
          totalMedicines: medicines.length,
          inStockCount: medicines.filter((m) => Number(m.quantity) > 0).length,
        },
        medicines,
      };
      if (!search) {
        await cacheSet(medicinesCacheKey, medicineBundle, CACHE_TTL.PUBLIC_MEDICINES);
      }
    }

    const previewTpl = String(req.query.previewTemplate || '').trim();
    const activeTpl = VALID_TEMPLATE_IDS.has(previewTpl)
      ? previewTpl
      : cachedPharmacyEntry.publicPharmacy.storefrontTemplate || 'classic_blue';

    return res.json({
      readOnly: true,
      pharmacy: {
        ...cachedPharmacyEntry.publicPharmacy,
        storefrontTemplate: activeTpl,
        lastUpdatedAt: medicineBundle.lastUpdatedAt,
      },
      summary: medicineBundle.summary,
      medicines: medicineBundle.medicines,
      cached: pharmacyCached && medicinesCached,
      cache: {
        pharmacyCached,
        medicinesCached,
      },
    });
  } catch (err) {
    return next(err);
  }
}

router.get('/storefront/:slug/pharmacist-photo', async (req, res, next) => {
  try {
    const slug = String(req.params.slug || '').trim().toLowerCase();
    if (!slug) return res.status(400).end();
    const pharmacy = await repo.getPharmacyBySlug(slug);
    if (
      !pharmacy ||
      pharmacy.subdomain_status !== 'ACTIVE' ||
      !pharmacy.is_active ||
      !pharmacy.pharmacist_photo_doc_id
    ) {
      return res.status(404).end();
    }
    const decrypted = await fetchAndDecryptDocument({
      docId: pharmacy.pharmacist_photo_doc_id,
      pharmacyId: pharmacy.id,
    });
    if (!decrypted) return res.status(404).end();
    res.setHeader('Content-Type', 'image/webp');
    res.setHeader('Cache-Control', 'public, max-age=3600');
    res.setHeader('X-Content-Type-Options', 'nosniff');
    return res.send(decrypted.buffer);
  } catch (err) {
    return next(err);
  }
});

router.get('/storefront/:slug', handleReadOnlyStorefront);
router.get('/storefront', handleReadOnlyStorefront);

// Block ALL write methods on public storefront strictly
router.all('/storefront*', (_req, res) => {
  res.status(403).json({
    error: 'Public pharmacy subdomain is strictly read-only. Modifications are forbidden.',
  });
});

// ============================================================================
// CLINIC & MEDICAL LAB PUBLIC ENDPOINTS (Completely Isolated!)
// ============================================================================
const clinicInquirySchema = z.object({
  clinic_name: z.string().min(2).max(160),
  entity_type: z.enum(['CLINIC', 'LAB', 'BOTH']).default('CLINIC'),
  owner_name: z.string().min(2).max(120),
  contact_no: z.string().min(6).max(30),
  email: z.string().email().optional().or(z.literal('')),
  city: z.string().min(2).max(100),
  state: z.string().min(2).max(100),
  plan_name: z.string().max(80).optional().nullable(),
  billing_cycle: z.string().max(40).optional().nullable(),
  plan_price: z.string().max(40).optional().nullable(),
  message: z.string().max(1000).optional(),
});

router.get('/clinic-plans', async (_req, res, next) => {
  try {
    return res.json({ plans: await clinicRepo.listClinicPlans() });
  } catch (err) {
    return next(err);
  }
});

router.post('/clinic-inquiries', async (req, res, next) => {
  try {
    const parsed = clinicInquirySchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid inquiry.' });
    }
    const created = await clinicRepo.createClinicInquiry({
      ...parsed.data,
      email: parsed.data.email || null,
    });
    return res.status(201).json({
      message: 'Thank you! Our Clinic & Lab onboarding team will contact you shortly.',
      inquiryId: created.id,
    });
  } catch (err) {
    return next(err);
  }
});

async function handleClinicStorefront(req, res, next) {
  try {
    const slug = String(req.params.slug || req.pharmacySubdomainSlug || '').trim().toLowerCase();
    if (!slug) return res.status(400).json({ error: 'Clinic/Lab subdomain slug required.' });

    const infoKey = `public-clinic:info:${slug}`;
    const servicesKey = `public-clinic:services:${slug}`;

    let infoEntry = await cacheGet(infoKey);
    if (!infoEntry) {
      const clinic = await clinicRepo.getClinicBySlug(slug);
      if (!clinic || clinic.subdomain_status !== 'ACTIVE' || !clinic.is_active) {
        return res.status(404).json({
          error: 'This clinic/lab public page is not released or currently unavailable.',
        });
      }
      const access = await clinicRepo.buildClinicAccessInfo(clinic);
      const timings = access.enabledFeatures.includes('timings')
        ? await clinicRepo.getClinicTimings(clinic.id)
        : [];
      infoEntry = {
        clinicId: clinic.id,
        publicClinic: {
          name: clinic.name,
          entityType: clinic.entity_type,
          slug: clinic.slug,
          publicUrl: `https://${clinic.slug}.${env.appDomain}`,
          ownerName: clinic.owner_name,
          contactNo: clinic.contact_no,
          address: clinic.address,
          city: clinic.city,
          state: clinic.state,
          pincode: clinic.pincode,
          registrationNo: clinic.registration_no,
          about: clinic.about,
          whatsappNumber: access.enabledFeatures.includes('whatsapp_button')
            ? clinic.whatsapp_number || null
            : null,
          whatsappMessage: access.enabledFeatures.includes('whatsapp_button')
            ? clinic.whatsapp_message || null
            : null,
          onlineBookingEnabled: access.enabledFeatures.includes('online_booking'),
        },
        timings,
      };
      await cacheSet(infoKey, infoEntry, CACHE_TTL.PUBLIC_CLINIC_INFO);
    }

    let services = await cacheGet(servicesKey);
    if (!services) {
      services = await clinicRepo.listClinicServices(infoEntry.clinicId, { publicOnly: true });
      await cacheSet(servicesKey, services, CACHE_TTL.PUBLIC_CLINIC_SERVICES);
    }

    return res.json({
      clinic: infoEntry.publicClinic,
      timings: infoEntry.timings,
      services,
    });
  } catch (err) {
    return next(err);
  }
}

router.get('/clinic-storefront/:slug', handleClinicStorefront);
router.get('/clinic-storefront', handleClinicStorefront);

const publicBookingSchema = z.object({
  service_id: z.string().optional().nullable(),
  patient_name: z.string().min(2).max(140),
  patient_phone: z.string().min(6).max(30),
  booking_date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/),
  booking_slot: z.string().max(60).optional(),
  notes: z.string().max(400).optional(),
});

async function handlePublicBooking(req, res, next) {
  try {
    const slug = String(req.params.slug || req.pharmacySubdomainSlug || '').trim().toLowerCase();
    const clinic = await clinicRepo.getClinicBySlug(slug);
    if (!clinic || clinic.subdomain_status !== 'ACTIVE' || !clinic.is_active) {
      return res.status(404).json({ error: 'Clinic/Lab page not available for booking.' });
    }
    const access = await clinicRepo.buildClinicAccessInfo(clinic);
    if (!access.enabledFeatures.includes('online_booking')) {
      return res.status(403).json({
        error: 'Online booking is not enabled on this clinic plan.',
      });
    }
    const parsed = publicBookingSchema.safeParse(req.body);
    if (!parsed.success) {
      return res.status(400).json({ error: parsed.error.issues[0]?.message || 'Invalid booking details.' });
    }
    const booking = await clinicRepo.createClinicBooking(clinic.id, parsed.data);
    return res.status(201).json({
      booking,
      message: `Booking request submitted! Ref: ${booking.booking_no}`,
    });
  } catch (err) {
    return next(err);
  }
}

router.post('/clinic-storefront/:slug/bookings', handlePublicBooking);
router.post('/clinic-storefront/bookings', handlePublicBooking);

module.exports = router;
