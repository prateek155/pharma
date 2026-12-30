-- ============================================================================
-- PharmaHub SaaS — Neon PostgreSQL Schema
-- Stores all structured records. Binary encrypted .webp documents live ONLY in
-- Firestore (encrypted_documents/{docId}/chunks/{index}) as AES-256-GCM blobs.
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";

-- 1. Pharmacies
CREATE TABLE IF NOT EXISTS pharmacies (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(160) NOT NULL,
  slug VARCHAR(80) UNIQUE NOT NULL,
  owner_name VARCHAR(120) NOT NULL,
  contact_no VARCHAR(30) NOT NULL,
  email VARCHAR(160),
  address TEXT,
  city VARCHAR(100) NOT NULL,
  state VARCHAR(100) NOT NULL,
  pincode VARCHAR(20),
  shop_registration_no VARCHAR(100),
  license_no VARCHAR(100),
  license_holder_name VARCHAR(140),
  license_type VARCHAR(120),
  issuing_authority VARCHAR(220),
  license_issue_date DATE,
  license_valid_until DATE,
  pharmacist_name VARCHAR(140),
  pharmacist_qualification VARCHAR(100),
  pharmacist_reg_no VARCHAR(100),
  pharmacist_authority VARCHAR(200),
  pharmacist_status VARCHAR(60) DEFAULT 'Currently Appointed',
  license_doc_id VARCHAR(120),          -- Reference to Firestore encrypted vault docId (Optional)
  shop_photo_doc_id VARCHAR(120),       -- Reference to Firestore encrypted vault docId (Optional)
  pharmacist_photo_doc_id VARCHAR(120), -- Reference to Firestore encrypted vault docId (COMPULSORY)
  whatsapp_number VARCHAR(20),          -- Owner-configured WhatsApp number for public subdomain icon
  whatsapp_message VARCHAR(240),        -- Optional default WhatsApp greeting message
  storefront_template VARCHAR(40) NOT NULL DEFAULT 'classic_blue',
  plan_code VARCHAR(40) NOT NULL DEFAULT 'starter_99',
  plan_expires_at TIMESTAMPTZ,
  is_premium_slug BOOLEAN NOT NULL DEFAULT FALSE,
  app_notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  whatsapp_notifications_enabled BOOLEAN NOT NULL DEFAULT FALSE,
  profile_completed BOOLEAN NOT NULL DEFAULT FALSE,
  profile_completed_at TIMESTAMPTZ,
  subdomain_status VARCHAR(20) NOT NULL DEFAULT 'PENDING'
    CHECK (subdomain_status IN ('PENDING', 'READY', 'ACTIVE', 'SUSPENDED')),
  subdomain_released_at TIMESTAMPTZ,
  subdomain_released_by UUID,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Users (Super Admin + Pharmacy Owners)
CREATE TABLE IF NOT EXISTS users (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  firebase_uid VARCHAR(128) UNIQUE,
  fcm_token TEXT,
  login_id VARCHAR(120) UNIQUE NOT NULL,   -- Email or generated pharmacy login ID
  email VARCHAR(160),
  password_hash TEXT NOT NULL,
  full_name VARCHAR(120) NOT NULL,
  phone VARCHAR(30),
  role VARCHAR(20) NOT NULL CHECK (role IN ('super_admin', 'owner', 'clinic_owner')),
  pharmacy_id UUID REFERENCES pharmacies(id) ON DELETE SET NULL,
  clinic_id UUID,
  must_change_password BOOLEAN NOT NULL DEFAULT FALSE,
  password_change_deadline TIMESTAMPTZ,
  password_changed_at TIMESTAMPTZ,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  last_login_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. Encrypted Document Registry (metadata pointer only; ciphertext in Firestore)
CREATE TABLE IF NOT EXISTS document_records (
  id VARCHAR(120) PRIMARY KEY,            -- Matches Firestore encrypted_documents/{docId}
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  doc_category VARCHAR(40) NOT NULL
    CHECK (doc_category IN ('license', 'shop_registration', 'shop_photo', 'pharmacist_photo', 'gst_certificate', 'other')),
  storage_backend VARCHAR(30) NOT NULL DEFAULT 'firestore_vault',
  encrypted_format VARCHAR(40) NOT NULL DEFAULT 'aes-256-gcm-webp',
  chunk_count INTEGER NOT NULL DEFAULT 1,
  plain_size_bytes INTEGER NOT NULL DEFAULT 0,
  encrypted_size_bytes INTEGER NOT NULL DEFAULT 0,
  uploaded_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ============================================================================
-- CLINIC & MEDICAL LABS VERTICAL (100% Isolated from Pharmacy Tables)
-- ============================================================================

CREATE TABLE IF NOT EXISTS clinics (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  name VARCHAR(160) NOT NULL,
  entity_type VARCHAR(16) NOT NULL DEFAULT 'CLINIC'
    CHECK (entity_type IN ('CLINIC', 'LAB', 'BOTH')),
  slug VARCHAR(80) UNIQUE NOT NULL,
  owner_name VARCHAR(120) NOT NULL,
  contact_no VARCHAR(30) NOT NULL,
  email VARCHAR(160),
  address TEXT,
  city VARCHAR(100) NOT NULL,
  state VARCHAR(100) NOT NULL,
  pincode VARCHAR(20),
  registration_no VARCHAR(100),
  whatsapp_number VARCHAR(20),
  whatsapp_message VARCHAR(240),
  about TEXT,
  plan_code VARCHAR(40) NOT NULL DEFAULT 'clinic_basic',
  plan_expires_at TIMESTAMPTZ,
  is_premium_slug BOOLEAN NOT NULL DEFAULT FALSE,
  profile_completed BOOLEAN NOT NULL DEFAULT FALSE,
  subdomain_status VARCHAR(20) NOT NULL DEFAULT 'PENDING'
    CHECK (subdomain_status IN ('PENDING', 'READY', 'ACTIVE', 'SUSPENDED')),
  subdomain_released_at TIMESTAMPTZ,
  subdomain_released_by UUID,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS clinic_plans (
  code VARCHAR(40) PRIMARY KEY,
  name VARCHAR(80) NOT NULL,
  price_monthly NUMERIC(12, 2) NOT NULL DEFAULT 0,
  description TEXT,
  features JSONB NOT NULL DEFAULT '[]'::jsonb,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  updated_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS clinic_services (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clinic_id UUID NOT NULL REFERENCES clinics(id) ON DELETE CASCADE,
  name VARCHAR(180) NOT NULL,
  category VARCHAR(100) NOT NULL DEFAULT 'Consultation',
  price NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (price >= 0),
  duration_mins INTEGER NOT NULL DEFAULT 20,
  description TEXT,
  is_available BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_clinic_services_clinic ON clinic_services(clinic_id);

CREATE TABLE IF NOT EXISTS clinic_staff (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clinic_id UUID NOT NULL REFERENCES clinics(id) ON DELETE CASCADE,
  name VARCHAR(140) NOT NULL,
  role_title VARCHAR(100) NOT NULL DEFAULT 'Staff',
  qualification VARCHAR(120),
  phone VARCHAR(30) NOT NULL,
  monthly_salary NUMERIC(12, 2) NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_clinic_staff_clinic ON clinic_staff(clinic_id);

CREATE TABLE IF NOT EXISTS clinic_timings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clinic_id UUID NOT NULL REFERENCES clinics(id) ON DELETE CASCADE,
  day_of_week SMALLINT NOT NULL CHECK (day_of_week BETWEEN 0 AND 6),
  is_open BOOLEAN NOT NULL DEFAULT TRUE,
  open_time VARCHAR(10) NOT NULL DEFAULT '09:00',
  close_time VARCHAR(10) NOT NULL DEFAULT '20:00',
  break_start VARCHAR(10),
  break_end VARCHAR(10),
  UNIQUE (clinic_id, day_of_week)
);

CREATE TABLE IF NOT EXISTS clinic_bookings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clinic_id UUID NOT NULL REFERENCES clinics(id) ON DELETE CASCADE,
  booking_no VARCHAR(40) NOT NULL,
  service_id UUID REFERENCES clinic_services(id) ON DELETE SET NULL,
  service_name_snapshot VARCHAR(180) NOT NULL,
  service_price_snapshot NUMERIC(12, 2) NOT NULL DEFAULT 0,
  patient_name VARCHAR(140) NOT NULL,
  patient_phone VARCHAR(30) NOT NULL,
  booking_date DATE NOT NULL,
  booking_slot VARCHAR(40),
  notes TEXT,
  status VARCHAR(20) NOT NULL DEFAULT 'PENDING'
    CHECK (status IN ('PENDING', 'CONFIRMED', 'COMPLETED', 'CANCELLED')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_clinic_bookings_clinic ON clinic_bookings(clinic_id, booking_date DESC);

CREATE TABLE IF NOT EXISTS clinic_payments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clinic_id UUID NOT NULL REFERENCES clinics(id) ON DELETE CASCADE,
  booking_id UUID REFERENCES clinic_bookings(id) ON DELETE SET NULL,
  patient_name VARCHAR(140) NOT NULL,
  service_name VARCHAR(180),
  amount NUMERIC(12, 2) NOT NULL DEFAULT 0 CHECK (amount >= 0),
  payment_mode VARCHAR(30) NOT NULL DEFAULT 'CASH'
    CHECK (payment_mode IN ('CASH', 'UPI', 'CARD', 'BANK_TRANSFER', 'OTHER')),
  status VARCHAR(20) NOT NULL DEFAULT 'PAID'
    CHECK (status IN ('PAID', 'PENDING', 'REFUNDED')),
  payment_date DATE NOT NULL DEFAULT CURRENT_DATE,
  reference_no VARCHAR(100),
  notes TEXT,
  recorded_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_clinic_payments_clinic ON clinic_payments(clinic_id, payment_date DESC);

CREATE TABLE IF NOT EXISTS clinic_inquiries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clinic_name VARCHAR(160) NOT NULL,
  entity_type VARCHAR(16) NOT NULL DEFAULT 'CLINIC'
    CHECK (entity_type IN ('CLINIC', 'LAB', 'BOTH')),
  owner_name VARCHAR(120) NOT NULL,
  contact_no VARCHAR(30) NOT NULL,
  email VARCHAR(160),
  city VARCHAR(100) NOT NULL,
  state VARCHAR(100) NOT NULL,
  plan_name VARCHAR(80),
  billing_cycle VARCHAR(40),
  plan_price VARCHAR(40),
  message TEXT,
  status VARCHAR(20) NOT NULL DEFAULT 'NEW'
    CHECK (status IN ('NEW', 'CONTACTED', 'CONVERTED', 'CLOSED')),
  admin_notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS clinic_subscriptions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  clinic_id UUID NOT NULL REFERENCES clinics(id) ON DELETE CASCADE,
  plan_code VARCHAR(40),
  plan_name VARCHAR(80) NOT NULL DEFAULT 'Clinic Basic',
  billing_month VARCHAR(7) NOT NULL,
  amount NUMERIC(12, 2) NOT NULL,
  currency VARCHAR(10) NOT NULL DEFAULT 'INR',
  status VARCHAR(20) NOT NULL DEFAULT 'PAID'
    CHECK (status IN ('PAID', 'PENDING', 'OVERDUE', 'WAIVED')),
  payment_mode VARCHAR(30) NOT NULL DEFAULT 'UPI',
  reference_no VARCHAR(100),
  paid_at TIMESTAMPTZ,
  notes TEXT,
  recorded_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. Medicines Inventory Records
CREATE TABLE IF NOT EXISTS medicines (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  name VARCHAR(180) NOT NULL,
  generic_name VARCHAR(180),
  brand_name VARCHAR(160),
  category VARCHAR(100),
  batch_no VARCHAR(80),
  manufacturer VARCHAR(140),
  quantity INTEGER NOT NULL DEFAULT 0 CHECK (quantity >= 0),
  unit VARCHAR(40) NOT NULL DEFAULT 'Strip',
  low_stock_threshold INTEGER NOT NULL DEFAULT 10,
  purchase_price NUMERIC(12, 2),          -- Optional purchase rate
  mrp NUMERIC(12, 2) NOT NULL DEFAULT 0,
  selling_price NUMERIC(12, 2) NOT NULL DEFAULT 0,
  gst_percent NUMERIC(5, 2) NOT NULL DEFAULT 0,
  expiry_date DATE,
  rack_location VARCHAR(60),
  prescription_required BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  last_updated_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_medicines_pharmacy ON medicines(pharmacy_id);
CREATE INDEX IF NOT EXISTS idx_medicines_expiry ON medicines(expiry_date);

-- 5. Daily Billing Records
CREATE TABLE IF NOT EXISTS bills (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  invoice_no VARCHAR(60) NOT NULL,
  bill_date DATE NOT NULL DEFAULT CURRENT_DATE,
  customer_name VARCHAR(140),
  customer_phone VARCHAR(30),
  doctor_name VARCHAR(140),
  payment_method VARCHAR(20) NOT NULL DEFAULT 'CASH'
    CHECK (payment_method IN ('CASH', 'UPI', 'CARD', 'CREDIT', 'MIXED')),
  subtotal NUMERIC(12, 2) NOT NULL DEFAULT 0,
  discount_amount NUMERIC(12, 2) NOT NULL DEFAULT 0,
  gst_amount NUMERIC(12, 2) NOT NULL DEFAULT 0,
  total_amount NUMERIC(12, 2) NOT NULL DEFAULT 0,
  notes TEXT,
  created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (pharmacy_id, invoice_no)
);
CREATE INDEX IF NOT EXISTS idx_bills_pharmacy_date ON bills(pharmacy_id, bill_date DESC);

CREATE TABLE IF NOT EXISTS bill_items (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  bill_id UUID NOT NULL REFERENCES bills(id) ON DELETE CASCADE,
  medicine_id UUID REFERENCES medicines(id) ON DELETE SET NULL,
  medicine_name VARCHAR(180) NOT NULL,
  batch_no VARCHAR(80),
  quantity INTEGER NOT NULL CHECK (quantity > 0),
  unit_price NUMERIC(12, 2) NOT NULL,
  gst_percent NUMERIC(5, 2) NOT NULL DEFAULT 0,
  line_total NUMERIC(12, 2) NOT NULL
);

-- 6. Weekly Medicine Update History (Monthly Compliance Tracking)
CREATE TABLE IF NOT EXISTS medicine_update_history (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  iso_year INTEGER NOT NULL,
  iso_week INTEGER NOT NULL,
  week_start DATE NOT NULL,
  week_end DATE NOT NULL,
  update_count INTEGER NOT NULL DEFAULT 1,
  medicines_added INTEGER NOT NULL DEFAULT 0,
  medicines_modified INTEGER NOT NULL DEFAULT 0,
  last_summary TEXT,
  last_updated_by UUID REFERENCES users(id) ON DELETE SET NULL,
  last_updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (pharmacy_id, iso_year, iso_week)
);
CREATE INDEX IF NOT EXISTS idx_update_history_year_week ON medicine_update_history(iso_year, iso_week);

-- 7. Audit Logs (Immutable — platform-wide for Super Admin, scoped for Owner)
CREATE TABLE IF NOT EXISTS audit_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID REFERENCES pharmacies(id) ON DELETE SET NULL,
  actor_id UUID REFERENCES users(id) ON DELETE SET NULL,
  actor_role VARCHAR(20) NOT NULL,
  actor_name VARCHAR(120) NOT NULL,
  action VARCHAR(100) NOT NULL,
  entity_type VARCHAR(60) NOT NULL,
  entity_id VARCHAR(120),
  description TEXT NOT NULL,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
  ip_address VARCHAR(64),
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_audit_logs_pharmacy ON audit_logs(pharmacy_id, created_at DESC);
CREATE INDEX IF NOT EXISTS idx_audit_logs_created ON audit_logs(created_at DESC);

-- 8. New Inquiry Records
CREATE TABLE IF NOT EXISTS inquiries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_name VARCHAR(160) NOT NULL,
  owner_name VARCHAR(120) NOT NULL,
  contact_no VARCHAR(30) NOT NULL,
  email VARCHAR(160),
  city VARCHAR(100) NOT NULL,
  state VARCHAR(100) NOT NULL,
  plan_name VARCHAR(80),
  billing_cycle VARCHAR(40),
  plan_price VARCHAR(40),
  message TEXT,
  status VARCHAR(20) NOT NULL DEFAULT 'NEW'
    CHECK (status IN ('NEW', 'CONTACTED', 'CONVERTED', 'CLOSED')),
  admin_notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 9. Manual Monthly Subscription Records (Added by Super Admin)
CREATE TABLE IF NOT EXISTS subscriptions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  plan_name VARCHAR(80) NOT NULL DEFAULT 'Standard Monthly',
  billing_month VARCHAR(7) NOT NULL,      -- YYYY-MM
  amount NUMERIC(12, 2) NOT NULL,
  currency VARCHAR(10) NOT NULL DEFAULT 'INR',
  status VARCHAR(20) NOT NULL DEFAULT 'PAID'
    CHECK (status IN ('PAID', 'PENDING', 'OVERDUE', 'WAIVED')),
  payment_mode VARCHAR(30) NOT NULL DEFAULT 'UPI',
  reference_no VARCHAR(100),
  paid_at TIMESTAMPTZ,
  notes TEXT,
  recorded_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_subscriptions_pharmacy ON subscriptions(pharmacy_id, billing_month DESC);

-- 9b. Configurable Subscription Plans & Feature Access (Admin managed)
CREATE TABLE IF NOT EXISTS plans (
  code VARCHAR(40) PRIMARY KEY,
  name VARCHAR(80) NOT NULL,
  price_monthly NUMERIC(12, 2) NOT NULL DEFAULT 0,
  description TEXT,
  features JSONB NOT NULL DEFAULT '[]'::jsonb,
  sort_order INTEGER NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  updated_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 9c. Admin-Managed Premium Subdomains Pool
CREATE TABLE IF NOT EXISTS premium_subdomains (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  slug VARCHAR(80) UNIQUE NOT NULL,
  price NUMERIC(12, 2) NOT NULL DEFAULT 999,
  billing_cycle VARCHAR(20) NOT NULL DEFAULT 'YEARLY'
    CHECK (billing_cycle IN ('MONTHLY', 'YEARLY', 'ONE_TIME')),
  notes TEXT,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 10. Real-Time Chat Messages (Super Admin <-> Pharmacy Owner)
CREATE TABLE IF NOT EXISTS chat_messages (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  sender_id UUID REFERENCES users(id) ON DELETE SET NULL,
  sender_role VARCHAR(20) NOT NULL CHECK (sender_role IN ('super_admin', 'owner')),
  sender_name VARCHAR(120) NOT NULL,
  message TEXT NOT NULL,
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_chat_pharmacy ON chat_messages(pharmacy_id, created_at ASC);

-- 11. Forgot Password Reset Requests (Owner self-service + Admin assisted)
CREATE TABLE IF NOT EXISTS password_reset_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES users(id) ON DELETE CASCADE,
  token_hash TEXT NOT NULL,
  expires_at TIMESTAMPTZ NOT NULL,
  used_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 12. Super Admin -> Pharmacy Owner Notifications (FCM + In-App Portal Inbox)
CREATE TABLE IF NOT EXISTS notifications (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  recipient_user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  sender_id UUID REFERENCES users(id) ON DELETE SET NULL,
  sender_name VARCHAR(120) NOT NULL DEFAULT 'Platform Owner',
  title VARCHAR(160) NOT NULL DEFAULT 'Update Reminder',
  message TEXT NOT NULL,
  delivery_channel VARCHAR(30) NOT NULL DEFAULT 'fcm_and_inapp',
  fcm_status VARCHAR(40) NOT NULL DEFAULT 'stored_in_app',
  fcm_message_id VARCHAR(160),
  is_read BOOLEAN NOT NULL DEFAULT FALSE,
  read_at TIMESTAMPTZ,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_notifications_pharmacy ON notifications(pharmacy_id, created_at DESC);

-- 13. Doctors Directory (Manually added by Super Admin)
CREATE TABLE IF NOT EXISTS doctors (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  doctor_name VARCHAR(140) NOT NULL,
  city VARCHAR(100) NOT NULL,
  phone VARCHAR(30) NOT NULL,
  specialization VARCHAR(120) NOT NULL,
  created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 14. Pharmacy Suppliers
CREATE TABLE IF NOT EXISTS suppliers (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  supplier_name VARCHAR(140) NOT NULL,
  shop_name VARCHAR(160) NOT NULL,
  phone VARCHAR(30) NOT NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_suppliers_pharmacy ON suppliers(pharmacy_id);

-- 15. Pharmacy Staff Management, Daily Attendance & Salary Records
CREATE TABLE IF NOT EXISTS staff_members (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  name VARCHAR(140) NOT NULL,
  role_title VARCHAR(100) NOT NULL DEFAULT 'Pharmacist Assistant',
  phone VARCHAR(30) NOT NULL,
  monthly_salary NUMERIC(12, 2) NOT NULL DEFAULT 0,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_staff_pharmacy ON staff_members(pharmacy_id);

CREATE TABLE IF NOT EXISTS staff_attendance (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  staff_id UUID NOT NULL REFERENCES staff_members(id) ON DELETE CASCADE,
  attendance_date DATE NOT NULL,
  status VARCHAR(20) NOT NULL CHECK (status IN ('PRESENT', 'ABSENT', 'HALF_DAY')),
  marked_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (staff_id, attendance_date)
);

CREATE TABLE IF NOT EXISTS staff_salaries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  staff_id UUID NOT NULL REFERENCES staff_members(id) ON DELETE CASCADE,
  salary_month VARCHAR(7) NOT NULL,     -- YYYY-MM
  amount NUMERIC(12, 2) NOT NULL,
  status VARCHAR(20) NOT NULL DEFAULT 'PENDING' CHECK (status IN ('PAID', 'PENDING')),
  paid_date DATE,
  payment_mode VARCHAR(30) NOT NULL DEFAULT 'CASH',
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (staff_id, salary_month)
);

-- 16. Account Permanent Deletion Requests (sent to Super Admin)
CREATE TABLE IF NOT EXISTS account_deletion_requests (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID REFERENCES pharmacies(id) ON DELETE SET NULL,
  user_id UUID REFERENCES users(id) ON DELETE SET NULL,
  pharmacy_name VARCHAR(160),
  owner_name VARCHAR(140),
  reason TEXT,
  status VARCHAR(20) NOT NULL DEFAULT 'PENDING',
  requested_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 17. Daily Sales Register (fast sheet-style entry; auto-synced to medicines at 10:00 PM IST)
CREATE TABLE IF NOT EXISTS daily_sales_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  pharmacy_id UUID NOT NULL REFERENCES pharmacies(id) ON DELETE CASCADE,
  bill_group_id UUID,
  bill_no VARCHAR(40),
  customer_name VARCHAR(140),
  medicine_id UUID NOT NULL REFERENCES medicines(id) ON DELETE CASCADE,
  entry_date DATE NOT NULL,
  medicine_name_snapshot VARCHAR(180) NOT NULL,
  medicine_type_snapshot VARCHAR(100),
  unit_snapshot VARCHAR(40) NOT NULL DEFAULT 'Strip',
  stock_before INTEGER NOT NULL DEFAULT 0,
  sold_qty INTEGER NOT NULL CHECK (sold_qty > 0),
  stock_after_preview INTEGER NOT NULL DEFAULT 0,
  unit_price_snapshot NUMERIC(12, 2) NOT NULL DEFAULT 0,
  total_price NUMERIC(12, 2) NOT NULL DEFAULT 0,
  sync_status VARCHAR(20) NOT NULL DEFAULT 'PENDING'
    CHECK (sync_status IN ('PENDING', 'SYNCED')),
  created_by UUID REFERENCES users(id) ON DELETE SET NULL,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  synced_at TIMESTAMPTZ
);
CREATE INDEX IF NOT EXISTS idx_daily_sales_pharmacy_date ON daily_sales_entries(pharmacy_id, entry_date DESC);
CREATE INDEX IF NOT EXISTS idx_daily_sales_pending ON daily_sales_entries(sync_status, entry_date);
CREATE INDEX IF NOT EXISTS idx_daily_sales_bill_group ON daily_sales_entries(bill_group_id);

CREATE TABLE IF NOT EXISTS nightly_stock_sync_runs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  run_date DATE NOT NULL,
  pharmacies_processed INTEGER NOT NULL DEFAULT 0,
  entries_synced INTEGER NOT NULL DEFAULT 0,
  units_deducted INTEGER NOT NULL DEFAULT 0,
  status VARCHAR(20) NOT NULL DEFAULT 'SUCCESS',
  trigger_source VARCHAR(30) NOT NULL DEFAULT 'scheduled_10pm',
  error_log TEXT,
  executed_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
