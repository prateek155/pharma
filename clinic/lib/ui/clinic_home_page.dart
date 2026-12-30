import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/clinic_api_client.dart';
import '../core/clinic_theme.dart';
import 'clinic_charts.dart';

class ClinicHomePage extends StatefulWidget {
  const ClinicHomePage({super.key, required this.onSignIn});
  final VoidCallback onSignIn;

  @override
  State<ClinicHomePage> createState() => _ClinicHomePageState();
}

class _ClinicHomePageState extends State<ClinicHomePage> {
  final _scroll = ScrollController();
  final _featuresKey = GlobalKey();
  final _howKey = GlobalKey();
  final _pricingKey = GlobalKey();
  final _faqKey = GlobalKey();
  int _billingCycle = 0; // 0=Monthly, 1=3 Months, 2=Yearly
  int? _openFaq = 0;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _scrollTo(GlobalKey key) {
    final ctx = key.currentContext;
    if (ctx != null) {
      Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeInOut,
        alignment: 0.08,
      );
    }
  }

  int _cyclePrice(int m) => _billingCycle == 0
      ? m
      : _billingCycle == 1
          ? (m * 3 * 0.92).round()
          : (m * 10);

  String _cycleLabel() =>
      _billingCycle == 0 ? 'Monthly' : _billingCycle == 1 ? '3 Months' : 'Yearly';

  String _cycleSuffix() =>
      _billingCycle == 0 ? '/mo' : _billingCycle == 1 ? '/3 mo' : '/yr';

  Future<void> _openWhatsApp() async {
    final uri = Uri.parse(
      'https://wa.me/917627073230?text=${Uri.encodeComponent('Hi ClinicHub, I want to start my clinic/lab online.')}',
    );
    try {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) showClinicToast(context, 'WhatsApp: +91 76270 73230');
    }
  }

  Future<void> _openInquiryDialog({
    String? planName,
    String? planPrice,
  }) async {
    final nameCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final stateCtrl = TextEditingController();
    final msgCtrl = TextEditingController(
      text: planName != null
          ? 'Interested in $planName (${planPrice ?? ''}, ${_cycleLabel()}).'
          : '',
    );
    String entityType = 'CLINIC';
    bool submitting = false;
    final formKey = GlobalKey<FormState>();

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            planName != null ? 'Request $planName' : 'Start Your Clinic / Lab',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (planName != null)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        margin: const EdgeInsets.only(bottom: 12),
                        decoration: BoxDecoration(
                          color: ClinicColors.teal50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: ClinicColors.teal100),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('$planName • ${_cycleLabel()}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                            if (planPrice != null)
                              Text(planPrice, style: const TextStyle(fontWeight: FontWeight.w900, color: ClinicColors.teal700)),
                          ],
                        ),
                      ),
                    DropdownButtonFormField<String>(
                      initialValue: entityType,
                      decoration: const InputDecoration(labelText: 'Business Type *'),
                      items: const [
                        DropdownMenuItem(value: 'CLINIC', child: Text('Medical Clinic')),
                        DropdownMenuItem(value: 'LAB', child: Text('Diagnostic / Medical Lab')),
                        DropdownMenuItem(value: 'BOTH', child: Text('Clinic & Lab Both')),
                      ],
                      onChanged: (v) {
                        if (v != null) setLocal(() => entityType = v);
                      },
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(labelText: 'Clinic / Lab Name *'),
                      validator: (v) => (v == null || v.trim().length < 2) ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: ownerCtrl,
                      decoration: const InputDecoration(labelText: 'Owner / Doctor Name *'),
                      validator: (v) => (v == null || v.trim().length < 2) ? 'Required' : null,
                    ),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: TextFormField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(labelText: 'Contact No. *'),
                          validator: (v) => (v == null || v.trim().length < 6) ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: emailCtrl,
                          decoration: const InputDecoration(labelText: 'Email'),
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    Row(children: [
                      Expanded(
                        child: TextFormField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(labelText: 'City *'),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: stateCtrl,
                          decoration: const InputDecoration(labelText: 'State *'),
                          validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                        ),
                      ),
                    ]),
                    const SizedBox(height: 10),
                    TextFormField(
                      controller: msgCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(labelText: 'Requirements / Notes'),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: submitting
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setLocal(() => submitting = true);
                      try {
                        final res = await ClinicApiClient.instance.post(
                          '/api/public/clinic-inquiries',
                          {
                            'clinic_name': nameCtrl.text.trim(),
                            'entity_type': entityType,
                            'owner_name': ownerCtrl.text.trim(),
                            'contact_no': phoneCtrl.text.trim(),
                            'email': emailCtrl.text.trim(),
                            'city': cityCtrl.text.trim(),
                            'state': stateCtrl.text.trim(),
                            'plan_name': planName,
                            'billing_cycle': _cycleLabel(),
                            'plan_price': planPrice,
                            'message': msgCtrl.text.trim(),
                          },
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showClinicToast(
                            context,
                            res['message']?.toString() ?? 'Inquiry sent successfully!',
                          );
                        }
                      } catch (e) {
                        setLocal(() => submitting = false);
                        if (ctx.mounted) showClinicToast(ctx, e.toString(), error: true);
                      }
                    },
              icon: submitting
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.send_rounded, size: 16),
              label: Text(submitting ? 'Submitting...' : 'Submit Inquiry'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          SingleChildScrollView(
            controller: _scroll,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const SizedBox(height: 82),
                _buildHero(),
                _buildWhoStrip(),
                _buildFeatures(),
                _buildComparison(),
                _buildHowItWorks(),
                _buildPricing(),
                _buildFaq(),
                _buildFinalCta(),
                _buildFooter(),
              ],
            ),
          ),
          Positioned(
            top: 12 + MediaQuery.paddingOf(context).top,
            left: 16,
            right: 16,
            child: _buildNavbar(),
          ),
          Positioned(
            right: 18,
            bottom: 18 + MediaQuery.paddingOf(context).bottom,
            child: InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: _openWhatsApp,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF25D366), Color(0xFF128C7E)]),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(color: Color(0x52128C7E), blurRadius: 18, offset: Offset(0, 6)),
                  ],
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.chat_rounded, color: Colors.white, size: 20),
                    SizedBox(width: 8),
                    Text(
                      'Start your clinic/lab',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavbar() {
    return LayoutBuilder(builder: (_, c) {
      final wide = c.maxWidth >= 860;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Container(
            height: 62,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ClinicColors.border),
              boxShadow: const [
                BoxShadow(color: Color(0x140F172A), blurRadius: 18, offset: Offset(0, 6)),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    gradient: ClinicColors.brandGradient,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.biotech_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 10),
                const Text('ClinicHub', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: ClinicColors.navy)),
                const Spacer(),
                if (wide) ...[
                  TextButton(onPressed: () => _scrollTo(_featuresKey), child: const Text('Features')),
                  TextButton(onPressed: () => _scrollTo(_howKey), child: const Text('How it works')),
                  TextButton(onPressed: () => _scrollTo(_pricingKey), child: const Text('Pricing')),
                  TextButton(onPressed: () => _scrollTo(_faqKey), child: const Text('FAQ')),
                  const Spacer(),
                ],
                TextButton(
                  onPressed: widget.onSignIn,
                  child: const Text('Sign In', style: TextStyle(fontWeight: FontWeight.w700, color: ClinicColors.navy)),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: () => _openInquiryDialog(),
                  child: Text(wide ? 'Book Free Demo' : 'Demo'),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildHero() {
    return CustomPaint(
      painter: _HeroGridPainter(),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 34, 24, 56),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1160),
            child: LayoutBuilder(builder: (_, c) {
              final wide = c.maxWidth >= 900;
              final left = Column(
                crossAxisAlignment: wide ? CrossAxisAlignment.start : CrossAxisAlignment.center,
                children: [
                  const ClinicBadge(label: 'For Clinics, Doctors & Diagnostic Medical Labs'),
                  const SizedBox(height: 16),
                  Text(
                    'Run Your Clinic & Lab\nwith Online Booking',
                    textAlign: wide ? TextAlign.left : TextAlign.center,
                    style: const TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      color: ClinicColors.navy,
                      height: 1.12,
                      letterSpacing: -0.9,
                    ),
                  ),
                  ShaderMask(
                    blendMode: BlendMode.srcIn,
                    shaderCallback: (b) => ClinicColors.brandGradient.createShader(Offset.zero & b.size),
                    child: Text(
                      'on Your Own Subdomain.',
                      textAlign: wide ? TextAlign.left : TextAlign.center,
                      style: const TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.w900,
                        height: 1.14,
                        letterSpacing: -0.9,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 560),
                    child: Text(
                      'Bulk import lab tests & services with ₹ pricing, display Sun–Sat timings, accept online patient bookings, connect your own WhatsApp number, manage staff & track manual payments — all in one isolated cloud app.',
                      textAlign: wide ? TextAlign.left : TextAlign.center,
                      style: const TextStyle(fontSize: 15, color: ClinicColors.body, height: 1.55),
                    ),
                  ),
                  const SizedBox(height: 24),
                  Wrap(
                    alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      ElevatedButton.icon(
                        onPressed: widget.onSignIn,
                        icon: const Icon(Icons.login_rounded, size: 18),
                        label: const Text('Sign In to Clinic Portal'),
                      ),
                      OutlinedButton(
                        onPressed: () => _scrollTo(_pricingKey),
                        child: const Text('View Plans & Pricing →'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: wide ? WrapAlignment.start : WrapAlignment.center,
                    spacing: 16,
                    runSpacing: 6,
                    children: const [
                      _TrustTick('100% Isolated Data'),
                      _TrustTick('Bulk CSV Import'),
                      _TrustTick('Plans from ₹149/mo'),
                    ],
                  ),
                ],
              );

              final rightPreview = _buildLiveDashboardPreview();
              if (!wide) {
                return Column(children: [left, const SizedBox(height: 30), rightPreview]);
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 6, child: left),
                  const SizedBox(width: 28),
                  Expanded(flex: 5, child: rightPreview),
                ],
              );
            }),
          ),
        ),
      ),
    );
  }

  Widget _buildLiveDashboardPreview() {
    const sampleDist = <Map<String, dynamic>>[
      {'category': 'Blood Tests', 'count': 18, 'percent': 45},
      {'category': 'Consultation', 'count': 10, 'percent': 25},
      {'category': 'Radiology', 'count': 8, 'percent': 20},
      {'category': 'Cardiology', 'count': 4, 'percent': 10},
    ];
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: ClinicColors.border, width: 1.4),
        boxShadow: const [
          BoxShadow(color: Color(0x180F766E), blurRadius: 28, offset: Offset(0, 12)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(color: ClinicColors.emeraldSoft, borderRadius: BorderRadius.circular(999)),
                child: const Text('● Live Preview', style: TextStyle(color: ClinicColors.emerald, fontSize: 10.5, fontWeight: FontWeight.w800)),
              ),
              const Spacer(),
              const Text('citycare.clinichub', style: TextStyle(fontSize: 11, color: ClinicColors.muted, fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 14),
          const Row(
            children: [
              Expanded(child: _MiniStat('Bookings Today', '14', ClinicColors.cyan600)),
              SizedBox(width: 8),
              Expanded(child: _MiniStat('Collected', '₹8,450', ClinicColors.emerald)),
              SizedBox(width: 8),
              Expanded(child: _MiniStat('Services', '40', ClinicColors.teal700)),
            ],
          ),
          const Divider(height: 22),
          const Text('Service Distribution', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: ClinicColors.navy)),
          const SizedBox(height: 8),
          const ServiceDistributionDonut(
            distribution: sampleDist,
            totalServices: 40,
            compact: true,
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(color: ClinicColors.teal50, borderRadius: BorderRadius.circular(12)),
            child: const Row(
              children: [
                Icon(Icons.event_available_rounded, size: 16, color: ClinicColors.teal700),
                SizedBox(width: 8),
                Expanded(
                  child: Text('New booking: CBC Test • 10:00 AM', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: ClinicColors.teal900)),
                ),
                Text('NOW', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: ClinicColors.emerald)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWhoStrip() {
    const tags = ['General Clinics', 'Pathology & Blood Labs', 'Diagnostic Centers', 'Dental & Eye Clinics', 'Physiotherapy Centers'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      decoration: const BoxDecoration(
        color: ClinicColors.canvas,
        border: Border.symmetric(horizontal: BorderSide(color: ClinicColors.border)),
      ),
      child: Center(
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: tags
              .map((t) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: ClinicColors.border),
                    ),
                    child: Text(t, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: ClinicColors.navy)),
                  ))
              .toList(),
        ),
      ),
    );
  }

  Widget _buildFeatures() {
    const items = [
      [Icons.pie_chart_outline_rounded, 'Service Donut Analytics', 'Visual circle chart breaks down consultations, blood tests & imaging.'],
      [Icons.upload_file_rounded, 'Bulk CSV Import', 'Import dozens or hundreds of lab tests & prices in one click.'],
      [Icons.medical_services_outlined, 'Services & ₹ Price List', 'Category-wise searchable services synced live to your subdomain.'],
      [Icons.schedule_rounded, 'Sun–Sat Timings', 'Clear 7-day opening & closing schedule visible to every patient.'],
      [Icons.event_available_rounded, 'Online Subdomain Booking', 'Direct appointment & lab test requests from your public page.'],
      [Icons.groups_outlined, 'Staff & Doctor Roster', 'Track doctors, technicians, reception staff, qualifications & salary.'],
      [Icons.chat_rounded, 'WhatsApp Connect', 'Your own WhatsApp contact button directly on your public subdomain.'],
      [Icons.payments_outlined, 'Manual Payment Records', 'Add, edit & reconcile Cash, UPI, Card entries (Paid / Pending).'],
    ];
    return Padding(
      key: _featuresKey,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 60),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1140),
          child: Column(
            children: [
              const Text(
                'Everything a Modern Clinic or Lab Needs',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: ClinicColors.navy),
              ),
              const SizedBox(height: 8),
              const Text(
                'Zero data overlap with Pharmacy accounts — dedicated portal, database tables & plan controls.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 14, color: ClinicColors.body),
              ),
              const SizedBox(height: 30),
              LayoutBuilder(builder: (_, c) {
                final cols = c.maxWidth > 940 ? 4 : c.maxWidth > 580 ? 2 : 1;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: 158,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(9),
                            decoration: BoxDecoration(color: ClinicColors.teal50, borderRadius: BorderRadius.circular(11)),
                            child: Icon(items[i][0] as IconData, color: ClinicColors.teal700, size: 20),
                          ),
                          const SizedBox(height: 12),
                          Text(items[i][1] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5)),
                          const SizedBox(height: 4),
                          Expanded(child: Text(items[i][2] as String, style: const TextStyle(fontSize: 12.2, color: ClinicColors.body))),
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

  Widget _buildComparison() {
    const rows = [
      ['Online Patient Bookings', '24×7 Subdomain Form', 'Phone calls / Missed leads'],
      ['Lab Test Price List', 'Bulk CSV + Live Search', 'Printed paper chart'],
      ['Weekly Timings', 'Sun–Sat live on web', 'Calls just to ask timing'],
      ['Payment Tracking', 'Manual Add / Edit Ledger', 'Diary entries'],
      ['WhatsApp Integration', 'Clinic\'s own number button', 'Manual sharing'],
    ];
    return Container(
      color: ClinicColors.canvas,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              const Text('ClinicHub vs. Manual Diaries & Registers', textAlign: TextAlign.center, style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: ClinicColors.navy)),
              const SizedBox(height: 22),
              Card(
                clipBehavior: Clip.antiAlias,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: DataTable(
                    headingRowColor: const WidgetStatePropertyAll(Color(0xFFE6F4F4)),
                    columns: const [
                      DataColumn(label: Text('FEATURE', style: TextStyle(fontWeight: FontWeight.w800))),
                      DataColumn(label: Text('CLINICHUB', style: TextStyle(fontWeight: FontWeight.w800, color: ClinicColors.teal700))),
                      DataColumn(label: Text('PAPER / MANUAL', style: TextStyle(fontWeight: FontWeight.w700, color: ClinicColors.muted))),
                    ],
                    rows: rows
                        .map((r) => DataRow(cells: [
                              DataCell(Text(r[0], style: const TextStyle(fontWeight: FontWeight.w600))),
                              DataCell(Row(mainAxisSize: MainAxisSize.min, children: [
                                const Icon(Icons.check_circle_rounded, size: 16, color: ClinicColors.teal600),
                                const SizedBox(width: 6),
                                Text(r[1], style: const TextStyle(fontWeight: FontWeight.w700)),
                              ])),
                              DataCell(Text(r[2], style: const TextStyle(color: ClinicColors.muted))),
                            ]))
                        .toList(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHowItWorks() {
    const steps = [
      ['01', 'Submit Inquiry', 'Select Clinic, Lab or Both with your preferred plan.'],
      ['02', 'Account Provisioned', 'Super Admin sets your plan, expiry date & login email.'],
      ['03', 'Bulk Import & Setup', 'Import lab tests via CSV, set Sun–Sat timings & WhatsApp number.'],
      ['04', 'Go Live & Accept Bookings', 'Share your public link and manage bookings & payments effortlessly.'],
    ];
    return Padding(
      key: _howKey,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 60),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            children: [
              const Text('Go Live in 4 Simple Steps', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: ClinicColors.navy)),
              const SizedBox(height: 28),
              LayoutBuilder(builder: (_, c) {
                final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 540 ? 2 : 1;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: 156,
                  ),
                  itemCount: steps.length,
                  itemBuilder: (_, i) => Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: ClinicColors.canvas,
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: ClinicColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(steps[i][0], style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: ClinicColors.teal700)),
                        const SizedBox(height: 8),
                        Text(steps[i][1], style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                        const SizedBox(height: 4),
                        Expanded(child: Text(steps[i][2], style: const TextStyle(fontSize: 12, color: ClinicColors.body))),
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

  Widget _buildPricing() {
    final suffix = _cycleSuffix();
    final plans = [
      ['Clinic Basic', _cyclePrice(149), ['Dashboard & Service Donut Chart', 'Services Listing + Bulk CSV Import', 'Sun–Sat Weekly Timings', 'Dedicated Public Page']],
      ['Clinic Growth', _cyclePrice(299), ['Everything in Basic', 'Staff & Doctor Roster', 'Public WhatsApp Button', 'Online Subdomain Bookings']],
      ['Clinic & Lab Pro', _cyclePrice(499), ['Everything in Growth', 'Manual Payment Records', 'Add / Edit / Track Receipts', 'Priority Onboarding']],
    ];
    return Container(
      key: _pricingKey,
      color: ClinicColors.canvas,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 60),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1080),
          child: Column(
            children: [
              const Text('Simple Plan-Based Pricing', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: ClinicColors.navy)),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(label: const Text('Monthly'), selected: _billingCycle == 0, onSelected: (_) => setState(() => _billingCycle = 0)),
                  ChoiceChip(label: const Text('3 Months'), selected: _billingCycle == 1, onSelected: (_) => setState(() => _billingCycle = 1)),
                  ChoiceChip(label: const Text('Yearly (Save 16%)'), selected: _billingCycle == 2, onSelected: (_) => setState(() => _billingCycle = 2)),
                ],
              ),
              const SizedBox(height: 26),
              LayoutBuilder(builder: (_, c) {
                final cols = c.maxWidth > 860 ? 3 : 1;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 16,
                    mainAxisSpacing: 16,
                    mainAxisExtent: 318,
                  ),
                  itemCount: plans.length,
                  itemBuilder: (_, i) {
                    final name = plans[i][0] as String;
                    final price = '₹${plans[i][1]}$suffix';
                    final feats = plans[i][2] as List<String>;
                    final rec = i == 1;
                    return Card(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                        side: BorderSide(color: rec ? ClinicColors.teal600 : ClinicColors.border, width: rec ? 2 : 1),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(22),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                                if (rec) const ClinicBadge(label: 'POPULAR'),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(price, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: ClinicColors.teal700)),
                            const Divider(height: 22),
                            ...feats.map((f) => Padding(
                                  padding: const EdgeInsets.only(bottom: 7),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.check_circle_rounded, size: 15, color: ClinicColors.teal600),
                                      const SizedBox(width: 8),
                                      Expanded(child: Text(f, style: const TextStyle(fontSize: 12.5))),
                                    ],
                                  ),
                                )),
                            const Spacer(),
                            ElevatedButton(
                              onPressed: () => _openInquiryDialog(planName: name, planPrice: price),
                              child: Text('Choose $name'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFaq() {
    const faqs = [
      ['Is Clinic data separate from Pharmacy accounts?', 'Yes. Clinics & Labs use completely separate database tables, login portal checks, and subdomains with zero cross-sharing.'],
      ['Can I bulk import all my lab tests at once?', 'Yes! Paste CSV rows (Name, Category, Price, Duration, Description) or load the built-in sample CSV to import dozens of tests in seconds.'],
      ['How does the WhatsApp button work?', 'Every Clinic/Lab sets its own WhatsApp number inside Profile & WhatsApp. Patients clicking the button on your subdomain open a direct chat with your number.'],
      ['Can patients book tests online?', 'Yes, on Growth & Pro plans patients can submit appointment/test requests right from your public subdomain page.'],
      ['Can I edit manual payment records later?', 'Yes. On the Pro plan you can manually add, edit, and mark Cash/UPI/Card entries as Paid, Pending, or Refunded.'],
      ['Can Admin change plan features later?', 'Yes. Super Admin can add/remove features per plan anytime (verified with Admin password), applying instantly across your portal.'],
    ];
    return Padding(
      key: _faqKey,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 60),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Column(
            children: [
              const Text('Frequently Asked Questions', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: ClinicColors.navy)),
              const SizedBox(height: 24),
              ...List.generate(faqs.length, (i) {
                final open = _openFaq == i;
                return Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: open ? ClinicColors.teal600 : ClinicColors.border),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => setState(() => _openFaq = open ? null : i),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [
                            Expanded(child: Text(faqs[i][0], style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700))),
                            Icon(open ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded, color: ClinicColors.teal700),
                          ]),
                          if (open) ...[
                            const SizedBox(height: 8),
                            Text(faqs[i][1], style: const TextStyle(fontSize: 13, color: ClinicColors.body, height: 1.5)),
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

  Widget _buildFinalCta() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 52),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 42),
            decoration: BoxDecoration(
              gradient: ClinicColors.brandGradient,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Column(
              children: [
                const Text(
                  'Ready to launch your Clinic or Diagnostic Lab online?',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white, fontSize: 27, fontWeight: FontWeight.w900),
                ),
                const SizedBox(height: 10),
                const Text(
                  'Get your isolated portal, bulk CSV test catalog, Sun–Sat timings & online booking link today.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: Colors.white70, fontSize: 14.5),
                ),
                const SizedBox(height: 22),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: ClinicColors.teal900),
                      onPressed: widget.onSignIn,
                      child: const Text('Sign In Now'),
                    ),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: Colors.white, side: const BorderSide(color: Colors.white54)),
                      onPressed: () => _openInquiryDialog(),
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
      color: ClinicColors.navy,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 34),
      child: const Center(
        child: Text(
          '© 2026 ClinicHub by PharmaHub • Isolated Clinic & Medical Lab Platform',
          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
        ),
      ),
    );
  }
}

class _TrustTick extends StatelessWidget {
  const _TrustTick(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.check_circle_rounded, size: 15, color: ClinicColors.teal600),
        const SizedBox(width: 5),
        Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: ClinicColors.body)),
      ],
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: ClinicColors.canvas, borderRadius: BorderRadius.circular(12)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: ClinicColors.muted, fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(value, style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: color)),
        ],
      ),
    );
  }
}

class _HeroGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = const Color(0x0C0F766E)
      ..strokeWidth = 1;
    for (double x = 0; x <= size.width; x += 42) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
    }
    for (double y = 0; y <= size.height; y += 42) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
