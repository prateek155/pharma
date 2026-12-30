const fs = require('fs/promises');
const path = require('path');
const bcrypt = require('bcryptjs');
const env = require('../config/env');
const { DEFAULT_PLANS, INITIAL_PREMIUM_SUBDOMAINS } = require('../config/featureRegistry');
const { DEFAULT_CLINIC_PLANS } = require('../config/clinicFeatureRegistry');
const { query, getPool } = require('../config/neon');

async function initDatabase() {
  if (!getPool()) {
    console.log('[DB Init] No DATABASE_URL configured; skipping Neon migration.');
    return;
  }

  const schemaPath = path.resolve(__dirname, 'schema.sql');
  const schemaSql = await fs.readFile(schemaPath, 'utf8');
  await query(schemaSql);

  // Safe idempotent column migrations for existing Neon databases
  await query(`
    ALTER TABLE inquiries
      ADD COLUMN IF NOT EXISTS plan_name VARCHAR(80),
      ADD COLUMN IF NOT EXISTS billing_cycle VARCHAR(40),
      ADD COLUMN IF NOT EXISTS plan_price VARCHAR(40);
    ALTER TABLE daily_sales_entries
      ADD COLUMN IF NOT EXISTS bill_group_id UUID,
      ADD COLUMN IF NOT EXISTS bill_no VARCHAR(40),
      ADD COLUMN IF NOT EXISTS customer_name VARCHAR(140),
      ADD COLUMN IF NOT EXISTS unit_price_snapshot NUMERIC(12, 2) NOT NULL DEFAULT 0,
      ADD COLUMN IF NOT EXISTS total_price NUMERIC(12, 2) NOT NULL DEFAULT 0;
    ALTER TABLE pharmacies
      ADD COLUMN IF NOT EXISTS pharmacist_photo_doc_id VARCHAR(120),
      ADD COLUMN IF NOT EXISTS license_holder_name VARCHAR(140),
      ADD COLUMN IF NOT EXISTS license_type VARCHAR(120),
      ADD COLUMN IF NOT EXISTS issuing_authority VARCHAR(220),
      ADD COLUMN IF NOT EXISTS license_issue_date DATE,
      ADD COLUMN IF NOT EXISTS license_valid_until DATE,
      ADD COLUMN IF NOT EXISTS pharmacist_name VARCHAR(140),
      ADD COLUMN IF NOT EXISTS pharmacist_qualification VARCHAR(100),
      ADD COLUMN IF NOT EXISTS pharmacist_reg_no VARCHAR(100),
      ADD COLUMN IF NOT EXISTS pharmacist_authority VARCHAR(200),
      ADD COLUMN IF NOT EXISTS pharmacist_status VARCHAR(60) DEFAULT 'Currently Appointed',
      ADD COLUMN IF NOT EXISTS whatsapp_number VARCHAR(20),
      ADD COLUMN IF NOT EXISTS whatsapp_message VARCHAR(240),
      ADD COLUMN IF NOT EXISTS storefront_template VARCHAR(40) NOT NULL DEFAULT 'classic_blue',
      ADD COLUMN IF NOT EXISTS plan_code VARCHAR(40) NOT NULL DEFAULT 'starter_99',
      ADD COLUMN IF NOT EXISTS plan_expires_at TIMESTAMPTZ,
      ADD COLUMN IF NOT EXISTS is_premium_slug BOOLEAN NOT NULL DEFAULT FALSE;
    ALTER TABLE medicines
      ALTER COLUMN purchase_price DROP NOT NULL,
      ALTER COLUMN purchase_price DROP DEFAULT;
  `);

  // Allow pharmacist_photo category in existing Neon DB constraint
  await query(`
    DO $$
    BEGIN
      IF EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'document_records_doc_category_check'
      ) THEN
        ALTER TABLE document_records DROP CONSTRAINT document_records_doc_category_check;
      END IF;
      ALTER TABLE document_records
        ADD CONSTRAINT document_records_doc_category_check
        CHECK (doc_category IN ('license', 'shop_registration', 'shop_photo', 'pharmacist_photo', 'gst_certificate', 'other'));
    END $$;
  `);

  // Ensure users supports clinic_owner role & clinic_id column on existing Neon DBs
  await query(`
    ALTER TABLE users ADD COLUMN IF NOT EXISTS clinic_id UUID;
    DO $$
    BEGIN
      IF EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'users_role_check'
      ) THEN
        ALTER TABLE users DROP CONSTRAINT users_role_check;
      END IF;
      ALTER TABLE users
        ADD CONSTRAINT users_role_check
        CHECK (role IN ('super_admin', 'owner', 'clinic_owner'));
    END $$;
  `);

  // Seed default clinic plans (idempotent)
  for (const plan of DEFAULT_CLINIC_PLANS) {
    await query(
      `INSERT INTO clinic_plans (code, name, price_monthly, description, features, sort_order, is_active)
       VALUES ($1, $2, $3, $4, $5::jsonb, $6, TRUE)
       ON CONFLICT (code) DO NOTHING`,
      [
        plan.code,
        plan.name,
        plan.price_monthly,
        plan.description,
        JSON.stringify(plan.features),
        plan.sort_order,
      ]
    );
  }

  // Seed default plans (idempotent — preserves Admin customizations once created)
  for (const plan of DEFAULT_PLANS) {
    await query(
      `INSERT INTO plans (code, name, price_monthly, description, features, sort_order, is_active)
       VALUES ($1, $2, $3, $4, $5::jsonb, $6, TRUE)
       ON CONFLICT (code) DO NOTHING`,
      [
        plan.code,
        plan.name,
        plan.price_monthly,
        plan.description,
        JSON.stringify(plan.features),
        plan.sort_order,
      ]
    );
  }

  // Seed 4 initial random premium domains ONLY when the table is completely empty
  // (so if Super Admin deletes all 4 later, they stay deleted across restarts!)
  const premCount = await query('SELECT COUNT(*)::int AS cnt FROM premium_subdomains');
  if ((premCount.rows[0]?.cnt || 0) === 0) {
    for (const d of INITIAL_PREMIUM_SUBDOMAINS) {
      await query(
        `INSERT INTO premium_subdomains (slug, price, billing_cycle, notes, is_active)
         VALUES ($1, $2, $3, $4, TRUE)
         ON CONFLICT (slug) DO NOTHING`,
        [d.slug, d.price, d.billing_cycle, d.notes]
      );
    }
  }

  console.log('[DB Init] Neon PostgreSQL schema & migrations applied cleanly.');

  // Seed ONLY initial Super Admin account (hashed with bcrypt cost 12) — zero sample/demo pharmacies or data.
  const existing = await query('SELECT id FROM users WHERE login_id = $1 LIMIT 1', [
    env.seedSuperAdmin.email.toLowerCase(),
  ]);

  if (existing.rowCount === 0) {
    const hash = await bcrypt.hash(env.seedSuperAdmin.password, 12);
    await query(
      `INSERT INTO users (login_id, email, password_hash, full_name, role, must_change_password, is_active)
       VALUES ($1, $2, $3, $4, 'super_admin', FALSE, TRUE)`,
      [
        env.seedSuperAdmin.email.toLowerCase(),
        env.seedSuperAdmin.email.toLowerCase(),
        hash,
        env.seedSuperAdmin.name,
      ]
    );
    console.log(`[DB Init] Seeded Super Admin: ${env.seedSuperAdmin.email}`);
  } else {
    console.log('[DB Init] Super Admin already exists.');
  }
}

if (require.main === module) {
  initDatabase()
    .then(() => process.exit(0))
    .catch((err) => {
      console.error('[DB Init] Failed:', err);
      process.exit(1);
    });
}

module.exports = { initDatabase };
