/**
 * Single Source of Truth for PharmaHub plan-based features & storefront templates.
 *
 * Adding a new object to FEATURE_REGISTRY automatically surfaces it inside the
 * Super Admin "Plans & Features" screen — no frontend code change required.
 * Always-on core routes (Profile & Settings) stay accessible on every plan so
 * owners can always complete onboarding, upload pharmacist photo, and manage
 * account deletion.
 */
const FEATURE_REGISTRY = Object.freeze([
  {
    key: 'dashboard',
    label: 'Dashboard & Analytics',
    description: 'Overview KPI cards, 7-day sales chart, and medicine distribution.',
    category: 'Core',
  },
  {
    key: 'medicines',
    label: 'Medicine Inventory',
    description: 'Manage tablets, capsules, syrups (ml), injections, stock & expiry.',
    category: 'Core',
  },
  {
    key: 'daily_sales',
    label: 'Daily Sales Register',
    description: 'Fast daily sales sheet with automatic 10:00 PM IST stock sync.',
    category: 'Sales',
  },
  {
    key: 'pdf_billing',
    label: 'PDF Receipt Printing',
    description: 'Print single or multi-medicine GST receipts directly from Daily Sales.',
    category: 'Sales',
  },
  {
    key: 'bulk_import',
    label: 'Bulk CSV Import',
    description: 'Import hundreds of medicine records at once using CSV.',
    category: 'Inventory',
  },
  {
    key: 'suppliers',
    label: 'Supplier Directory',
    description: 'Maintain distributor contacts, shops, and phone numbers.',
    category: 'Operations',
  },
  {
    key: 'staff_management',
    label: 'Staff, Attendance & Salary',
    description: 'Staff roster, date-range attendance summary, and monthly salary tracking.',
    category: 'Operations',
  },
  {
    key: 'history',
    label: 'Weekly Update History',
    description: 'Track weekly medicine update compliance records.',
    category: 'Compliance',
  },
  {
    key: 'chat',
    label: 'Real-Time Help Chat',
    description: 'Direct Socket.IO support chat with Super Admin.',
    category: 'Support',
  },
  {
    key: 'notifications',
    label: 'Notifications Inbox & Push',
    description: 'Receive FCM reminders and admin broadcasts inside portal.',
    category: 'Support',
  },
  {
    key: 'whatsapp_button',
    label: 'Public WhatsApp Button',
    description: 'Display store owner custom WhatsApp contact icon on public subdomain.',
    category: 'Public Storefront',
  },
  {
    key: 'premium_templates',
    label: 'Premium Website Templates',
    description: 'Unlock Modern Dark, Compact Catalog & Premium Brand storefront designs.',
    category: 'Public Storefront',
  },
  {
    key: 'premium_subdomain',
    label: 'Custom / Premium Subdomain',
    description: 'Request custom or premium short subdomains from the platform.',
    category: 'Public Storefront',
  },
]);

const VALID_FEATURE_KEYS = new Set(FEATURE_REGISTRY.map((f) => f.key));

const STOREFRONT_TEMPLATES = Object.freeze([
  {
    id: 'basic_compliance',
    name: 'Basic Compliance (5-Section)',
    subtitle: 'Official 5-section green pharmacy layout: Home, License, Pharmacist, Medicines table & Contact',
    isPremium: false,
    accent: '#0B7A4B',
  },
  {
    id: 'classic_blue',
    name: 'Sapphire Corporate',
    subtitle: '5-section Navy & Blue layout: floating nav, 2-col license grid, horizontal pharmacist banner & striped table',
    isPremium: false,
    accent: '#2563EB',
  },
  {
    id: 'emerald_clinic',
    name: 'Emerald Clinic',
    subtitle: 'Fresh green/white clinic look with 5 compliance sections & medicines table',
    isPremium: false,
    accent: '#059669',
  },
  {
    id: 'modern_dark',
    name: 'Obsidian Dark',
    subtitle: '5-section dark bento UI: cyan accents, glowing pharmacist portrait & dark ledger table',
    isPremium: true,
    accent: '#06B6D4',
  },
  {
    id: 'compact_catalog',
    name: 'Compact Catalog',
    subtitle: 'Ultra-fast dense table view for 50+ items with 5 compliance sections',
    isPremium: true,
    accent: '#0F172A',
  },
  {
    id: 'premium_brand',
    name: 'Ivory & Indigo Heritage',
    subtitle: '5-section editorial layout: centered crest nav, framed license certificate & spotlight pharmacist card',
    isPremium: true,
    accent: '#4338CA',
  },
]);

const VALID_TEMPLATE_IDS = new Set(STOREFRONT_TEMPLATES.map((t) => t.id));

const DEFAULT_PLANS = Object.freeze([
  {
    code: 'starter_99',
    name: 'Starter',
    price_monthly: 99,
    description: 'Essential inventory, daily sales & public read-only subdomain.',
    sort_order: 1,
    features: ['dashboard', 'medicines', 'daily_sales', 'history', 'notifications'],
  },
  {
    code: 'growth_149',
    name: 'Growth',
    price_monthly: 149,
    description: 'For busy retail chemists with bulk import, suppliers & WhatsApp.',
    sort_order: 2,
    features: [
      'dashboard',
      'medicines',
      'daily_sales',
      'bulk_import',
      'suppliers',
      'history',
      'chat',
      'notifications',
      'whatsapp_button',
    ],
  },
  {
    code: 'pro_299',
    name: 'Pro',
    price_monthly: 299,
    description: 'Full suite: staff, PDF billing, all 5 templates & premium domains.',
    sort_order: 3,
    features: FEATURE_REGISTRY.map((f) => f.key),
  },
]);

// 4 initial random premium domains (Admin can delete any/all & add new ones anytime)
const INITIAL_PREMIUM_SUBDOMAINS = Object.freeze([
  { slug: 'care', price: 999, billing_cycle: 'YEARLY', notes: 'Short 4-letter premium name' },
  { slug: 'medx', price: 1499, billing_cycle: 'YEARLY', notes: 'Brandable short pharma domain' },
  { slug: 'rxpro', price: 1299, billing_cycle: 'YEARLY', notes: 'Premium Rx store identifier' },
  { slug: 'healthhub', price: 1999, billing_cycle: 'YEARLY', notes: 'High-value wellness keyword' },
]);

const RESERVED_SUBDOMAINS = new Set(['www', 'api', 'admin', 'owner', 'app', 'mail', 'static']);

function sanitizeFeatureList(input) {
  if (!Array.isArray(input)) return [];
  const seen = new Set();
  for (const item of input) {
    const key = String(item || '').trim();
    if (VALID_FEATURE_KEYS.has(key)) seen.add(key);
  }
  return Array.from(seen);
}

module.exports = {
  FEATURE_REGISTRY,
  VALID_FEATURE_KEYS,
  STOREFRONT_TEMPLATES,
  VALID_TEMPLATE_IDS,
  DEFAULT_PLANS,
  INITIAL_PREMIUM_SUBDOMAINS,
  RESERVED_SUBDOMAINS,
  sanitizeFeatureList,
};
