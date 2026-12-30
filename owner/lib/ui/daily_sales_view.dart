import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import '../core/api_client.dart';
import '../core/tw_debounce.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';
import 'billing_view.dart';
import 'sales_receipt_dialog.dart';

class DailySalesView extends StatefulWidget {
  const DailySalesView({
    super.key,
    this.pharmacy = const {},
    this.canPrintPdf = true,
  });
  final Map<String, dynamic> pharmacy;
  final bool canPrintPdf;

  @override
  State<DailySalesView> createState() => _DailySalesViewState();
}

class _DraftItem {
  _DraftItem({
    required this.medicine,
    required this.soldQty,
  });

  final Map<String, dynamic> medicine;
  int soldQty;

  double get unitPrice =>
      (medicine['unit_price'] as num?)?.toDouble() ??
      (medicine['mrp'] as num?)?.toDouble() ??
      0;
  double get lineTotal => soldQty * unitPrice;
}

class _DailySalesViewState extends State<DailySalesView> {
  int _mode = 0; // 0 = Daily Register (multi-item bill), 1 = Legacy Bills
  bool _loading = true;
  bool _saving = false;
  bool _syncing = false;

  String _selectedDate = DateFormat('yyyy-MM-dd').format(DateTime.now());
  String _todayIst = DateFormat('yyyy-MM-dd').format(DateTime.now());
  String _searchQuery = '';
  int _autoKey = 0;

  List<dynamic> _bills = [];
  List<dynamic> _medicines = [];
  List<dynamic> _recentDates = [];
  Map<String, dynamic> _summary = {};
  Map<String, dynamic> _pharmacy = {};
  Map<String, dynamic>? _lastSyncRun;

