import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/tw_toast.dart';
import 'inquiry_dialog.dart';
import 'marketing_theme.dart';
import 'solution_pages.dart';

class PharmaHomePage extends StatefulWidget {
  const PharmaHomePage({
    super.key,
    required this.onSignIn,
    required this.onOpenLegal,
    required this.onOpenSolution,
  });

  final VoidCallback onSignIn;
  final ValueChanged<String> onOpenLegal;
  final ValueChanged<SolutionSpec> onOpenSolution;

  @override
  State<PharmaHomePage> createState() => _PharmaHomePageState();
}

class _PharmaHomePageState extends State<PharmaHomePage> {
  final _scrollCtrl = ScrollController();
  final _complianceKey = GlobalKey();
  final _featuresKey = GlobalKey();
  final _whyKey = GlobalKey();
  final _howKey = GlobalKey();
  final _pricingKey = GlobalKey();
  final _faqKey = GlobalKey();

  // Interactive pricing toggles
  int _billingCycle = 0; // 0 = Monthly, 1 = 3 Months, 2 = Yearly (Save 16%)
  bool _expandGrowth = false;
  bool _expandPro = false;

  // Single-open FAQ accordion
  int? _openFaqIndex = 0;

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
        alignment: 0.08,
      );
    }
  }

  int _planPrice(int baseMonth, int baseQuarter, int baseYear) =>
      _billingCycle == 0
          ? baseMonth
          : _billingCycle == 1
              ? baseQuarter
              : baseYear;

  String _cycleLabel() =>
      _billingCycle == 0 ? 'Monthly' : _billingCycle == 1 ? '3 Months' : 'Yearly';

  String _cycleSuffix() =>
      _billingCycle == 0 ? '/mo' : _billingCycle == 1 ? '/3 mo' : '/yr';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          SingleChildScrollView(
            controller: _scrollCtrl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 80),
                _buildHero(),
                _buildComplianceSection(),
                _buildFeaturesSection(),
                _buildWhySection(),
                _buildHowItWorksSection(),
                _buildPricingSection(),
                _buildFaqSection(),
                _buildFinalCta(),
                _buildFooter(),
              ],
            ),
          ),
          // Floating sticky pill navbar
          Positioned(
            top: 12,
            left: 16,
            right: 16,
            child: _buildFloatingNavbar(),
          ),
          // Floating WhatsApp CTA button (bottom-right)
          Positioned(
            right: 18,
            bottom: 18 + MediaQuery.paddingOf(context).bottom,
            child: _buildFloatingWhatsApp(),
          ),
        ],
      ),
    );
  }

  Future<void> _openWhatsApp() async {
    final uri = Uri.parse(
      'https://wa.me/917627073230?text=${Uri.encodeComponent('Hi PharmaHub, I want to start my pharmacy.')}',
    );
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched && mounted) {
        TwToast.info(
          context,
          'WhatsApp: +91 76270 73230',
          title: 'Start your pharmacy',
        );
      }
    } catch (_) {
      if (mounted) {
        TwToast.info(
          context,
          'WhatsApp: +91 76270 73230',
          title: 'Start your pharmacy',
        );
      }
    }
  }

  Widget _buildFloatingWhatsApp() {
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: _openWhatsApp,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF25D366), Color(0xFF128C7E)],
            ),
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x55128C7E),
                blurRadius: 18,
                offset: Offset(0, 6),
              ),
            ],
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                width: 22,
                height: 22,
                child: CustomPaint(painter: _WhatsAppGlyphPainter()),
              ),
              SizedBox(width: 9),
              Text(
                'Start your pharmacy',
                style: TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 13.5,
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // FLOATING STICKY PILL NAVBAR
  // ==========================================================================
  Widget _buildFloatingNavbar() {
    return LayoutBuilder(
      builder: (context, c) {
        final wide = c.maxWidth >= 960;
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Container(
              height: 60,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: MarketingColors.border),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x140F172A),
                    blurRadius: 18,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      gradient: MarketingColors.ctaGradient,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.add_rounded,
                        color: Colors.white, size: 22),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'pharmahub',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: MarketingColors.ink,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const Spacer(),
                  if (wide) ...[
                    _navLink('Compliance Rule', () => _scrollTo(_complianceKey)),
                    _navLink('Features', () => _scrollTo(_featuresKey)),
                    _navLink('Why PharmaHub', () => _scrollTo(_whyKey)),
                    _navLink('How it works', () => _scrollTo(_howKey)),
                    _navLink('Pricing', () => _scrollTo(_pricingKey)),
                    _navLink('FAQ', () => _scrollTo(_faqKey)),
                    const Spacer(),
                  ],
                  TextButton(
                    onPressed: widget.onSignIn,
                    child: const Text(
                      'Sign in',
                      style: TextStyle(
                        color: MarketingColors.ink,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  PrimaryGradientButton(
                    label: wide ? 'Start for free' : 'Demo',
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    onPressed: () => showPharmacyInquiryDialog(context),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _navLink(String label, VoidCallback onTap) {
    return TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: MarketingColors.body,
        textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
      ),
      child: Text(label),
    );
  }

  // ==========================================================================
  // 1. HERO & LIVE INVENTORY DASHBOARD PREVIEW
  // ==========================================================================
  Widget _buildHero() {
    return CustomPaint(
      painter: HeroGridPainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 34, 24, 56),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: Column(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(
                    color: MarketingColors.greenSoft,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: MarketingColors.greenBorder),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome_rounded,
                          size: 14, color: MarketingColors.brandGreen),
                      SizedBox(width: 6),
                      Text(
                        '#1 Smart Pharma Inventory & Public Subdomain Platform',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: MarketingColors.brandGreen,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'The Smart',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    color: MarketingColors.ink,
                    height: 1.12,
                    letterSpacing: -0.8,
                  ),
                ),
                const GradientText(
                  'Pharma App & Inventory Software',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                    letterSpacing: -0.8,
                  ),
                ),
                const Text(
                  'for Modern Chemists.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 40,
                    fontWeight: FontWeight.w800,
                    color: MarketingColors.ink,
                    height: 1.15,
                    letterSpacing: -0.8,
                  ),
                ),
                const SizedBox(height: 16),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 680),
                  child: const Text(
                    'Manage tablets, capsules, syrups (ml) & injections, run fast daily billing, protect encrypted license documents, manage staff attendance & salaries, and launch your public read-only subdomain in minutes.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 15.5,
                      color: MarketingColors.body,
                      height: 1.55,
                    ),
                  ),
                ),
                const SizedBox(height: 26),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    PrimaryGradientButton(
                      label: 'Sign In to Owner Portal',
                      icon: Icons.login_rounded,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 14),
                      onPressed: widget.onSignIn,
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 14),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12)),
                        side: const BorderSide(color: MarketingColors.border),
                      ),
                      onPressed: () => _scrollTo(_pricingKey),
                      child: const Text(
                        'View plans & pricing →',
                        style: TextStyle(
                          color: MarketingColors.ink,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 18,
                  runSpacing: 6,
                  children: [
                    _TrustItem('AES-256 Encrypted Vault'),
                    _TrustItem('Setup in 2 minutes'),
                    _TrustItem('Plans from ₹99/month'),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 2. UP FSDA / PUBLIC WEBSITE COMPLIANCE SECTION
  // ==========================================================================
  Widget _buildComplianceSection() {
    return Container(
      key: _complianceKey,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEFF6FF), Color(0xFFF4F6FB)],
        ),
        border: Border.symmetric(
          horizontal: BorderSide(color: MarketingColors.border),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(color: MarketingColors.amberBorder),
                ),
                child: const Text(
                  'UP FSDA Mandate · Circular FSDA/OC/2026-27/3208 (Effective 1 Nov 2026)',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: MarketingColors.amberText,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Every UP Pharmacy Must Run a Public Website —\nOr Risk Drug Licence Cancellation',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: MarketingColors.ink,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 28),
              LayoutBuilder(
                builder: (_, c) {
                  final cols = c.maxWidth > 760 ? 3 : 1;
                  final cards = [
                    [
                      'All Retail Pharmacies',
                      'Mandatory Store & Pharmacist Disclosure',
                      'Display shop registration number, valid drug licence number, owner contact, and address clearly online.',
                      Icons.storefront_rounded,
                    ],
                    [
                      'Hospital Pharmacies',
                      'Medicine & Price Transparency',
                      'Show available stock, manufacturer, brand/generic names, quantities, MRP, and last updated timestamp.',
                      Icons.local_hospital_rounded,
                    ],
                    [
                      'At the Counter',
                      'Prominent URL & QR Code Display',
                      'Print your verified <your-shop>.pharmahub.in URL & QR code at the billing counter for quick inspection.',
                      Icons.qr_code_2_rounded,
                    ],
                  ];
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      mainAxisExtent: 170,
                    ),
                    itemCount: cards.length,
                    itemBuilder: (_, i) => Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: MarketingColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(cards[i][3] as IconData,
                              color: MarketingColors.brandGreen, size: 24),
                          const SizedBox(height: 10),
                          Text(cards[i][0] as String,
                              style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: MarketingColors.brandGreen)),
                          const SizedBox(height: 2),
                          Text(cards[i][1] as String,
                              style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: MarketingColors.ink)),
                          const SizedBox(height: 6),
                          Expanded(
                            child: Text(cards[i][2] as String,
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    color: MarketingColors.body)),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 22),
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: MarketingColors.greenBorder, width: 1.4),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 16,
                  runSpacing: 12,
                  children: [
                    const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Get Your Compliant Public Subdomain for Just ₹100/month',
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: MarketingColors.ink,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Strict read-only access · Auto-synced weekly medicine stock · Zero coding required.',
                          style: TextStyle(
                              fontSize: 13, color: MarketingColors.body),
                        ),
                      ],
                    ),
                    PrimaryGradientButton(
                      label: 'Choose a Pack & Get Compliant',
                      onPressed: () => _scrollTo(_pricingKey),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 3. FEATURES (8 Cards)
  // ==========================================================================
  Widget _buildFeaturesSection() {
    const items = [
      [Icons.layers_outlined, 'Loose Unit & Strip Math', 'Tablets, capsules, syrups (ml) & injections with quick strip calculator.'],
      [Icons.enhanced_encryption_rounded, 'Encrypted .webp Vault', 'Licence & shop docs converted to .webp & AES-256-GCM encrypted in Firestore.'],
      [Icons.event_busy_outlined, 'Expiry & Low-Stock Alerts', 'Prevent dead stock with 90/60/30-day batch expiry tracking & alerts.'],
      [Icons.receipt_long_rounded, 'Chemist POS Billing', 'Fast daily invoicing with Cash/UPI/Card/Credit & automatic stock deduction.'],
      [Icons.upload_file_rounded, 'Bulk CSV Import', 'Upload hundreds of medicines at once with automatic category sorting.'],
      [Icons.groups_outlined, 'Staff & Salary Tracking', 'Daily Present/Half/Absent attendance and monthly Paid/Pending salaries.'],
      [Icons.local_shipping_outlined, 'Supplier Directory', 'Save distributor contact names, shops, and phone numbers in one place.'],
      [Icons.public_rounded, 'Read-Only Subdomain', 'Instant verified public catalog at <your-shop>.pharmahub.in.'],
    ];

    return Padding(
      key: _featuresKey,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            children: [
              const Text(
                'Everything your pharmacy needs,\nin one smart pharma app & ERP.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: MarketingColors.ink,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 32),
              LayoutBuilder(
                builder: (_, c) {
                  final cols = c.maxWidth > 960
                      ? 4
                      : c.maxWidth > 620
                          ? 2
                          : 1;
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: cols,
                      crossAxisSpacing: 16,
                      mainAxisSpacing: 16,
                      mainAxisExtent: 156,
                    ),
                    itemCount: items.length,
                    itemBuilder: (_, i) => Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: MarketingColors.border),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(
                              color: MarketingColors.greenSoft,
                              borderRadius: BorderRadius.circular(11),
                            ),
                            child: Icon(items[i][0] as IconData,
                                color: MarketingColors.brandGreen, size: 20),
                          ),
                          const SizedBox(height: 12),
                          Text(items[i][1] as String,
                              style: const TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: MarketingColors.ink)),
                          const SizedBox(height: 4),
                          Expanded(
                            child: Text(items[i][2] as String,
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    color: MarketingColors.body)),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 4. WHY PHARMAHUB (Comparison Table + Audience Cards)
  // ==========================================================================
  Widget _buildWhySection() {
    const compareRows = [
      ['Mobile + Web Access', 'Yes — Laptop, Android & iOS', 'Windows PC only'],
      ['Encrypted License Vault', 'AES-256-GCM .webp chunks', 'Plain local files'],
      ['Strip / ml Unit Handling', 'Auto-switching + Calculator', 'Manual setup'],
      ['Expiry Tracking', 'Real-time 30/60/90-day alerts', 'Manual report run'],
      ['Public Subdomain', 'Built-in read-only subdomain', 'Not included'],
      ['Staff & Salary Module', 'Attendance + Monthly salary', 'Extra paid add-on'],
      ['Setup Time', '2 minutes', 'Days + technician'],
    ];

    return Container(
      key: _whyKey,
      color: MarketingColors.softBg,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1020),
          child: Column(
            children: [
              const Text(
                'PharmaHub vs. Legacy Desktop Chemist Software',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  color: MarketingColors.ink,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Built specifically for modern Indian pharmacies with zero server headaches.',
                style: TextStyle(fontSize: 14, color: MarketingColors.body),
              ),
              const SizedBox(height: 28),
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: MarketingColors.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: LayoutBuilder(
                  builder: (_, c) => SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minWidth: c.maxWidth),
                      child: DataTable(
                        headingRowColor:
                            const WidgetStatePropertyAll(Color(0xFFF1F5F9)),
                        columns: const [
                          DataColumn(
                              label: Text('FEATURE',
                                  style:
                                      TextStyle(fontWeight: FontWeight.w800))),
                          DataColumn(
                              label: Text('PHARMAHUB',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: MarketingColors.brandGreen))),
                          DataColumn(
                              label: Text('LEGACY DESKTOP (MARG / BUSY)',
                                  style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: MarketingColors.muted))),
                        ],
                        rows: compareRows
                            .map((r) => DataRow(cells: [
                                  DataCell(Text(r[0],
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600))),
                                  DataCell(Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.check_circle_rounded,
                                          size: 16,
                                          color: MarketingColors.brandGreen),
                                      const SizedBox(width: 6),
                                      Text(r[1],
                                          style: const TextStyle(
                                              fontWeight: FontWeight.w600,
                                              color: MarketingColors.ink)),
                                    ],
                                  )),
                                  DataCell(Text(r[2],
                                      style: const TextStyle(
                                          color: MarketingColors.muted))),
                                ]))
                            .toList(),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 5. HOW IT WORKS (4 Steps)
  // ==========================================================================
  Widget _buildHowItWorksSection() {
    const steps = [
      ['01', 'Request Account', 'Submit a quick inquiry; Super Admin provisions your store credentials.'],
      ['02', 'Secure Onboarding', 'Change temporary password within 24h & upload encrypted .webp license doc.'],
      ['03', 'Sync Inventory', 'Add tablets, capsules, syrups (ml), injections or bulk import CSV.'],
      ['04', 'Go Live & Bill', 'Public read-only subdomain goes live while you manage billing, staff & expiry.'],
    ];
    return Padding(
      key: _howKey,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            children: [
              const Text(
                'Streamline your pharmacy in four simple steps.',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: MarketingColors.ink),
              ),
              const SizedBox(height: 32),
              LayoutBuilder(builder: (_, c) {
                final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 540 ? 2 : 1;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    mainAxisExtent: 165,
                  ),
                  itemCount: steps.length,
                  itemBuilder: (_, i) => Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: MarketingColors.softBg,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: MarketingColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(steps[i][0],
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: MarketingColors.brandGreen)),
                        const SizedBox(height: 10),
                        Text(steps[i][1],
                            style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                color: MarketingColors.ink)),
                        const SizedBox(height: 6),
                        Expanded(
                          child: Text(steps[i][2],
                              style: const TextStyle(
                                  fontSize: 12.5,
                                  color: MarketingColors.body)),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 6. INTERACTIVE PRICING SECTION
  // ==========================================================================
  Widget _buildPricingSection() {
    final starterPrice = _planPrice(99, 269, 999);
    final growthPrice = _planPrice(199, 549, 1999);
    final proPrice = _planPrice(349, 949, 3499);
    final suffix = _cycleSuffix();

    return Container(
      key: _pricingKey,
      color: MarketingColors.softBg,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            children: [
              const Text(
                'Simple, transparent',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 30,
                    fontWeight: FontWeight.w800,
                    color: MarketingColors.ink),
              ),
              const GradientText(
                'pricing for every pharmacy & chemist.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 22),

              // Billing Cycle Toggle
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  _togglePill('Monthly', _billingCycle == 0,
                      () => setState(() => _billingCycle = 0)),
                  _togglePill('3 Months', _billingCycle == 1,
                      () => setState(() => _billingCycle = 1)),
                  _togglePill('Yearly (Save 16%)', _billingCycle == 2,
                      () => setState(() => _billingCycle = 2)),
                ],
              ),
              const SizedBox(height: 28),

              LayoutBuilder(builder: (_, c) {
                final wide = c.maxWidth > 900;
                final cards = [
                  _pricingCard(
                    name: 'Starter',
                    price: '₹$starterPrice$suffix',
                    subtitle: 'For small neighborhood medical stores',
                    recommended: false,
                    features: const [
                      'Unlimited medicines & daily invoices',
                      'Tablet, Capsule, Syrup (ml) & Injection types',
                      'Expiry & low-stock alerts',
                      'Encrypted .webp licence vault',
                    ],
                    expanded: true,
                  ),
                  _pricingCard(
                    name: 'Growth',
                    price: '₹$growthPrice$suffix',
                    subtitle: 'Best for busy retail chemists',
                    recommended: true,
                    features: [
                      'Everything in Starter',
                      'Bulk CSV medicine import',
                      'Supplier directory management',
                      '7-day sales & medicine distribution charts',
                      if (_expandGrowth) ...[
                        'Staff daily attendance & monthly salary',
                        'Socket.IO real-time support chat',
                        'FCM weekly reminder notifications',
                      ],
                    ],
                    expanded: _expandGrowth,
                    onToggleExpand: () =>
                        setState(() => _expandGrowth = !_expandGrowth),
                    expandLabel: _expandGrowth
                        ? 'Hide extra features'
                        : 'View all included features',
                  ),
                  _pricingCard(
                    name: 'Pro',
                    price: '₹$proPrice$suffix',
                    subtitle: 'For growing high-volume pharmacies',
                    recommended: false,
                    features: [
                      'Everything in Growth',
                      'Priority support & onboarding',
                      'Complete CSV platform compliance export',
                      'Extended weekly audit history tracking',
                      if (_expandPro) ...[
                        'Custom subdomain priority release',
                        'Dedicated WhatsApp notification alerts',
                        'Multi-device web + mobile access',
                      ],
                    ],
                    expanded: _expandPro,
                    onToggleExpand: () =>
                        setState(() => _expandPro = !_expandPro),
                    expandLabel: _expandPro
                        ? 'Hide extra features'
                        : 'View all included features',
                  ),
                ];

                if (wide) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 16),
                      Expanded(child: cards[1]),
                      const SizedBox(width: 16),
                      Expanded(child: cards[2]),
                    ],
                  );
                }
                return Column(
                  children: [
                    cards[0],
                    const SizedBox(height: 16),
                    cards[1],
                    const SizedBox(height: 16),
                    cards[2],
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _togglePill(String label, bool active, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: active ? MarketingColors.brandGreen : Colors.white,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: active ? MarketingColors.brandGreen : MarketingColors.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : MarketingColors.body,
          ),
        ),
      ),
    );
  }

  Widget _pricingCard({
    required String name,
    required String price,
    required String subtitle,
    required bool recommended,
    required List<String> features,
    required bool expanded,
    VoidCallback? onToggleExpand,
    String? expandLabel,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: recommended
              ? MarketingColors.brandGreen
              : MarketingColors.border,
          width: recommended ? 2 : 1,
        ),
        boxShadow: recommended
            ? const [
                BoxShadow(
                  color: Color(0x1F2563EB),
                  blurRadius: 22,
                  offset: Offset(0, 8),
                ),
              ]
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(name,
                  style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: MarketingColors.ink)),
              if (recommended)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: MarketingColors.greenSoft,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: const Text('RECOMMENDED',
                      style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: MarketingColors.brandGreen)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Text(subtitle,
              style:
                  const TextStyle(fontSize: 12.5, color: MarketingColors.muted)),
          const SizedBox(height: 16),
          Text(price,
              style: const TextStyle(
                  fontSize: 30,
                  fontWeight: FontWeight.w800,
                  color: MarketingColors.ink)),
          const Divider(height: 26),
          ...features.map((f) => Padding(
                padding: const EdgeInsets.only(bottom: 9),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.check_circle_rounded,
                        size: 16, color: MarketingColors.brandGreen),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(f,
                            style: const TextStyle(
                                fontSize: 12.5, color: MarketingColors.body))),
                  ],
                ),
              )),
          if (onToggleExpand != null && expandLabel != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: onToggleExpand,
                child: Text(expandLabel,
                    style: const TextStyle(
                        fontSize: 12, color: MarketingColors.brandGreen)),
              ),
            ),
          const SizedBox(height: 10),
          PrimaryGradientButton(
            label: 'Choose $name',
            onPressed: () => showPharmacyInquiryDialog(
              context,
              selectedPlan: name,
              billingCycle: _cycleLabel(),
              planPrice: price,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================================================
  // 7. FAQ ACCORDION
  // ==========================================================================
  Widget _buildFaqSection() {
    const faqs = [
      ['What is PharmaHub?', 'PharmaHub is a multi-tenant cloud pharmacy management platform combining inventory, daily billing, staff & supplier tracking, encrypted document vault, and read-only public subdomains.'],
      ['How are my drug licence documents protected?', 'Every uploaded image is converted to compressed .webp (EXIF stripped) and encrypted with AES-256-GCM per-pharmacy keys before storing as opaque chunks in Firestore.'],
      ['What is the 24-hour password change policy?', 'New pharmacy accounts created by Super Admin receive a temporary password that must be updated within 24 hours before adding or editing any data.'],
      ['Can customers edit stock on my public subdomain?', 'No. Your public <slug>.pharmahub.in subdomain is strictly read-only — all write methods return 403 Forbidden.'],
      ['How does medicine type handling work?', 'Tablets include a strip-to-tablet calculator, syrups & drops switch automatically to ml, injections use vials, and category cards let you filter instantly.'],
      ['Does it work on both mobile and laptop?', 'Yes. The owner portal adapts seamlessly between a desktop sidebar and mobile bottom navigation.'],
      ['How does staff attendance and salary work?', 'Mark daily Present / Half / Absent attendance and track monthly Paid / Pending salaries with exact payment dates and modes.'],
      ['Can I import existing stock in bulk?', 'Yes. Use the built-in Bulk Import CSV modal on the Medicines screen to add multiple items at once.'],
    ];

    return Padding(
      key: _faqKey,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 64),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              const Text(
                'Everything you need to know about PharmaHub',
                textAlign: TextAlign.center,
                style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: MarketingColors.ink),
              ),
              const SizedBox(height: 28),
              ...List.generate(faqs.length, (i) {
                final open = _openFaqIndex == i;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: open
                          ? MarketingColors.brandGreen
                          : MarketingColors.border,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () =>
                        setState(() => _openFaqIndex = open ? null : i),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(faqs[i][0],
                                    style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: MarketingColors.ink)),
                              ),
                              Icon(
                                open
                                    ? Icons.keyboard_arrow_up_rounded
                                    : Icons.keyboard_arrow_down_rounded,
                                color: MarketingColors.brandGreen,
                              ),
                            ],
                          ),
                          if (open) ...[
                            const SizedBox(height: 8),
                            Text(faqs[i][1],
                                style: const TextStyle(
                                    fontSize: 13.5,
                                    height: 1.5,
                                    color: MarketingColors.body)),
                          ],
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================================================
  // 8. FINAL CTA & FOOTER
  // ==========================================================================
  Widget _buildFinalCta() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 56),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 44),
            decoration: BoxDecoration(
              gradient: MarketingColors.ctaGradient,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                const Text(
                  'Ready to automate your pharmacy with PharmaHub?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Sign in to your owner portal or submit an inquiry to launch your verified read-only subdomain.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      fontSize: 14.5,
                      color: Colors.white.withValues(alpha: 0.9)),
                ),
                const SizedBox(height: 22),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: MarketingColors.brandGreen,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 14),
                      ),
                      onPressed: widget.onSignIn,
                      child: const Text('Sign In Now',
                          style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(
                            color: Colors.white.withValues(alpha: 0.5)),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 22, vertical: 14),
                      ),
                      onPressed: () => showPharmacyInquiryDialog(context),
                      child: const Text('Submit Inquiry'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Container(
      color: const Color(0xFF0F172A),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 44),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 40,
                runSpacing: 28,
                children: [
                  const SizedBox(
                    width: 280,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('pharmahub',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 20,
                                fontWeight: FontWeight.w800)),
                        SizedBox(height: 8),
                        Text(
                          'Smart cloud pharmacy inventory, billing, encrypted document vault & public subdomain platform.',
                          style: TextStyle(
                              color: Color(0xFF94A3B8),
                              fontSize: 12.5,
                              height: 1.5),
                        ),
                      ],
                    ),
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('PRODUCT',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8)),
                      const SizedBox(height: 10),
                      _footerLink('Features', () => _scrollTo(_featuresKey)),
                      _footerLink('Why PharmaHub', () => _scrollTo(_whyKey)),
                      _footerLink('How It Works', () => _scrollTo(_howKey)),
                      _footerLink('Pricing & Plans', () => _scrollTo(_pricingKey)),
                      _footerLink('FAQ', () => _scrollTo(_faqKey)),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('SOLUTIONS',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8)),
                      const SizedBox(height: 10),
                      ...kSolutionPages.map(
                        (s) => _footerLink(
                          s.title,
                          () => widget.onOpenSolution(s),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('LEGAL & TRUST',
                          style: TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.8)),
                      const SizedBox(height: 10),
                      _footerLink('Privacy Policy',
                          () => widget.onOpenLegal('privacy')),
                      _footerLink('Terms & Conditions',
                          () => widget.onOpenLegal('terms')),
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E3A8A),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: const Text(
                          '100% Encrypted Data',
                          style: TextStyle(
                            color: Color(0xFFBFDBFE),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const Divider(color: Color(0xFF1E293B), height: 38),
              const Text(
                '© 2026 PharmaHub Technologies. All rights reserved.',
                style: TextStyle(color: Color(0xFF64748B), fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _footerLink(String label, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: InkWell(
        onTap: onTap,
        child: Text(
          label,
          style: const TextStyle(color: Color(0xFF94A3B8), fontSize: 12.5),
        ),
      ),
    );
  }
}

class _TrustItem extends StatelessWidget {
  const _TrustItem(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle_rounded,
            size: 15, color: MarketingColors.brandGreen),
        const SizedBox(width: 5),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: MarketingColors.body,
          ),
        ),
      ],
    );
  }
}

