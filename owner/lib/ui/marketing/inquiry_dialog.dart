import 'package:flutter/material.dart';
import '../../core/api_client.dart';
import '../../core/tw_toast.dart';
import 'marketing_theme.dart';

/// Opens a real Inquiry / Demo request dialog backed by POST /api/public/inquiries
/// passing exact selected plan name, billing cycle, and price to Super Admin.
Future<void> showPharmacyInquiryDialog(
  BuildContext context, {
  String? selectedPlan,
  String? billingCycle,
  String? planPrice,
}) async {
  final pharmacyCtrl = TextEditingController();
  final ownerCtrl = TextEditingController();
  final phoneCtrl = TextEditingController();
  final emailCtrl = TextEditingController();
  final cityCtrl = TextEditingController();
  final stateCtrl = TextEditingController();
  final msgCtrl = TextEditingController(
    text: selectedPlan != null
        ? 'Interested in the $selectedPlan plan${planPrice != null ? ' ($planPrice)' : ''}${billingCycle != null ? ' - $billingCycle billing' : ''}.'
        : '',
  );
  final formKey = GlobalKey<FormState>();
  bool submitting = false;
  String? error;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: MarketingColors.greenSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(Icons.rocket_launch_rounded,
                  color: MarketingColors.brandGreen, size: 20),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                selectedPlan != null
                    ? 'Request $selectedPlan'
                    : 'Get Started / Request Demo',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (selectedPlan != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: MarketingColors.greenSoft,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: MarketingColors.greenBorder),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Selected Plan: $selectedPlan',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: MarketingColors.ink,
                                ),
                              ),
                              if (billingCycle != null)
                                Text(
                                  'Billing Cycle: $billingCycle',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: MarketingColors.body,
                                  ),
                                ),
                            ],
                          ),
                          if (planPrice != null)
                            Text(
                              planPrice,
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: MarketingColors.brandGreen,
                              ),
                            ),
                        ],
                      ),
                    ),
                  if (error != null)
                    Container(
                      padding: const EdgeInsets.all(10),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF1F2),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFFECDD3)),
                      ),
                      child: Text(error!,
                          style: const TextStyle(
                              fontSize: 12, color: Color(0xFFBE123C))),
                    ),
                  TextFormField(
                    controller: pharmacyCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Pharmacy Name *'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: ownerCtrl,
                    decoration:
                        const InputDecoration(labelText: 'Owner Full Name *'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: TextFormField(
                        controller: phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'Contact No. *'),
                        validator: (v) => (v == null || v.trim().length < 6)
                            ? 'Required'
                            : null,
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
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextFormField(
                        controller: stateCtrl,
                        decoration: const InputDecoration(labelText: 'State *'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: msgCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: 'Message / Requirements'),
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
          PrimaryGradientButton(
            label: submitting ? 'Submitting...' : 'Submit Inquiry',
            onPressed: submitting
                ? () {}
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    setLocal(() {
                      submitting = true;
                      error = null;
                    });
                    try {
                      final res = await OwnerApiClient.instance
                          .post('/api/public/inquiries', {
                        'pharmacy_name': pharmacyCtrl.text.trim(),
                        'owner_name': ownerCtrl.text.trim(),
                        'contact_no': phoneCtrl.text.trim(),
                        'email': emailCtrl.text.trim(),
                        'city': cityCtrl.text.trim(),
                        'state': stateCtrl.text.trim(),
                        'plan_name': selectedPlan,
                        'billing_cycle': billingCycle,
                        'plan_price': planPrice,
                        'message': msgCtrl.text.trim(),
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        TwToast.success(
                          context,
                          res['message']?.toString() ??
                              'Inquiry submitted! Our team will contact you soon.',
                        );
                      }
                    } catch (e) {
                      setLocal(() {
                        submitting = false;
                        error = e.toString();
                      });
                    }
                  },
          ),
        ],
      ),
    ),
  );
}
