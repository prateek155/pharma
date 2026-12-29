import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class BillingView extends StatefulWidget {
  const BillingView({super.key});
  @override
  State<BillingView> createState() => _BillingViewState();
}

class _BillingViewState extends State<BillingView> {
  bool _loading = true;
  List<dynamic> _bills = [];
  List<dynamic> _medicines = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        OwnerApiClient.instance.get('/api/owner/bills'),
        OwnerApiClient.instance.get('/api/owner/medicines'),
      ]);
      if (mounted) {
        setState(() {
          _bills = results[0]['bills'] as List<dynamic>? ?? [];
          _medicines = results[1]['medicines'] as List<dynamic>? ?? [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _createBillDialog() async {
    final custCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final itemNameCtrl = TextEditingController();
    final qtyCtrl = TextEditingController(text: '1');
    final priceCtrl = TextEditingController(text: '0');
    String paymentMethod = 'CASH';
    String? selectedMedId;
    bool saving = false;

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Create Daily Bill'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                      controller: custCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Customer Name', hintText: 'Walk-in Customer')),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                        child: TextField(
                            controller: phoneCtrl,
                            decoration: const InputDecoration(labelText: 'Phone'))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: paymentMethod,
                        decoration: const InputDecoration(labelText: 'Payment'),
                        items: const ['CASH', 'UPI', 'CARD', 'CREDIT']
                            .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setLocal(() => paymentMethod = v!),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 12),
                  if (_medicines.isNotEmpty)
                    DropdownButtonFormField<String>(
                      initialValue: selectedMedId,
                      decoration: const InputDecoration(
                          labelText: 'Select Medicine (auto-deduct stock)'),
                      items: _medicines
                          .map((m) => DropdownMenuItem(
                                value: m['id'].toString(),
                                child: Text('${m['name']} (₹${m['mrp']}, Qty: ${m['quantity']})',
                                    overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (id) {
                        final med = _medicines.firstWhere((m) => m['id'].toString() == id);
                        setLocal(() {
                          selectedMedId = id;
                          itemNameCtrl.text = med['name'].toString();
                          priceCtrl.text = med['mrp'].toString();
                        });
                      },
                    ),
                  const SizedBox(height: 10),
                  TextField(
                      controller: itemNameCtrl,
                      decoration: const InputDecoration(labelText: 'Medicine Item Name *')),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                        child: TextField(
                            controller: qtyCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Qty *'))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: TextField(
                            controller: priceCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(labelText: 'Unit Price (₹) *'))),
                  ]),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      try {
                        await OwnerApiClient.instance.post('/api/owner/bills', {
                          'customer_name': custCtrl.text.trim().isEmpty
                              ? 'Walk-in Customer'
                              : custCtrl.text.trim(),
                          'customer_phone': phoneCtrl.text.trim(),
                          'payment_method': paymentMethod,
                          'items': [
                            {
                              'medicine_id': selectedMedId,
                              'medicine_name': itemNameCtrl.text.trim(),
                              'quantity': int.tryParse(qtyCtrl.text.trim()) ?? 1,
                              'unit_price':
                                  double.tryParse(priceCtrl.text.trim()) ?? 0,
                              'gst_percent': 12,
                            }
                          ],
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setLocal(() => saving = false);
                          TwToast.error(ctx, e.toString());
                        }
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.receipt_long_rounded, size: 17),
              label: Text(saving ? 'Generating...' : 'Generate Bill'),
            ),
          ],
        ),
      ),
    );
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daily Billing Records',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                Text('Generate daily invoices and automatically deduct medicine stock.',
                    style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _createBillDialog,
              icon: const Icon(Icons.receipt_long_rounded, size: 18),
              label: const Text('New Bill'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading)
          const TwSkeletonList(rows: 5)
        else if (_bills.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: Text('No daily bills created yet.')),
            ),
          )
        else
          ..._bills.map((b) => Card(
                margin: const EdgeInsets.only(bottom: 10),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: TwColors.emerald50,
                    child: const Icon(Icons.receipt_rounded,
                        color: TwColors.emerald600, size: 18),
                  ),
                  title: Text('${b['invoice_no']} — ${b['customer_name']}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                  subtitle: Text('${b['bill_date']} • ${b['payment_method']}',
                      style: const TextStyle(fontSize: 12, color: TwColors.slate500)),
                  trailing: Text('₹${b['total_amount']}',
                      style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: TwColors.emerald700)),
                ),
              )),
      ],
    );
  }
}
