import 'package:flutter/material.dart';
import 'inquiry_dialog.dart';
import 'marketing_theme.dart';

class SolutionSpec {
  const SolutionSpec({
    required this.slug,
    required this.badge,
    required this.title,
    required this.highlight,
    required this.overview,
    required this.features,
    required this.audience,
    required this.faqs,
  });

  final String slug;
  final String badge;
  final String title;
  final String highlight;
  final String overview;
  final List<List<String>> features;
  final List<List<String>> audience;
  final List<List<String>> faqs;
}

const kSolutionPages = <SolutionSpec>[
  SolutionSpec(
    slug: 'public-pharmacy-website',
    badge: 'Compliance Website Add-On',
    title: 'Compliant Public Pharmacy Website',
    highlight: 'Read-Only Subdomain Auto-Synced Weekly',
    overview:
        'Launch your verified <your-shop>.pharmahub.in public catalog displaying shop registration number, drug licence number, pharmacist contact, and live medicine availability in strict read-only mode — ready for counter QR code display.',
    features: [
      ['Verified Store Profile', 'Publicly displays registration number, drug licence number, address, and contact details.'],
      ['Auto-Synced Stock Catalog', 'Weekly medicine updates automatically reflect on your public subdomain.'],
      ['Strict Read-Only Protection', 'Public visitors can search and inspect stock only; edits and admin data remain locked.'],
      ['Counter QR Code Ready', 'Share your short subdomain URL or print a QR code directly at your counter.'],
    ],
    audience: [
      ['Retail Medical Stores', 'Meet regulatory website disclosure requirements without hiring a web developer.'],
      ['Hospital Pharmacies', 'Provide transparent medicine availability and MRP lookup to patients.'],
      ['Neighborhood Chemists', 'Build trust with verified license details and fast mobile catalog search.'],
    ],
    faqs: [
      ['Can visitors edit my stock on the public link?', 'No. All write methods are strictly blocked (403) on public subdomains.'],
      ['Are my uploaded licence images publicly exposed?', 'Never. Licence images are encrypted (.webp + AES-256-GCM) inside Firestore and accessible only to authorized admins/owners.'],
    ],
  ),
  SolutionSpec(
    slug: 'pharma-inventory-software',
    badge: 'Inventory & Stock Control',
    title: 'Pharma Inventory Software',
    highlight: 'Built for Strips, Loose Tablets & ml Syrups',
    overview:
        'Manage medicines by category (Tablet, Capsule, Syrup, Injection, Drops, Ointment) with smart strip-to-tablet calculations, batch numbers, expiry dates, bulk CSV imports, and instant low-stock alerts.',
    features: [
      ['Category-Wise Browsing', 'Filter instantly by Tablet, Capsule, Syrup, Injection, or Other dosage types.'],
      ['Smart Unit Auto-Switch', 'Syrups switch automatically to ml; tablets include a quick strip calculator.'],
      ['Bulk CSV Import', 'Import hundreds of medicine records in seconds with built-in sample format.'],
      ['Weekly Compliance Tracking', 'Automatic weekly history logs keep your store audit-ready every month.'],
    ],
    audience: [
      ['Independent Chemists', 'Replace paper registers with real-time digital stock counts.'],
      ['Growing Pharmacies', 'Keep staff aligned with accurate low-stock alerts and expiry tracking.'],
    ],
    faqs: [
      ['Does bulk import support multiple medicine types?', 'Yes. Specify Tablet, Capsule, Syrup, or Injection per row and quantities/units import cleanly.'],
    ],
  ),
  SolutionSpec(
    slug: 'pharmacy-billing-software',
    badge: 'Fast Retail POS',
    title: 'Pharmacy Billing Software',
    highlight: 'Instant Daily Invoices & Auto Stock Deduction',
    overview:
        'Generate clean daily bills in seconds with Cash, UPI, Card, or Credit modes. Every invoice linked to a medicine automatically deducts sold quantity from live stock and logs the sale to your 7-day trend chart.',
    features: [
      ['Auto Stock Deduction', 'Selling a medicine immediately updates remaining inventory and public catalog.'],
      ['Multi-Mode Payments', 'Track Cash, UPI, Card, and Credit bills cleanly per day.'],
      ['GST & Discount Ready', 'Automatic subtotal, GST tax, and final invoice calculation.'],
    ],
    audience: [
      ['Busy Retail Counters', 'Speed up peak-hour checkout from laptop or mobile.'],
      ['Store Owners', 'Monitor today\'s sales and 7-day billing trends right from the dashboard.'],
    ],
    faqs: [
      ['Can I use billing on both mobile and laptop?', 'Yes. The owner portal adapts smoothly between laptop sidebar and mobile bottom navigation.'],
    ],
  ),
  SolutionSpec(
    slug: 'medicine-expiry-tracker',
    badge: 'Loss Prevention',
    title: 'Medicine Expiry Tracker',
    highlight: 'Prevent 3–5% Annual Expiry Losses',
    overview:
        'Track batch expiry dates across every shelf with 30-day alerts highlighted directly on your owner dashboard and monitored platform-wide inside Admin Expiry Management.',
    features: [
      ['30/60/90-Day Alerts', 'Catch near-expiry batches early to return or clear stock before loss.'],
      ['Batch-Level Visibility', 'Every medicine stores batch number and exact expiry date.'],
      ['Live Dashboard KPIs', 'See expiring-soon counts every time you open your store dashboard.'],
    ],
    audience: [
      ['High-SKU Pharmacies', 'Never lose track of slow-moving syrups, drops, or antibiotics.'],
    ],
    faqs: [
      ['Do I get reminders for updates?', 'Yes. Super Admin sends weekly update reminders directly to your portal inbox and FCM push.'],
    ],
  ),
  SolutionSpec(
    slug: 'marg-software-alternative',
    badge: 'Modern Cloud ERP',
    title: 'Modern Alternative to Legacy Desktop Software',
    highlight: 'Zero Heavy PC Setup · Cloud + Mobile Ready',
    overview:
        'Skip expensive Windows servers, AMC fees, and clunky 1990s menus. PharmaHub works instantly on any laptop browser and mobile phone with encrypted cloud document storage and a built-in public catalog subdomain.',
    features: [
      ['Mobile + Web Access', 'Check sales, stock, attendance, and salaries from anywhere.'],
      ['Encrypted Document Vault', 'License documents converted to .webp and AES-256-GCM encrypted at rest.'],
      ['Built-in Staff & Suppliers', 'Manage daily staff attendance, monthly salaries, and supplier contacts in one app.'],
      ['Setup in 2 Minutes', 'Log in, update your 24h password, complete profile, and go live.'],
    ],
    audience: [
      ['Stores Switching from Paper/PC', 'Modernize operations without IT headaches or hardware lock-in.'],
    ],
    faqs: [
      ['Is my data backed up securely?', 'Yes. Structured records run on PostgreSQL (Neon) and documents are encrypted in Firestore.'],
    ],
  ),
  SolutionSpec(
    slug: 'pharmacy-erp',
    badge: 'All-in-One Cloud ERP',
    title: 'Lightweight Pharmacy ERP',
    highlight: 'Inventory, Billing, Staff, Suppliers & Chat',
    overview:
        'Everything an Indian chemist needs in a single responsive platform: inventory, daily billing, supplier directory, staff attendance & salary management, real-time support chat, and public subdomain hosting.',
    features: [
      ['Staff & Salary Tracking', 'Daily Present/Half/Absent attendance and monthly Paid/Pending salary records.'],
      ['Supplier Directory', 'Store distributor contact names, shops, and phone numbers cleanly.'],
      ['Real-Time Admin Chat', 'Built-in Socket.IO help chat connects owners straight to support.'],
    ],
    audience: [
      ['Multi-Role Pharmacies', 'Run daily operations cleanly from a single responsive workspace.'],
    ],
    faqs: [
      ['Can I request account deletion later?', 'Yes. Permanent deletion is available directly under Settings with a confirmation prompt.'],
    ],
  ),
];

