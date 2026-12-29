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
    if (existingPharmacy) {
      return res.json({
        slug,
        available: false,
        reserved: false,
        isPremium: Boolean(existingPharmacy.is_premium_slug),
        reason: 'This subdomain is already taken by another pharmacy.',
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

router.get('/storefront/:slug', handleReadOnlyStorefront);
router.get('/storefront', handleReadOnlyStorefront);

// Block ALL write methods on public storefront strictly
router.all('/storefront*', (_req, res) => {
  res.status(403).json({
    error: 'Public pharmacy subdomain is strictly read-only. Modifications are forbidden.',
  });
});

module.exports = router;
