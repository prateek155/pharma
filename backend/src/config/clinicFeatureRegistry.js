/**
 * Single Source of Truth for Clinic & Medical Lab plan-based features.
 * Completely separate from Pharmacy `featureRegistry.js`.
 * Adding a new feature here automatically surfaces it inside the
 * Super Admin "Clinic Plans & Features" screen — zero frontend change needed.
 * Always-on core screens: Profile & Settings.
 */
const CLINIC_FEATURE_REGISTRY = Object.freeze([
  {
    key: 'dashboard',
    label: 'Dashboard & Overview',
    description: 'KPI summary: services, today bookings, staff & collected payments.',
    category: 'Core',
  },
  {
    key: 'services',
    label: 'Services Listing with Price',
    description: 'Manage clinic consultations, lab tests, prices & availability.',
    category: 'Catalog',
  },
  {
    key: 'timings',
    label: 'Weekly Timings (Sun–Sat)',
    description: 'Set opening, closing & break hours for every day Sunday to Saturday.',
    category: 'Schedule',
  },
  {
    key: 'staff_management',
    label: 'Staff & Doctors Roster',
    description: 'Manage doctors, lab technicians, reception staff & salaries.',
    category: 'Operations',
  },
  {
    key: 'whatsapp_button',
    label: 'Public WhatsApp Connect',
    description: 'Show clinic/lab owner custom WhatsApp contact icon on subdomain.',
    category: 'Public Storefront',
  },
  {
    key: 'online_booking',
    label: 'Online Booking from Subdomain',
    description: 'Accept appointment / lab test bookings directly from public link.',
    category: 'Bookings',
  },
  {
    key: 'payments',
    label: 'Manual Payment Records',
    description: 'Manually add, edit & track patient payments (Paid / Pending / Refunded).',
    category: 'Finance',
  },
]);

const VALID_CLINIC_FEATURE_KEYS = new Set(CLINIC_FEATURE_REGISTRY.map((f) => f.key));

const DEFAULT_CLINIC_PLANS = Object.freeze([
  {
    code: 'clinic_basic',
    name: 'Clinic Basic',
    price_monthly: 149,
    description: 'Dashboard, services listing with prices & Sun–Sat timings on public link.',
    sort_order: 1,
    features: ['dashboard', 'services', 'timings'],
  },
  {
    code: 'clinic_growth',
    name: 'Clinic Growth',
    price_monthly: 299,
    description: 'Adds staff roster, WhatsApp connect & online subdomain bookings.',
    sort_order: 2,
    features: [
      'dashboard',
      'services',
      'timings',
      'staff_management',
      'whatsapp_button',
      'online_booking',
    ],
  },
  {
    code: 'clinic_pro',
    name: 'Clinic & Lab Pro',
    price_monthly: 499,
    description: 'Complete Clinic & Lab suite including manual payment records.',
    sort_order: 3,
    features: CLINIC_FEATURE_REGISTRY.map((f) => f.key),
  },
]);

const DAY_NAMES = Object.freeze([
  'Sunday',
  'Monday',
  'Tuesday',
  'Wednesday',
  'Thursday',
  'Friday',
  'Saturday',
]);

function defaultTimingsForClinic() {
  return DAY_NAMES.map((dayName, dayOfWeek) => ({
    day_of_week: dayOfWeek,
    day_name: dayName,
    is_open: dayOfWeek !== 0, // Closed Sunday by default, editable anytime
    open_time: '09:00',
    close_time: '20:00',
    break_start: '13:30',
    break_end: '15:00',
  }));
}

function sanitizeClinicFeatureList(input) {
  if (!Array.isArray(input)) return [];
  const seen = new Set();
  for (const item of input) {
    const key = String(item || '').trim();
    if (VALID_CLINIC_FEATURE_KEYS.has(key)) seen.add(key);
  }
  return Array.from(seen);
}

module.exports = {
  CLINIC_FEATURE_REGISTRY,
  VALID_CLINIC_FEATURE_KEYS,
  DEFAULT_CLINIC_PLANS,
  DAY_NAMES,
  defaultTimingsForClinic,
  sanitizeClinicFeatureList,
};