class SolutionDetailPage extends StatelessWidget {
  const SolutionDetailPage({
    super.key,
    required this.spec,
    required this.onBack,
    required this.onSignIn,
    required this.onSelectSolution,
  });

  final SolutionSpec spec;
  final VoidCallback onBack;
  final VoidCallback onSignIn;
  final ValueChanged<SolutionSpec> onSelectSolution;

  @override
  Widget build(BuildContext context) {
    final others = kSolutionPages.where((s) => s.slug != spec.slug).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: onBack,
        ),
        title: Text(spec.badge,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: onSignIn,
              child: const Text('Sign In',
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: MarketingColors.brandGreen)),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Home / Solutions / ${spec.badge}',
                      style: const TextStyle(
                          fontSize: 12, color: MarketingColors.muted)),
                  const SizedBox(height: 16),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: MarketingColors.greenSoft,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: MarketingColors.greenBorder),
                    ),
                    child: Text(spec.badge,
                        style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: MarketingColors.brandGreen)),
                  ),
                  const SizedBox(height: 12),
                  Text(spec.title,
                      style: const TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          color: MarketingColors.ink,
                          height: 1.15)),
                  const SizedBox(height: 4),
                  GradientText(
                    spec.highlight,
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  Text(spec.overview,
                      style: const TextStyle(
                          fontSize: 15,
                          height: 1.6,
                          color: MarketingColors.body)),
                  const SizedBox(height: 22),
                  Wrap(
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      PrimaryGradientButton(
                        label: 'Request Demo / Get Started',
                        icon: Icons.rocket_launch_rounded,
                        onPressed: () => showPharmacyInquiryDialog(context,
                            selectedPlan: spec.title),
                      ),
                      OutlinedButton(
                        onPressed: onSignIn,
                        child: const Text('Sign In to Owner Portal'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 36),
                  const Text('Built-in Features',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: MarketingColors.ink)),
                  const SizedBox(height: 14),
                  LayoutBuilder(builder: (_, c) {
                    final cols = c.maxWidth > 680 ? 2 : 1;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        mainAxisExtent: 112,
                      ),
                      itemCount: spec.features.length,
                      itemBuilder: (_, i) => Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: MarketingColors.softBg,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: MarketingColors.border),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(spec.features[i][0],
                                style: const TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: MarketingColors.ink)),
                            const SizedBox(height: 5),
                            Text(spec.features[i][1],
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    color: MarketingColors.body)),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 32),
                  const Text('Who Uses This Solution',
                      style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: MarketingColors.ink)),
                  const SizedBox(height: 12),
                  ...spec.audience.map((a) => Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(Icons.check_circle_rounded,
                                size: 18, color: MarketingColors.brandGreen),
                            const SizedBox(width: 10),
                            Expanded(
                              child: RichText(
                                text: TextSpan(
                                  style: const TextStyle(
                                      fontSize: 13.5,
                                      color: MarketingColors.body),
                                  children: [
                                    TextSpan(
                                        text: '${a[0]}: ',
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: MarketingColors.ink)),
                                    TextSpan(text: a[1]),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      )),
                  const SizedBox(height: 28),
                  const Text('Explore More PharmaHub Solutions',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: MarketingColors.ink)),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: others
                        .map((o) => ActionChip(
                              label: Text(o.title),
                              onPressed: () => onSelectSolution(o),
                            ))
                        .toList(),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
