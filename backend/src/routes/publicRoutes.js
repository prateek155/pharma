const express = require('express');
const { z } = require('zod');
const env = require('../config/env');
const { cacheGet, cacheSet } = require('../config/redis');
const repo = require('../db/repository');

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

    const cacheKey = `public:storefront:${slug}`;
    const search = String(req.query.search || '').trim();

    if (!search) {
      const cached = await cacheGet(cacheKey);
      if (cached) {
        return res.json({ ...cached, cached: true });
      }
    }

    const pharmacy = await repo.getPharmacyBySlug(slug);
    if (!pharmacy || pharmacy.subdomain_status !== 'ACTIVE' || !pharmacy.is_active) {
      return res.status(404).json({
        error: 'This pharmacy public page is not released or currently unavailable.',
      });
    }

    const medicines = await repo.listMedicines(pharmacy.id, {
      search,
      publicOnly: true,
    });
    const history = await repo.getPharmacyWeeklyHistory(pharmacy.id, 1);

    const payload = {
      readOnly: true,
      pharmacy: {
        name: pharmacy.name,
        slug: pharmacy.slug,
        publicUrl: `https://${pharmacy.slug}.${env.appDomain}`,
        ownerName: pharmacy.owner_name,
        contactNo: pharmacy.contact_no,
        address: pharmacy.address,
        city: pharmacy.city,
        state: pharmacy.state,
        pincode: pharmacy.pincode,
        shopRegistrationNo: pharmacy.shop_registration_no,
        licenseNo: pharmacy.license_no,
        verified: Boolean(pharmacy.profile_completed),
        lastUpdatedAt: history[0]?.last_updated_at || pharmacy.updated_at,
        releasedAt: pharmacy.subdomain_released_at,
      },
      summary: {
        totalMedicines: medicines.length,
        inStockCount: medicines.filter((m) => Number(m.quantity) > 0).length,
      },
      medicines,
    };

    if (!search) {
      await cacheSet(cacheKey, payload, 120);
    }

    return res.json(payload);
  } catch (err) {
    return next(err);
  }
}

router.get('/storefront/:slug', handleReadOnlyStorefront);
router.get('/storefront', handleReadOnlyStorefront);

// Block ALL write methods on public storefront strictly
router.all('/storefront*', (_req, res) => {
  res.status(403).json({
    error: 'Public pharmacy subdomain is strictly read-only. Modifications are forbidden.',
  });
});

module.exports = router;
