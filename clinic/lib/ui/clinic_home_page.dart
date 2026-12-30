import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/clinic_api_client.dart';
import '../core/clinic_theme.dart';

class ClinicHomePage extends StatefulWidget {
  const ClinicHomePage({super.key, required this.onSignIn});
  final VoidCallback onSignIn;

  @override
  State<ClinicHomePage> createState() => _ClinicHomePageState();
}

class _ClinicHomePageState extends State<ClinicHomePage> {
  final _scroll = ScrollController();
  final _featuresKey = GlobalKey();
  final _pricingKey = GlobalKey();
  int _billingCycle = 0; // 0=Monthly, 1=3 Months, 2=Yearly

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
            ElevatedButton(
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
                        if (ctx.mounted) {
                          showClinicToast(ctx, e.toString(), error: true);
                        }
                      }
                    },
              child: Text(submitting ? 'Submitting...' : 'Submit Inquiry'),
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
                _buildFeatures(),
                _buildPricing(),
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
                  gradient: const LinearGradient(
                    colors: [Color(0xFF25D366), Color(0xFF128C7E)],
                  ),
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: const [
                    BoxShadow(color: Color(0x4D128C7E), blurRadius: 16, offset: Offset(0, 6)),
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
      final wide = c.maxWidth >= 820;
      return Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1160),
          child: Container(
            height: 60,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.96),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: ClinicColors.border),
              boxShadow: const [
                BoxShadow(color: Color(0x120F172A), blurRadius: 16, offset: Offset(0, 6)),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    gradient: ClinicColors.brandGradient,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(Icons.biotech_rounded, color: Colors.white, size: 20),
                ),
                const SizedBox(width: 10),
                const Text(
                  'ClinicHub',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ClinicColors.navy),
                ),
                const Spacer(),
                if (wide) ...[
                  TextButton(onPressed: () => _scrollTo(_featuresKey), child: const Text('Features')),
                  TextButton(onPressed: () => _scrollTo(_pricingKey), child: const Text('Pricing')),
                  const Spacer(),
                ],
                TextButton(
                  onPressed: widget.onSignIn,
                  child: const Text('Sign In', style: TextStyle(fontWeight: FontWeight.w700, color: ClinicColors.navy)),
                ),
                const SizedBox(width: 6),
                ElevatedButton(
                  onPressed: () => _openInquiryDialog(),
                  child: Text(wide ? 'Book Demo' : 'Enquire'),
                ),
              ],
            ),
          ),
        ),
      );
    });
  }

  Widget _buildHero() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 38, 24, 58),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFF0FDFA), Color(0xFFF0F9FF), Colors.white],
        ),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            children: [
              const ClinicBadge(label: 'For Clinics, Doctors & Diagnostic Medical Labs'),
              const SizedBox(height: 18),
              const Text(
                'Smart Clinic & Lab Management\nwith Online Booking Subdomain',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w900,
                  color: ClinicColors.navy,
                  height: 1.12,
                  letterSpacing: -0.8,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Showcase your services & test prices, Sunday–Saturday timings, WhatsApp contact button, staff roster, manual payment records, and accept online appointments from your dedicated subdomain.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 15.5, color: ClinicColors.body, height: 1.55),
              ),
              const SizedBox(height: 26),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  ElevatedButton.icon(
                    onPressed: widget.onSignIn,
                    icon: const Icon(Icons.login_rounded, size: 18),
                    label: const Text('Sign In to Clinic Portal'),
                  ),
                  OutlinedButton(
                    onPressed: () => _openInquiryDialog(),
                    child: const Text('Send Inquiry →'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFeatures() {
    const items = [
      [Icons.dashboard_outlined, 'Dashboard Overview', 'Track bookings, services, staff & collected revenue at a glance.'],
      [Icons.medical_services_outlined, 'Services & Price List', 'List doctor consultations & lab tests with exact ₹ rates & availability.'],
      [Icons.schedule_rounded, 'Sun–Sat Timings', 'Configure open, close & break hours for all 7 days cleanly.'],
      [Icons.event_available_rounded, 'Online Subdomain Booking', 'Patients book appointments/tests straight from your public link.'],
      [Icons.groups_outlined, 'Staff & Doctor Roster', 'Manage doctors, lab technicians, reception staff & salaries.'],
      [Icons.chat_rounded, 'WhatsApp Connect', 'Your own WhatsApp number button directly on your public subdomain.'],
      [Icons.payments_outlined, 'Manual Payment Records', 'Add, edit & track Cash, UPI, Card payments (Paid / Pending / Refunded).'],
      [Icons.workspace_premium_outlined, 'Plan-Based Access', '3 flexible plans — pay only for the features your clinic/lab needs.'],
    ];
    return Padding(
      key: _featuresKey,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1120),
          child: Column(
            children: [
              const Text(
                'Built Exclusively for Clinics & Diagnostic Labs',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: ClinicColors.navy),
              ),
              const SizedBox(height: 28),
              LayoutBuilder(builder: (_, c) {
                final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 560 ? 2 : 1;
                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: cols,
                    crossAxisSpacing: 14,
                    mainAxisSpacing: 14,
                    mainAxisExtent: 152,
                  ),
                  itemCount: items.length,
                  itemBuilder: (_, i) => Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: ClinicColors.teal50,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(items[i][0] as IconData, color: ClinicColors.teal700, size: 20),
                          ),
                          const SizedBox(height: 10),
                          Text(items[i][1] as String, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                          const SizedBox(height: 4),
                          Expanded(child: Text(items[i][2] as String, style: const TextStyle(fontSize: 12, color: ClinicColors.body))),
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

  Widget _buildPricing() {
    final suffix = _cycleSuffix();
    final plans = [
      ['Clinic Basic', _cyclePrice(149), ['Dashboard Overview', 'Services Listing with Price', 'Sun–Sat Weekly Timings', 'Dedicated Public Page']],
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
              const Text('Simple Plan-Based Pricing', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: ClinicColors.navy)),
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
                    mainAxisExtent: 310,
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

  Widget _buildFooter() {
    return Container(
      color: ClinicColors.navy,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
      child: const Center(
        child: Text(
          '© 2026 ClinicHub by PharmaHub • Isolated Clinic & Medical Lab Platform',
          style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
        ),
      ),
    );
  }
}
