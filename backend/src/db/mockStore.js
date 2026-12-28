const crypto = require('crypto');
const bcrypt = require('bcryptjs');
const env = require('../config/env');
const { slugifyPharmacyName } = require('../config/crypto');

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
  };

  function uniqueSlug(baseName) {
    const base = slugifyPharmacyName(baseName) || 'pharmacy';
    let slug = base;
    let counter = 2;
    while (state.pharmacies.some((p) => p.slug === slug)) {
      slug = `${base}-${counter++}`;
    }
    return slug;
  }

  return { state, uuid, uniqueSlug };
}

module.exports = { createMockStore };
