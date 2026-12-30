import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/tw_debounce.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

const _medicineTypes = [
  'Tablet',
  'Capsule',
  'Syrup',
  'Injection',
  'Drops',
  'Ointment',
  'Powder / Sachet',
  'Other',
];

String _defaultUnitForType(String type) {
  switch (type) {
    case 'Syrup':
    case 'Drops':
      return 'ml';
    case 'Tablet':
      return 'Tablets';
    case 'Capsule':
      return 'Capsules';
    case 'Injection':
      return 'Vials';
    case 'Ointment':
      return 'gm';
    case 'Powder / Sachet':
      return 'Sachet';
    default:
      return 'Units';
  }
}

String _classifyType(Map<String, dynamic> m) {
  final raw = '${m['category'] ?? ''} ${m['unit'] ?? ''} ${m['name'] ?? ''}'.toLowerCase();
  if (raw.contains('capsule') || raw.contains('softgel') || raw.contains('cap')) return 'Capsule';
  if (raw.contains('syrup') || raw.contains('susp') || raw.contains('liquid') || raw.contains('ml')) return 'Syrup';
  if (raw.contains('inject') || raw.contains('vial') || raw.contains('ampoule') || raw.contains('inj')) return 'Injection';
  if (raw.contains('tablet') || raw.contains('strip') || raw.contains('tab')) return 'Tablet';
  if (raw.contains('drop')) return 'Drops';
  if (raw.contains('oint') || raw.contains('cream') || raw.contains('gel')) return 'Ointment';
  if (raw.contains('sachet') || raw.contains('powder')) return 'Powder / Sachet';
  return 'Other';
}

class MedicinesView extends StatefulWidget {
  const MedicinesView({super.key, this.canBulkImport = true});
  final bool canBulkImport;
  @override
  State<MedicinesView> createState() => _MedicinesViewState();
}