  // Quick Multi-Medicine Draft Bill Builder state
  final List<_DraftItem> _draft = [];
  Map<String, dynamic>? _selectedMed;
  final TextEditingController _customerCtrl = TextEditingController();
  final TextEditingController _sellCtrl = TextEditingController();
  final TextEditingController _searchFilterCtrl = TextEditingController();
  final TwDebouncer _searchDebouncer = TwDebouncer();
  final FocusNode _sellFocus = FocusNode();
  FocusNode? _medFocusRef;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _searchDebouncer.dispose();
    _customerCtrl.dispose();
    _sellCtrl.dispose();
    _searchFilterCtrl.dispose();
    _sellFocus.dispose();
    super.dispose();
  }

  bool get _isToday => _selectedDate == _todayIst;

  int _draftUsedFor(String medId) {
    return _draft
        .where((d) => d.medicine['id'].toString() == medId)
        .fold<int>(0, (sum, d) => sum + d.soldQty);
  }

  int _liveAvailFor(Map<String, dynamic> med) {
    final base = (med['available_qty'] as num?)?.toInt() ?? 0;
    final remaining = base - _draftUsedFor(med['id'].toString());
    return remaining < 0 ? 0 : remaining;
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    try {
      final q = Uri.encodeQueryComponent(_searchQuery.trim());
      final results = await Future.wait([
        OwnerApiClient.instance
            .get('/api/owner/daily-sales?date=$_selectedDate&search=$q'),
        OwnerApiClient.instance.get('/api/owner/daily-sales/medicines'),
      ]);
      if (!mounted) return;
      final salesRes = results[0];
      setState(() {
        _todayIst = salesRes['todayIst']?.toString() ?? _todayIst;
        _bills = salesRes['bills'] as List<dynamic>? ?? [];
        _summary = salesRes['summary'] as Map<String, dynamic>? ?? {};
        _pharmacy = (salesRes['pharmacy'] as Map<String, dynamic>?) ??
            widget.pharmacy;
        _recentDates = salesRes['recentDates'] as List<dynamic>? ?? [];
        _lastSyncRun = salesRes['lastSyncRun'] as Map<String, dynamic>?;
        _medicines = results[1]['medicines'] as List<dynamic>? ?? [];
      });
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    } finally {
      if (mounted && !silent) setState(() => _loading = false);
    }
  }

  void _shiftDate(int deltaDays) {
    final dt = DateTime.tryParse(_selectedDate) ?? DateTime.now();
    final next = dt.add(Duration(days: deltaDays));
    setState(() => _selectedDate = DateFormat('yyyy-MM-dd').format(next));
    _load();
  }

  Future<void> _pickDate() async {
    final dt = DateTime.tryParse(_selectedDate) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: dt,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() => _selectedDate = DateFormat('yyyy-MM-dd').format(picked));
      _load();
    }
  }

  String _formatDateLabel(String ymd) {
    final dt = DateTime.tryParse(ymd);
    if (dt == null) return ymd;
    return DateFormat('dd MMM yyyy').format(dt);
  }

  String _formatShortDate(String ymd) {
    final dt = DateTime.tryParse(ymd);
    if (dt == null) return ymd;
    return DateFormat('dd MMM').format(dt);
  }

  String _formatTime(String? iso) {
    if (iso == null || iso.isEmpty) return '—';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '—';
    return DateFormat('hh:mm a').format(dt);
  }

  /// Adds the currently selected medicine + qty into the multi-item draft bill.
  /// Returns true if added successfully.
  bool _addCurrentToDraft({bool silent = false}) {
    final med = _selectedMed;
    if (med == null) {
      if (!silent) TwToast.warning(context, 'Please select a medicine first.');
      _medFocusRef?.requestFocus();
      return false;
    }
    final soldQty = int.tryParse(_sellCtrl.text.trim()) ?? 0;
    if (soldQty <= 0) {
      if (!silent) TwToast.warning(context, 'Enter a valid quantity (1 or more).');
      _sellFocus.requestFocus();
      return false;
    }
    final liveAvail = _liveAvailFor(med);
    if (soldQty > liveAvail) {
      TwToast.error(
        context,
        'Only $liveAvail ${med['unit'] ?? 'unit'} of "${med['name']}" left to add.',
      );
      return false;
    }

    setState(() {
      final idx = _draft.indexWhere(
        (d) => d.medicine['id'].toString() == med['id'].toString(),
      );
      if (idx != -1) {
        _draft[idx].soldQty += soldQty;
      } else {
        _draft.add(_DraftItem(medicine: med, soldQty: soldQty));
      }
      _selectedMed = null;
      _sellCtrl.clear();
      _autoKey += 1;
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _medFocusRef?.requestFocus();
    });
    return true;
  }

  Future<void> _saveDraftBill({bool autoPrint = false}) async {
    // If owner typed 1 medicine & clicked Save directly without pressing +Add, include it!
    if (_selectedMed != null && _sellCtrl.text.trim().isNotEmpty) {
      final ok = _addCurrentToDraft(silent: true);
      if (!ok) return;
    }
    if (_draft.isEmpty) {
      TwToast.warning(context, 'Select a medicine and enter quantity first.');
      _medFocusRef?.requestFocus();
      return;
    }

    setState(() => _saving = true);
    try {
      final res = await OwnerApiClient.instance.post('/api/owner/daily-sales/bill', {
        'entry_date': _selectedDate,
        'customer_name': _customerCtrl.text.trim().isEmpty
            ? 'Walk-in Customer'
            : _customerCtrl.text.trim(),
        'items': _draft
            .map((d) => {
                  'medicine_id': d.medicine['id'].toString(),
                  'sold_qty': d.soldQty,
                })
            .toList(),
      });

      final savedBill = res['bill'] as Map<String, dynamic>?;
      final count = _draft.length;
      final totalUnits = _draft.fold<int>(0, (s, d) => s + d.soldQty);

      if (!mounted) return;
      setState(() {
        _draft.clear();
        _customerCtrl.clear();
        _selectedMed = null;
        _sellCtrl.clear();
        _autoKey += 1;
      });
      await _load(silent: true);
      if (!mounted) return;

      TwToast.success(
        context,
        'Saved bill with $count ${count == 1 ? 'medicine' : 'medicines'} ($totalUnits units) • Auto-sync 10:00 PM IST',
      );

      if (autoPrint && savedBill != null) {
        final phData = _pharmacy.isNotEmpty ? _pharmacy : widget.pharmacy;
        await showSalesReceiptDialog(
          context,
          pharmacy: phData,
          bill: savedBill,
        );
      } else {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _medFocusRef?.requestFocus();
        });
      }
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openBillItemsDialog(Map<String, dynamic> bill) async {
    final items = (bill['items'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final fmt = NumberFormat.currency(symbol: '₹', decimalDigits: 2);
    final phData = _pharmacy.isNotEmpty ? _pharmacy : widget.pharmacy;

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.inventory_2_outlined,
                color: TwColors.indigo700, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${bill['bill_no']} — ${bill['customer_name'] ?? 'Walk-in Customer'}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 600,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: items.map((e) {
                final isPending = e['sync_status'] == 'PENDING';
                final unit = e['unit_snapshot']?.toString() ?? '';
                final qty = (e['sold_qty'] as num?)?.toInt() ?? 0;
                final rate = (e['unit_price_snapshot'] as num?)?.toDouble() ?? 0;
                final total =
                    (e['total_price'] as num?)?.toDouble() ?? (qty * rate);
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: TwColors.slate50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: TwColors.slate200),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e['medicine_name_snapshot']?.toString() ?? '',
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 13.5),
                            ),
                            Text(
                              '${e['medicine_type_snapshot'] ?? ''} • $qty $unit × ${fmt.format(rate)} = ${fmt.format(total)}',
                              style: const TextStyle(
                                  fontSize: 12, color: TwColors.slate600),
                            ),
                          ],
                        ),
                      ),
                      if (isPending) ...[
                        IconButton(
                          tooltip: 'Edit Qty',
                          icon: const Icon(Icons.edit_outlined,
                              size: 18, color: TwColors.indigo700),
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _editPendingEntry(e);
                          },
                        ),
                        IconButton(
                          tooltip: 'Undo Line',
                          icon: const Icon(Icons.undo_rounded,
                              size: 18, color: TwColors.rose600),
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _deletePendingEntry(e);
                          },
                        ),
                      ] else
                        const TwBadge(
                          label: 'SYNCED',
                          color: TwColors.emerald700,
                          bg: TwColors.emerald50,
                          border: TwColors.emerald200,
                        ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.pop(ctx);
              showSalesReceiptDialog(
                context,
                pharmacy: phData,
                bill: bill,
              );
            },
            icon: const Icon(Icons.print_rounded, size: 17),
            label: const Text('Print Full Bill'),
          ),
        ],
      ),
    );
  }

  Future<void> _editPendingEntry(Map<String, dynamic> entry) async {
    final qtyCtrl =
        TextEditingController(text: entry['sold_qty']?.toString() ?? '1');
    bool updating = false;
    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Edit Sold Qty — ${entry['medicine_name_snapshot']}'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Stock before entry: ${entry['stock_before']} ${entry['unit_snapshot'] ?? ''}',
                  style: const TextStyle(fontSize: 12.5, color: TwColors.slate500),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: qtyCtrl,
                  autofocus: true,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: InputDecoration(
                    labelText: 'Sold Quantity (${entry['unit_snapshot'] ?? ''})',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: updating ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: updating
                  ? null
                  : () async {
                      final q = int.tryParse(qtyCtrl.text.trim()) ?? 0;
                      if (q <= 0) return;
                      setLocal(() => updating = true);
                      try {
                        await OwnerApiClient.instance.put(
                          '/api/owner/daily-sales/${entry['id']}',
                          {'sold_qty': q},
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setLocal(() => updating = false);
                          TwToast.error(ctx, e.toString());
                        }
                      }
                    },
              icon: updating
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.save_rounded, size: 17),
              label: Text(updating ? 'Updating...' : 'Update'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) _load(silent: true);
  }

  Future<void> _deletePendingEntry(Map<String, dynamic> entry) async {
    try {
      await OwnerApiClient.instance
          .delete('/api/owner/daily-sales/${entry['id']}');
      await _load(silent: true);
      if (mounted) TwToast.success(context, 'Medicine line undone & stock restored.');
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    }
  }

  Future<void> _deletePendingBill(Map<String, dynamic> bill) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo Entire Bill?'),
        content: Text(
          'Remove ${bill['bill_no']} (${bill['item_count']} medicine(s)) and restore all pending stock?',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: TwColors.rose600),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Undo Bill'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      await OwnerApiClient.instance.delete(
        '/api/owner/daily-sales/bill/${bill['bill_group_id']}',
      );
      await _load(silent: true);
      if (mounted) TwToast.success(context, 'Bill undone and live stock restored.');
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    }
  }

  Future<void> _triggerSyncNow() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sync Stock Now?'),
        content: const Text(
          'Pending entries are automatically deducted every night at 10:00 PM IST.\n\nSyncing now will immediately deduct pending sold quantities from your medicine inventory and lock those bills.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Wait for 10 PM')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Sync Now')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _syncing = true);
    try {
      final res =
          await OwnerApiClient.instance.post('/api/owner/daily-sales/sync-now', {});
      await _load(silent: true);
      if (mounted) {
        TwToast.success(context, res['message']?.toString() ?? 'Stock synced!');
      }
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _exportCsv() async {
    try {
      final uri = Uri.parse(
          '${ApiConfig.baseUrl}/api/owner/daily-sales/export?date=$_selectedDate');
      final res = await http.get(
        uri,
        headers: {
          if (OwnerApiClient.instance.token != null)
            'Authorization': 'Bearer ${OwnerApiClient.instance.token}',
        },
      );
      if (res.statusCode >= 400) {
        throw Exception('Export failed (${res.statusCode})');
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('CSV Export — $_selectedDate'),
          content: SizedBox(
            width: 580,
            height: 300,
            child: SingleChildScrollView(
              child: SelectableText(
                res.body,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: res.body));
                Navigator.pop(ctx);
                TwToast.success(
                  context,
                  'CSV copied! Paste into Excel / Sheets.',
                );
              },
              child: const Text('Copy CSV'),
            ),
            ElevatedButton(
                onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          ],
        ),
      );
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    }
  }

  Widget _topStripKpi(String title, String value, String sub, Color accent) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: TwColors.slate200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 3.5, color: accent),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11.5,
                          color: TwColors.slate500,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 2),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(value,
                        style: const TextStyle(
                            fontSize: 21,
                            fontWeight: FontWeight.w800,
                            color: TwColors.slate900)),
                  ),
                  Text(sub,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 10.5, color: TwColors.slate400)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _modePill(String label, int index) {
    final active = _mode == index;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => setState(() => _mode = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? TwColors.indigo700 : TwColors.slate100,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: active ? Colors.white : TwColors.slate700,
          ),
        ),
      ),
    );
  }

  Widget _buildQuickBillBuilder() {
    final med = _selectedMed;
    final avail = med == null ? 0 : _liveAvailFor(med);
    final unit = med?['unit']?.toString() ?? 'Units';
    final typeLabel = med?['category']?.toString() ?? '—';
    final unitPrice = (med?['unit_price'] as num?)?.toDouble() ??
        (med?['mrp'] as num?)?.toDouble() ??
        0;
    final typedSell = int.tryParse(_sellCtrl.text.trim()) ?? 0;
    final linePreview = med == null ? null : typedSell * unitPrice;
    final draftTotal = _draft.fold<double>(0, (s, d) => s + d.lineTotal);
    final draftUnits = _draft.fold<int>(0, (s, d) => s + d.soldQty);
    final amtFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 2);

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: TwColors.indigo50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TwColors.indigo100, width: 1.2),
      ),
      child: LayoutBuilder(
        builder: (context, c) {
          final wide = c.maxWidth >= 860;

          final autoField = Autocomplete<Map<String, dynamic>>(
            key: ValueKey('med-auto-$_autoKey'),
            displayStringForOption: (o) => o['name']?.toString() ?? '',
            optionsBuilder: (val) {
              final q = val.text.trim().toLowerCase();
              final list = _medicines.cast<Map<String, dynamic>>();
              if (q.isEmpty) return list.take(12);
              return list
                  .where((m) =>
                      (m['name']?.toString() ?? '').toLowerCase().contains(q) ||
                      (m['brand_name']?.toString() ?? '')
                          .toLowerCase()
                          .contains(q) ||
                      (m['generic_name']?.toString() ?? '')
                          .toLowerCase()
                          .contains(q) ||
                      (m['category']?.toString() ?? '')
                          .toLowerCase()
                          .contains(q))
                  .take(15);
            },
            onSelected: (option) {
              setState(() => _selectedMed = option);
              WidgetsBinding.instance.addPostFrameCallback((_) {
                _sellFocus.requestFocus();
              });
            },
            fieldViewBuilder: (ctx, ctrl, focusNode, onFieldSubmitted) {
              _medFocusRef = focusNode;
              return TextField(
                controller: ctrl,
                focusNode: focusNode,
                decoration: InputDecoration(
                  hintText: 'Type medicine name (e.g. Dolo 650, Pan-D)...',
                  prefixIcon: const Icon(Icons.search_rounded,
                      size: 18, color: TwColors.indigo700),
                  fillColor: Colors.white,
                  isDense: true,
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  suffixIcon: _selectedMed != null
                      ? IconButton(
                          icon: const Icon(Icons.close_rounded, size: 16),
                          onPressed: () {
                            setState(() {
                              _selectedMed = null;
                              _sellCtrl.clear();
                              _autoKey += 1;
                            });
                          },
                        )
                      : null,
                ),
                onSubmitted: (_) => onFieldSubmitted(),
              );
            },
            optionsViewBuilder: (ctx, onSelected, options) {
              return Align(
                alignment: Alignment.topLeft,
                child: Material(
                  elevation: 6,
                  borderRadius: BorderRadius.circular(14),
                  color: Colors.white,
                  child: ConstrainedBox(
                    constraints:
                        const BoxConstraints(maxHeight: 280, maxWidth: 460),
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      shrinkWrap: true,
                      itemCount: options.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final opt = options.elementAt(i);
                        final optAvail = _liveAvailFor(opt);
                        return ListTile(
                          dense: true,
                          onTap: () => onSelected(opt),
                          title: Text(
                            opt['name']?.toString() ?? '',
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 13),
                          ),
                          subtitle: Text(
                            '${opt['category'] ?? 'General'} • Rate: ${amtFmt.format((opt['unit_price'] as num?)?.toDouble() ?? (opt['mrp'] as num?)?.toDouble() ?? 0)} • Avail: $optAvail ${opt['unit'] ?? ''}',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: optAvail > 0
                                  ? TwColors.slate500
                                  : TwColors.rose600,
                            ),
                          ),
                          trailing: TwBadge(
                            label: '$optAvail',
                            color: optAvail > 0
                                ? TwColors.indigo700
                                : TwColors.rose700,
                            bg: optAvail > 0
                                ? TwColors.indigo50
                                : TwColors.rose50,
                            border: optAvail > 0
                                ? TwColors.indigo100
                                : TwColors.rose200,
                          ),
                        );
                      },
                    ),
                  ),
                ),
              );
            },
          );

          final infoChips = Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _miniField('TYPE', typeLabel, TwColors.slate700),
              _miniField(
                'AVAIL',
                med == null ? '—' : '$avail $unit',
                avail > 0 ? TwColors.indigo700 : TwColors.rose600,
              ),
              _miniField(
                'LINE TOTAL',
                linePreview == null ? '—' : amtFmt.format(linePreview),
                TwColors.indigo800,
              ),
            ],
          );

          final sellBox = SizedBox(
            width: wide ? 100 : double.infinity,
            child: TextField(
              controller: _sellCtrl,
              focusNode: _sellFocus,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _addCurrentToDraft(),
              decoration: const InputDecoration(
                labelText: 'QTY',
                hintText: '0',
                fillColor: Colors.white,
                isDense: true,
                contentPadding:
                    EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              ),
            ),
          );

          final addBtn = OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: TwColors.indigo700,
              side: const BorderSide(color: TwColors.indigo700),
            ),
            onPressed: _addCurrentToDraft,
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Add'),
          );

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header row + optional customer name
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TwBadge(
                        label: 'NEW BILL',
                        color: TwColors.indigo700,
                        bg: Colors.white,
                        border: TwColors.indigo100,
                      ),
                      SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'Add 1 or multiple medicines to the same bill — press Enter after qty to add next.',
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              fontSize: 12,
                              color: TwColors.slate600,
                              fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    width: 240,
                    child: TextField(
                      controller: _customerCtrl,
                      decoration: const InputDecoration(
                        hintText: 'Customer Name (optional)',
                        prefixIcon: Icon(Icons.person_outline_rounded, size: 17),
                        fillColor: Colors.white,
                        isDense: true,
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Input row
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(flex: 4, child: autoField),
                    const SizedBox(width: 12),
                    infoChips,
                    const SizedBox(width: 12),
                    sellBox,
                    const SizedBox(width: 8),
                    addBtn,
                  ],
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    autoField,
                    const SizedBox(height: 10),
                    infoChips,
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(child: sellBox),
                        const SizedBox(width: 8),
                        addBtn,
                      ],
                    ),
                  ],
                ),

              // Draft items list (for multi-medicine bill)
              if (_draft.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: TwColors.indigo100),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text(
                        'CURRENT BILL ITEMS',
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 0.6,
                          fontWeight: FontWeight.w800,
                          color: TwColors.indigo700,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._draft.asMap().entries.map((mapEntry) {
                        final idx = mapEntry.key;
                        final d = mapEntry.value;
                        final u = d.medicine['unit']?.toString() ?? '';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: Text(
                                  '${idx + 1}. ${d.medicine['name']}',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      fontSize: 13),
                                ),
                              ),
                              Text(
                                '${d.soldQty} $u × ${amtFmt.format(d.unitPrice)}',
                                style: const TextStyle(
                                    fontSize: 12, color: TwColors.slate600),
                              ),
                              const SizedBox(width: 14),
                              Text(
                                amtFmt.format(d.lineTotal),
                                style: const TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  color: TwColors.indigo800,
                                ),
                              ),
                              IconButton(
                                tooltip: 'Remove',
                                constraints: const BoxConstraints(
                                    minWidth: 28, minHeight: 28),
                                padding: const EdgeInsets.all(4),
                                icon: const Icon(Icons.close_rounded,
                                    size: 16, color: TwColors.rose600),
                                onPressed: () =>
                                    setState(() => _draft.removeAt(idx)),
                              ),
                            ],
                          ),
                        );
                      }),
                      const Divider(height: 14),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 12,
                        runSpacing: 8,
                        children: [
                          Text(
                            '${_draft.length} ${_draft.length == 1 ? 'medicine' : 'medicines'} • $draftUnits units • Grand Total: ${amtFmt.format(draftTotal)}',
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: TwColors.slate900,
                            ),
                          ),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              TextButton(
                                onPressed: _saving
                                    ? null
                                    : () => setState(() => _draft.clear()),
                                child: const Text('Clear'),
                              ),
                              if (widget.canPrintPdf)
                                OutlinedButton.icon(
                                  onPressed: _saving
                                      ? null
                                      : () => _saveDraftBill(autoPrint: true),
                                  icon: const Icon(Icons.print_rounded, size: 16),
                                  label: const Text('Save & Print'),
                                ),
                              ElevatedButton.icon(
                                onPressed: _saving
                                    ? null
                                    : () => _saveDraftBill(autoPrint: false),
                                icon: _saving
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white),
                                      )
                                    : const Icon(Icons.check_rounded, size: 17),
                                label: Text(
                                    _saving ? 'Saving...' : 'Save Bill'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ] else if (med != null && typedSell > 0) ...[
                // Convenient 1-click Save bar when selling just 1 medicine
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    if (widget.canPrintPdf) ...[
                      OutlinedButton.icon(
                        onPressed: _saving
                            ? null
                            : () => _saveDraftBill(autoPrint: true),
                        icon: const Icon(Icons.print_rounded, size: 16),
                        label: const Text('Save & Print Bill'),
                      ),
                      const SizedBox(width: 8),
                    ],
                    ElevatedButton.icon(
                      onPressed: _saving
                          ? null
                          : () => _saveDraftBill(autoPrint: false),
                      icon: const Icon(Icons.check_rounded, size: 17),
                      label: const Text('Save Single Bill'),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _miniField(String label, String value, Color valueColor) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: TwColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: const TextStyle(
                  fontSize: 9.5,
                  letterSpacing: 0.5,
                  fontWeight: FontWeight.w700,
                  color: TwColors.slate400)),
          const SizedBox(height: 1),
          Text(value,
              style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: valueColor)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == 1) {
      return Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
            child: Row(
              children: [
                _modePill('Daily Sales Register', 0),
                const SizedBox(width: 8),
                _modePill('Legacy Customer Bills', 1),
              ],
            ),
          ),
          const Expanded(child: BillingView()),
        ],
      );
    }

    final totalBills =
        (_summary['totalBills'] as num?)?.toInt() ?? _bills.length;
    final totalUnits = (_summary['totalUnitsSold'] as num?)?.toInt() ?? 0;
    final totalAmount = (_summary['totalAmount'] as num?)?.toDouble() ?? 0;
    final pendingCount = (_summary['pendingCount'] as num?)?.toInt() ?? 0;
    final pendingUnits = (_summary['pendingUnits'] as num?)?.toInt() ?? 0;
    final amtFmt = NumberFormat.currency(symbol: '₹', decimalDigits: 2);
    final rsCompact = NumberFormat.currency(symbol: '₹', decimalDigits: 0);
    final lastSyncTime = _lastSyncRun?['executed_at']?.toString();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        // Header + Mode switch + Actions
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Daily Sales Register',
                  style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: TwColors.slate900),
                ),
                SizedBox(height: 2),
                Text(
                  'Add 1 or multiple medicines in a single bill — stock auto-updates every night at 10:00 PM IST.',
                  style: TextStyle(fontSize: 13, color: TwColors.slate500),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _modePill('Daily Sales Register', 0),
                _modePill('Legacy Bills', 1),
                OutlinedButton.icon(
                  onPressed: _exportCsv,
                  icon: const Icon(Icons.download_rounded, size: 17),
                  label: const Text('Export CSV'),
                ),
                ElevatedButton.icon(
                  onPressed: (_syncing || pendingCount == 0)
                      ? null
                      : _triggerSyncNow,
                  icon: _syncing
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.sync_rounded, size: 17),
                  label: Text(_syncing ? 'Syncing...' : 'Sync Now'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 18),

        // 4 Top-Strip ERP KPI Cards (clean 2x2 compact grid on mobile!)
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth > 900 ? 4 : 2;
            final compact = c.maxWidth < 540;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: cols,
              crossAxisSpacing: compact ? 10 : 14,
              mainAxisSpacing: compact ? 10 : 14,
              childAspectRatio: cols == 4 ? 2.0 : (compact ? 1.65 : 2.3),
              children: [
                _topStripKpi('Bills on Date', '$totalBills',
                    _formatDateLabel(_selectedDate), TwColors.indigo700),
                _topStripKpi('Sales Total', rsCompact.format(totalAmount),
                    '$totalUnits total units sold', TwColors.violet600),
                _topStripKpi(
                  'Pending 10 PM Sync',
                  '$pendingCount',
                  '$pendingUnits units queued for deduction',
                  TwColors.amber600,
                ),
                _topStripKpi(
                  'Auto Stock Sync',
                  '10:00 PM',
                  lastSyncTime != null
                      ? 'Last sync: ${_formatTime(lastSyncTime)}'
                      : 'Nightly IST schedule',
                  TwColors.emerald500,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // SINGLE UNIFIED ROUNDED CARD
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Date Navigation + Search Filter Bar
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        IconButton(
                          tooltip: 'Previous Day',
                          style: IconButton.styleFrom(
                            side: const BorderSide(color: TwColors.slate200),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => _shiftDate(-1),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                        OutlinedButton.icon(
                          onPressed: _pickDate,
                          icon: const Icon(Icons.calendar_today_rounded,
                              size: 15),
                          label: Text(
                            _isToday
                                ? 'Today • ${_formatDateLabel(_selectedDate)}'
                                : _formatDateLabel(_selectedDate),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Next Day',
                          style: IconButton.styleFrom(
                            side: const BorderSide(color: TwColors.slate200),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                          ),
                          onPressed: () => _shiftDate(1),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                        if (!_isToday)
                          TextButton(
                            onPressed: () {
                              setState(() => _selectedDate = _todayIst);
                              _load();
                            },
                            child: const Text('Jump to Today'),
                          ),
                      ],
                    ),
                    SizedBox(
                      width: 260,
                      child: TextField(
                        controller: _searchFilterCtrl,
                        decoration: InputDecoration(
                          hintText: 'Filter by bill, customer, medicine...',
                          isDense: true,
                          prefixIcon:
                              const Icon(Icons.filter_list_rounded, size: 17),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 10),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.close_rounded,
                                      size: 16),
                                  onPressed: () {
                                    _searchFilterCtrl.clear();
                                    setState(() => _searchQuery = '');
                                    _load();
                                  },
                                )
                              : null,
                        ),
                        onChanged: (v) {
                          _searchDebouncer.run(() {
                            if (!mounted) return;
                            setState(() => _searchQuery = v);
                            _load();
                          });
                        },
                        onSubmitted: (v) {
                          _searchDebouncer.cancel();
                          setState(() => _searchQuery = v);
                          _load();
                        },
                      ),
                    ),
                  ],
                ),
              ),

              if (_recentDates.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        const Text(
                          'Recent Dates:',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: TwColors.slate500),
                        ),
                        const SizedBox(width: 8),
                        ..._recentDates.map((d) {
                          final ymd = d['entry_date']?.toString() ?? '';
                          final active = ymd == _selectedDate;
                          final cnt = d['entry_count'] ?? 0;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(999),
                              onTap: () {
                                setState(() => _selectedDate = ymd);
                                _load();
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 10, vertical: 4),
                                decoration: BoxDecoration(
                                  color: active
                                      ? TwColors.indigo700
                                      : TwColors.slate100,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  '${_formatShortDate(ymd)} ($cnt)',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: active
                                        ? Colors.white
                                        : TwColors.slate700,
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),

              const Divider(height: 1),

              if (_isToday) _buildQuickBillBuilder(),

              if (!_isToday)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  color: TwColors.slate50,
                  child: Row(
                    children: [
                      const Icon(Icons.history_rounded,
                          size: 16, color: TwColors.slate500),
                      const SizedBox(width: 8),
                      Text(
                        'Viewing historical register for ${_formatDateLabel(_selectedDate)}',
                        style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: TwColors.slate600),
                      ),
                    ],
                  ),
                ),

              const Divider(height: 1),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeletonTable(rows: 6),
                )
              else if (_bills.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(36),
                  child: Center(
                    child: Column(
                      children: [
                        const Icon(Icons.edit_note_rounded,
                            size: 40, color: TwColors.slate300),
                        const SizedBox(height: 8),
                        Text(
                          _isToday
                              ? 'No bills recorded yet today. Add 1 or more medicines above to save your first bill.'
                              : 'No sales recorded on ${_formatDateLabel(_selectedDate)}.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: TwColors.slate500, fontSize: 13.5),
                        ),
                      ],
                    ),
                  ),
                )
              else
                TwFullWidthDataTable(
                  dataRowMinHeight: 62,
                  dataRowMaxHeight: 78,
                  columns: const [
                    DataColumn(label: Text('BILL / TIME')),
                    DataColumn(label: Text('CUSTOMER')),
                    DataColumn(label: Text('MEDICINES')),
                    DataColumn(label: Text('TOTAL QTY')),
                    DataColumn(label: Text('GRAND TOTAL')),
                    DataColumn(label: Text('STATUS')),
                    DataColumn(label: Text('ACTION')),
                  ],
                  rows: _bills.map((raw) {
                    final b = raw as Map<String, dynamic>;
                    final items = (b['items'] as List<dynamic>? ?? []);
                    final isPending = b['sync_status'] == 'PENDING';
                    final allPending = b['all_pending'] == true;
                    final summaryNames = items
                        .take(2)
                        .map((i) =>
                            '${i['medicine_name_snapshot']} (-${i['sold_qty']})')
                        .join(', ');
                    final extraCount =
                        items.length > 2 ? ' +${items.length - 2} more' : '';
                    final phData =
                        _pharmacy.isNotEmpty ? _pharmacy : widget.pharmacy;

                    return DataRow(cells: [
                      DataCell(Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            b['bill_no']?.toString() ?? '',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: TwColors.slate900,
                            ),
                          ),
                          Text(
                            _formatTime(b['created_at']?.toString()),
                            style: const TextStyle(
                                fontSize: 11.5, color: TwColors.slate500),
                          ),
                        ],
                      )),
                      DataCell(Text(
                        b['customer_name']?.toString() ?? 'Walk-in Customer',
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: TwColors.slate800),
                      )),
                      DataCell(Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$summaryNames$extraCount',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                          const SizedBox(height: 2),
                          TwBadge(
                            label:
                                '${items.length} ${items.length == 1 ? 'item' : 'items'}',
                            color: TwColors.indigo700,
                            bg: TwColors.indigo50,
                            border: TwColors.indigo100,
                          ),
                        ],
                      )),
                      DataCell(Text(
                        '${b['total_qty'] ?? 0} units',
                        style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: TwColors.rose600),
                      )),
                      DataCell(Text(
                        amtFmt.format((b['total_amount'] as num?)?.toDouble() ?? 0),
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 13.5,
                          color: TwColors.slate900,
                        ),
                      )),
                      DataCell(TwBadge(
                        label: isPending ? 'PENDING 10 PM' : 'SYNCED',
                        color: isPending
                            ? TwColors.amber700
                            : TwColors.emerald700,
                        bg: isPending ? TwColors.amber50 : TwColors.emerald50,
                        border:
                            isPending ? TwColors.amber200 : TwColors.emerald200,
                      )),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (widget.canPrintPdf)
                              IconButton(
                                tooltip: 'Print Full Bill',
                                icon: const Icon(Icons.print_rounded,
                                    size: 18, color: TwColors.indigo700),
                                onPressed: () => showSalesReceiptDialog(
                                  context,
                                  pharmacy: phData,
                                  bill: b,
                                ),
                              ),
                            IconButton(
                              tooltip: 'View / Edit Items',
                              icon: const Icon(Icons.visibility_outlined,
                                  size: 18, color: TwColors.slate600),
                              onPressed: () => _openBillItemsDialog(b),
                            ),
                            if (allPending)
                              IconButton(
                                tooltip: 'Undo Entire Bill',
                                icon: const Icon(Icons.undo_rounded,
                                    size: 18, color: TwColors.rose600),
                                onPressed: () => _deletePendingBill(b),
                              )
                            else
                              const Padding(
                                padding: EdgeInsets.only(left: 2),
                                child: Text('✓',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w800,
                                        color: TwColors.emerald700)),
                              ),
                          ],
                        ),
                      ),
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
