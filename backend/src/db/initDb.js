const fs = require('fs/promises');
const path = require('path');
const bcrypt = require('bcryptjs');
const env = require('../config/env');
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
  `);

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
