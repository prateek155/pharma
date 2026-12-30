const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const env = require('../config/env');
const { slugifyPharmacyName } = require('../config/crypto');
const { DEFAULT_PLANS, INITIAL_PREMIUM_SUBDOMAINS } = require('../config/featureRegistry');
const { DEFAULT_CLINIC_PLANS } = require('../config/clinicFeatureRegistry');

function uuid() {
  return crypto.randomUUID();
}

/**
 * Clean empty in-memory store (NO sample/demo data).
 * Activated ONLY for explicit local tests (`USE_MOCK_STORE=true` outside production).
 * Production ALWAYS uses Neon PostgreSQL.
 */
function createMockStore() {
  const iso = () => new Date().toISOString();
  const superAdminId = uuid();
  const adminHash = bcrypt.hashSync(env.seedSuperAdmin.password, 12);

  const state = {
    pharmacies: [],
    users: [
      {
        id: superAdminId,
        firebase_uid: null,
        fcm_token: null,
        login_id: env.seedSuperAdmin.email.toLowerCase(),
        email: env.seedSuperAdmin.email.toLowerCase(),
        password_hash: adminHash,
        full_name: env.seedSuperAdmin.name,
        phone: null,
        role: 'super_admin',
        pharmacy_id: null,
        clinic_id: null,
        must_change_password: false,
        password_change_deadline: null,
        password_changed_at: iso(),
        is_active: true,
        last_login_at: null,
        created_at: iso(),
        updated_at: iso(),
      },
    ],
    document_records: [],
    medicines: [],
    bills: [],
    medicine_update_history: [],
    audit_logs: [],
    inquiries: [],
    subscriptions: [],
    chat_messages: [],
    password_reset_requests: [],
    doctors: [],
    suppliers: [],
    staff_members: [],
    staff_attendance: [],
    staff_salaries: [],
    account_deletion_requests: [],
    daily_sales_entries: [],
    nightly_stock_sync_runs: [],
    notifications: [],
    plans: DEFAULT_PLANS.map((p) => ({
      ...p,
      features: [...p.features],
      is_active: true,
      updated_by: null,
      created_at: iso(),
      updated_at: iso(),
    })),
    premium_subdomains: INITIAL_PREMIUM_SUBDOMAINS.map((d) => ({
      id: uuid(),
      ...d,
      is_active: true,
      created_by: superAdminId,
      created_at: iso(),
    })),
    // Completely isolated Clinic & Medical Labs collections
    clinics: [],
    clinic_plans: DEFAULT_CLINIC_PLANS.map((p) => ({
      ...p,
      features: [...p.features],
      is_active: true,
      updated_by: null,
      created_at: iso(),
      updated_at: iso(),
    })),
    clinic_services: [],
    clinic_staff: [],
    clinic_timings: [],
    clinic_bookings: [],
    clinic_payments: [],
    clinic_inquiries: [],
    clinic_subscriptions: [],
  };

  function slugTakenAcrossVerticals(candidate) {
    return (
      state.pharmacies.some((p) => p.slug === candidate) ||
      state.clinics.some((c) => c.slug === candidate)
    );
  }

  function uniqueSlug(baseName, cityName = '') {
    const base = slugifyPharmacyName(baseName) || 'store';
    if (!slugTakenAcrossVerticals(base)) return base;
    const citySlug = slugifyPharmacyName(cityName || '');
    const cityCandidate = citySlug ? `${base}-${citySlug}` : base;
    if (citySlug && !slugTakenAcrossVerticals(cityCandidate)) {
      return cityCandidate;
    }
    let counter = 2;
    let slug = `${cityCandidate}-${counter}`;
    while (slugTakenAcrossVerticals(slug)) {
      slug = `${cityCandidate}-${++counter}`;
    }
    return slug;
  }

  return { state, uuid, uniqueSlug };
}

module.exports = { createMockStore };