class _MedicinesViewState extends State<MedicinesView> {
  bool _loading = true;
  bool _lowStockOnly = false;
  String _selectedType = 'All';
  final _searchCtrl = TextEditingController();
  final _searchDebouncer = TwDebouncer();
  List<dynamic> _medicines = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final q = _searchCtrl.text.trim();
      final res = await OwnerApiClient.instance.get(
        '/api/owner/medicines?search=${Uri.encodeComponent(q)}&lowStock=$_lowStockOnly',
      );
      if (mounted) {
        setState(() => _medicines = res['medicines'] as List<dynamic>? ?? []);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor([Map<String, dynamic>? existing]) async {
    final initialType = existing != null ? _classifyType(existing) : 'Tablet';
    String selectedType = _medicineTypes.contains(initialType) ? initialType : 'Tablet';

    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final companyCtrl = TextEditingController(text: existing?['manufacturer']?.toString() ?? '');
    final batchCtrl = TextEditingController(text: existing?['batch_no']?.toString() ?? '');
    final qtyCtrl = TextEditingController(text: existing?['quantity']?.toString() ?? '0');
    final unitCtrl = TextEditingController(
      text: existing?['unit']?.toString() ?? _defaultUnitForType(selectedType),
    );
    final mrpCtrl = TextEditingController(text: existing?['mrp']?.toString() ?? '');
    final purchaseCtrl = TextEditingController(
      text: existing?['purchase_price'] != null &&
              ((existing?['purchase_price'] as num?)?.toDouble() ?? 0) > 0
          ? existing!['purchase_price'].toString()
          : '',
    );
    final expCtrl = TextEditingController(
      text: existing?['expiry_date']?.toString().split('T').first ?? '',
    );
    final stripsCtrl = TextEditingController();
    final tabsPerStripCtrl = TextEditingController(text: '10');
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          void recalcTablets() {
            final strips = int.tryParse(stripsCtrl.text.trim()) ?? 0;
            final perStrip = int.tryParse(tabsPerStripCtrl.text.trim()) ?? 0;
            if (strips > 0 && perStrip > 0) {
              qtyCtrl.text = '${strips * perStrip}';
            }
          }

          return AlertDialog(
            title: Text(existing == null ? 'Add Medicine Record' : 'Edit Medicine Record'),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextFormField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(labelText: 'Medicine Name *'),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: companyCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Company / Manufacturer Name *',
                          hintText: 'e.g. Cipla, Sun Pharma, Micro Labs',
                        ),
                        validator: (v) =>
                            (v == null || v.trim().isEmpty) ? 'Required' : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedType,
                        borderRadius: BorderRadius.circular(14),
                        decoration: const InputDecoration(labelText: 'Medicine Type *'),
                        items: _medicineTypes
                            .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                            .toList(),
                        onChanged: (v) {
                          if (v == null) return;
                          setLocal(() {
                            selectedType = v;
                            unitCtrl.text = _defaultUnitForType(v);
                          });
                        },
                      ),
                      const SizedBox(height: 12),
                      if (selectedType == 'Tablet' || selectedType == 'Capsule') ...[
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: TwColors.indigo50,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: TwColors.indigo100),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Quick Strip Calculator (e.g., 1 strip = 20 ${selectedType.toLowerCase()}s)',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: TwColors.indigo800,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: stripsCtrl,
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => recalcTablets(),
                                      decoration: const InputDecoration(
                                        labelText: 'No. of Strips',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: TextField(
                                      controller: tabsPerStripCtrl,
                                      keyboardType: TextInputType.number,
                                      onChanged: (_) => recalcTablets(),
                                      decoration: InputDecoration(
                                        labelText: '$selectedType / Strip',
                                        isDense: true,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: qtyCtrl,
                              keyboardType: TextInputType.number,
                              decoration: InputDecoration(
                                labelText: selectedType == 'Syrup' || selectedType == 'Drops'
                                    ? 'Quantity (in ml) *'
                                    : 'Total Quantity (${unitCtrl.text}) *',
                              ),
                              validator: (v) =>
                                  (int.tryParse(v ?? '') == null) ? 'Enter number' : null,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: unitCtrl,
                              decoration: const InputDecoration(labelText: 'Unit'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          Expanded(
                            child: TextFormField(
                              controller: mrpCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(labelText: 'MRP (₹) *'),
                              validator: (v) {
                                final n = double.tryParse((v ?? '').trim());
                                if (n == null || n < 0) return 'Enter MRP';
                                return null;
                              },
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: TextFormField(
                              controller: purchaseCtrl,
                              keyboardType: const TextInputType.numberWithOptions(decimal: true),
                              decoration: const InputDecoration(
                                labelText: 'Purchase Rate (Optional)',
                                hintText: 'Leave blank if not needed',
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: batchCtrl,
                        decoration: const InputDecoration(labelText: 'Batch No.'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: expCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Expiry Date (YYYY-MM-DD)',
                        ),
                      ),
                    ],
                  ),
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
                        final payload = {
                          'name': nameCtrl.text.trim(),
                          'manufacturer': companyCtrl.text.trim(),
                          'category': selectedType,
                          'batch_no': batchCtrl.text.trim(),
                          'quantity': int.tryParse(qtyCtrl.text.trim()) ?? 0,
                          'unit': unitCtrl.text.trim().isEmpty
                              ? _defaultUnitForType(selectedType)
                              : unitCtrl.text.trim(),
                          'mrp': double.tryParse(mrpCtrl.text.trim()) ?? 0,
                          'purchase_price': purchaseCtrl.text.trim().isEmpty
                              ? null
                              : double.tryParse(purchaseCtrl.text.trim()),
                          'selling_price':
                              double.tryParse(mrpCtrl.text.trim()) ?? 0,
                          'expiry_date': expCtrl.text.trim().isEmpty
                              ? null
                              : expCtrl.text.trim(),
                        };
                        try {
                          if (existing == null) {
                            await OwnerApiClient.instance
                                .post('/api/owner/medicines', payload);
                          } else {
                            await OwnerApiClient.instance.put(
                                '/api/owner/medicines/${existing['id']}',
                                payload);
                          }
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
                    : Icon(
                        existing == null
                            ? Icons.add_rounded
                            : Icons.save_rounded,
                        size: 17,
                      ),
                label: Text(saving
                    ? 'Saving...'
                    : (existing == null ? 'Add Medicine' : 'Save Changes')),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true) _load();
  }

  Future<void> _openBulkImportDialog() async {
    final csvCtrl = TextEditingController(
      text:
          'Paracetamol 500mg,Micro Labs,Tablet,200,Tablets,25,PCT-26,2028-06-30\nCough Relief Syrup,Cipla,Syrup,100,ml,95,CRS-11,2027-12-31\nCeftriaxone 1g,Sun Pharma,Injection,20,Vials,68,CEF-08,2027-08-30',
    );
    bool importing = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.upload_file_rounded, color: TwColors.indigo700),
              SizedBox(width: 8),
              Text('Bulk Import Medicines (CSV)'),
            ],
          ),
          content: SizedBox(
            width: 560,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Paste one medicine per line in format:\nname,company,type,quantity,unit,mrp,batch_no,expiry_date,purchase_rate(optional)',
                  style: TextStyle(fontSize: 12, color: TwColors.slate600),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: csvCtrl,
                  maxLines: 9,
                  style: const TextStyle(fontFamily: 'monospace', fontSize: 12.5),
                  decoration: const InputDecoration(
                    hintText: 'Medicine,Company,Tablet,100,Tablets,30,B1,2028-01-01',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: importing ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: importing
                  ? null
                  : () async {
                      final lines = csvCtrl.text
                          .split('\n')
                          .map((l) => l.trim())
                          .where((l) => l.isNotEmpty)
                          .toList();
                      final payload = lines.map((line) {
                        final cols = line.split(',').map((s) => s.trim()).toList();
                        final type = cols.length > 2 && cols[2].isNotEmpty ? cols[2] : 'Tablet';
                        return {
                          'name': cols.isNotEmpty ? cols[0] : '',
                          'manufacturer': cols.length > 1 ? cols[1] : '',
                          'category': type,
                          'quantity': cols.length > 3 ? (int.tryParse(cols[3]) ?? 0) : 0,
                          'unit': cols.length > 4 && cols[4].isNotEmpty
                              ? cols[4]
                              : _defaultUnitForType(type),
                          'mrp': cols.length > 5 ? (double.tryParse(cols[5]) ?? 0) : 0,
                          'batch_no': cols.length > 6 ? cols[6] : '',
                          'expiry_date': cols.length > 7 && cols[7].isNotEmpty ? cols[7] : null,
                          'purchase_price': cols.length > 8 && cols[8].isNotEmpty
                              ? double.tryParse(cols[8])
                              : null,
                        };
                      }).toList();

                      setLocal(() => importing = true);
                      try {
                        final res = await OwnerApiClient.instance.post(
                          '/api/owner/medicines/bulk-import',
                          {'medicines': payload},
                        );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          TwToast.success(
                            context,
                            'Imported ${res['importedCount']} medicine(s)! (${res['failedCount']} skipped)',
                          );
                        }
                        _load();
                      } catch (e) {
                        setLocal(() => importing = false);
                        if (ctx.mounted) {
                          TwToast.error(ctx, e.toString());
                        }
                      }
                    },
              icon: importing
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.cloud_upload_outlined, size: 17),
              label: Text(importing ? 'Importing...' : 'Import All Rows'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final counts = <String, int>{'All': _medicines.length};
    for (final raw in _medicines) {
      final t = _classifyType(raw as Map<String, dynamic>);
      counts[t] = (counts[t] ?? 0) + 1;
    }

    final visible = _medicines.where((raw) {
      if (_selectedType == 'All') return true;
      return _classifyType(raw as Map<String, dynamic>) == _selectedType;
    }).toList();

    final categoryCards = [
      ['All', Icons.grid_view_rounded, TwColors.indigo700],
      ['Tablet', Icons.medication_rounded, TwColors.indigo600],
      ['Capsule', Icons.vaccines_outlined, TwColors.violet600],
      ['Syrup', Icons.local_drink_outlined, TwColors.cyan500],
      ['Injection', Icons.medical_services_outlined, TwColors.rose600],
      ['Other', Icons.category_outlined, TwColors.emerald600],
    ];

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
                Text('Medicine Inventory',
                    style: TextStyle(fontSize: 23, fontWeight: FontWeight.w800)),
                Text('Browse by category (Tablet, Capsule, Syrup, Injection) or bulk import.',
                    style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            Wrap(
              spacing: 10,
              children: [
                if (widget.canBulkImport)
                  OutlinedButton.icon(
                    onPressed: _openBulkImportDialog,
                    icon: const Icon(Icons.upload_file_rounded, size: 17),
                    label: const Text('Bulk Import'),
                  ),
                ElevatedButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Add Medicine'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Category-wise Filter Cards
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth > 1000
                ? 6
                : c.maxWidth > 620
                    ? 3
                    : 2;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                mainAxisExtent: 86,
              ),
              itemCount: categoryCards.length,
              itemBuilder: (_, i) {
                final label = categoryCards[i][0] as String;
                final icon = categoryCards[i][1] as IconData;
                final color = categoryCards[i][2] as Color;
                final active = _selectedType == label;
                final cnt = counts[label] ?? 0;

                return InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => setState(() => _selectedType = label),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 140),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: active ? TwColors.indigo700 : Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: active ? TwColors.indigo700 : TwColors.slate200,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Icon(icon,
                                size: 18,
                                color: active ? Colors.white : color),
                            Text(
                              '$cnt',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: active ? Colors.white : TwColors.slate900,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          label,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: active ? Colors.white : TwColors.slate700,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
        const SizedBox(height: 16),

        // Unified Card: Search + Full-Width Table
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(14),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      height: 40,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => _searchDebouncer.run(_load),
                        onSubmitted: (_) {
                          _searchDebouncer.cancel();
                          _load();
                        },
                        decoration: InputDecoration(
                          hintText: 'Search medicine or company...',
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.search, size: 18),
                            onPressed: () {
                              _searchDebouncer.cancel();
                              _load();
                            },
                          ),
                        ),
                      ),
                    ),
                    FilterChip(
                      label: const Text('Low Stock Only'),
                      selected: _lowStockOnly,
                      onSelected: (v) {
                        setState(() => _lowStockOnly = v);
                        _load();
                      },
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeletonTable(rows: 5),
                )
              else if (visible.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                        _selectedType == 'All'
                            ? 'No medicines found.'
                            : 'No $_selectedType medicines found.',
                        style: const TextStyle(color: TwColors.slate500)),
                  ),
                )
              else
                TwFullWidthDataTable(
                  columns: const [
                    DataColumn(label: Text('MEDICINE')),
                    DataColumn(label: Text('AVAILABILITY')),
                    DataColumn(label: Text('QUANTITY')),
                    DataColumn(label: Text('MRP')),
                    DataColumn(label: Text('PURCHASE RATE')),
                    DataColumn(label: Text('EXPIRY')),
                    DataColumn(label: Text('EDIT')),
                  ],
                  rows: visible.map((raw) {
                    final m = raw as Map<String, dynamic>;
                    final qty = (m['quantity'] as num?)?.toInt() ?? 0;
                    final thresh = (m['low_stock_threshold'] as num?)?.toInt() ?? 10;
                    final outOfStock = qty <= 0;
                    final low = !outOfStock && qty <= thresh;
                    final pRate = (m['purchase_price'] as num?)?.toDouble();
                    final type = _classifyType(m);
                    return DataRow(cells: [
                      DataCell(Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(m['name']?.toString() ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          Text(
                            '${m['manufacturer'] ?? '—'} • $type',
                            style: const TextStyle(fontSize: 11, color: TwColors.slate500),
                          ),
                        ],
                      )),
                      DataCell(TwBadge(
                        label: outOfStock
                            ? 'Out of stock'
                            : (low ? 'Limited stock' : 'In stock'),
                        color: outOfStock
                            ? TwColors.rose700
                            : (low ? TwColors.amber700 : TwColors.emerald700),
                        bg: outOfStock
                            ? TwColors.rose50
                            : (low ? TwColors.amber50 : TwColors.emerald50),
                        border: outOfStock
                            ? TwColors.rose200
                            : (low ? TwColors.amber200 : TwColors.emerald200),
                      )),
                      DataCell(Text('$qty ${m['unit'] ?? ''}'.trim(),
                          style: const TextStyle(fontWeight: FontWeight.w700))),
                      DataCell(Text('₹${m['mrp']}',
                          style: const TextStyle(fontWeight: FontWeight.w700))),
                      DataCell(Text(
                        (pRate != null && pRate > 0) ? '₹${pRate.toStringAsFixed(2)}' : '—',
                        style: const TextStyle(color: TwColors.slate600),
                      )),
                      DataCell(Text(m['expiry_date']?.toString().split('T').first ?? '—')),
                      DataCell(IconButton(
                        icon: const Icon(Icons.edit_outlined, size: 18),
                        onPressed: () => _openEditor(m),
                      )),
                    ]);
                  }).toList(),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
