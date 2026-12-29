import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class SuppliersView extends StatefulWidget {
  const SuppliersView({super.key});
  @override
  State<SuppliersView> createState() => _SuppliersViewState();
}

class _SuppliersViewState extends State<SuppliersView> {
  bool _loading = true;
  List<dynamic> _suppliers = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await OwnerApiClient.instance.get('/api/owner/suppliers');
      if (mounted) {
        setState(() => _suppliers = res['suppliers'] as List<dynamic>? ?? []);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAddDialog() async {
    final nameCtrl = TextEditingController();
    final shopCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Supplier'),
          content: SizedBox(
            width: 420,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(labelText: 'Supplier Name *'),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: shopCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Shop / Distributor Name *',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: phoneCtrl,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Phone Number *'),
                    validator: (v) =>
                        (v == null || v.trim().length < 6) ? 'Required' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: saving ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setLocal(() => saving = true);
                      try {
                        await OwnerApiClient.instance
                            .post('/api/owner/suppliers', {
                          'supplier_name': nameCtrl.text.trim(),
                          'shop_name': shopCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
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
                  : const Icon(Icons.save_rounded, size: 17),
              label: Text(saving ? 'Saving...' : 'Save Supplier'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _load();
  }

  Future<void> _deleteSupplier(String id) async {
    await OwnerApiClient.instance.delete('/api/owner/suppliers/$id');
    _load();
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
                Text('Suppliers',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
                Text('Keep records of distributors and shops you purchase medicines from.',
                    style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _openAddDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Supplier'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          clipBehavior: Clip.antiAlias,
          child: _loading
              ? const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeletonTable(rows: 5),
                )
              : _suppliers.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(
                        child: Text('No suppliers added yet.',
                            style: TextStyle(color: TwColors.slate500)),
                      ),
                    )
                  : TwFullWidthDataTable(
                      columns: const [
                        DataColumn(label: Text('SUPPLIER NAME')),
                        DataColumn(label: Text('SHOP / DISTRIBUTOR')),
                        DataColumn(label: Text('PHONE NUMBER')),
                        DataColumn(label: Text('ACTION')),
                      ],
                      rows: _suppliers
                          .map((s) => DataRow(cells: [
                                DataCell(Text(s['supplier_name']?.toString() ?? '',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w700))),
                                DataCell(Text(s['shop_name']?.toString() ?? '')),
                                DataCell(Text(s['phone']?.toString() ?? '',
                                    style: const TextStyle(
                                        fontFamily: 'monospace'))),
                                DataCell(IconButton(
                                  icon: const Icon(Icons.delete_outline,
                                      size: 18, color: TwColors.rose600),
                                  onPressed: () =>
                                      _deleteSupplier(s['id'].toString()),
                                )),
                              ]))
                          .toList(),
                    ),
        ),
      ],
    );
  }
}