class _WhatsAppGlyphPainter extends CustomPainter {
  const _WhatsAppGlyphPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final stroke = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Outer speech bubble
    final bubble = Path()
      ..moveTo(12 * s, 2.5 * s)
      ..arcToPoint(
        Offset(3.6 * s, 16.4 * s),
        radius: Radius.circular(9.4 * s),
        largeArc: true,
        clockwise: false,
      )
      ..lineTo(2.5 * s, 21.5 * s)
      ..lineTo(7.7 * s, 20.2 * s)
      ..arcToPoint(
        Offset(12 * s, 2.5 * s),
        radius: Radius.circular(9.4 * s),
        largeArc: true,
        clockwise: false,
      )
      ..close();
    canvas.drawPath(bubble, stroke);

    // Phone handset glyph
    final fill = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;
    final phone = Path()
      ..moveTo(8.8 * s, 7.6 * s)
      ..quadraticBezierTo(9.5 * s, 7.4 * s, 10.1 * s, 8.7 * s)
      ..quadraticBezierTo(10.3 * s, 9.2 * s, 9.9 * s, 9.7 * s)
      ..lineTo(9.4 * s, 10.3 * s)
      ..quadraticBezierTo(10.2 * s, 12.1 * s, 12.3 * s, 13.7 * s)
      ..quadraticBezierTo(13.2 * s, 14.3 * s, 13.9 * s, 13.6 * s)
      ..lineTo(14.4 * s, 13.1 * s)
      ..quadraticBezierTo(14.9 * s, 12.7 * s, 15.5 * s, 13.0 * s)
      ..lineTo(16.9 * s, 13.8 * s)
      ..quadraticBezierTo(17.5 * s, 14.2 * s, 17.2 * s, 15.0 * s)
      ..quadraticBezierTo(16.6 * s, 16.5 * s, 14.8 * s, 16.6 * s)
      ..quadraticBezierTo(12.2 * s, 16.6 * s, 9.5 * s, 13.9 * s)
      ..quadraticBezierTo(6.9 * s, 11.2 * s, 7.2 * s, 8.8 * s)
      ..quadraticBezierTo(7.4 * s, 7.8 * s, 8.8 * s, 7.6 * s)
      ..close();
    canvas.drawPath(phone, fill);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
