import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';
import 'pharmacy_detail_page.dart';

// ============================================================================
// SUBSCRIPTIONS (MANUAL MONTHLY RECORD BY SUPER ADMIN)
// ============================================================================
class SubscriptionsView extends StatefulWidget {
  const SubscriptionsView({super.key});
  @override
  State<SubscriptionsView> createState() => _SubscriptionsViewState();
}

class _SubscriptionsViewState extends State<SubscriptionsView> {
  bool _loading = true;
  List<dynamic> _subs = [];
  List<dynamic> _pharmacies = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        AdminApiClient.instance.get('/api/super-admin/subscriptions'),
        AdminApiClient.instance.get('/api/super-admin/pharmacies'),
      ]);
      if (mounted) {
        setState(() {
          _subs = results[0]['subscriptions'] as List<dynamic>? ?? [];
          _pharmacies = results[1]['pharmacies'] as List<dynamic>? ?? [];
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addSubscriptionDialog() async {
    if (_pharmacies.isEmpty) return;
    String selectedPharmaId = _pharmacies.first['id'].toString();
    final monthCtrl =
        TextEditingController(text: DateFormat('yyyy-MM').format(DateTime.now()));
    final amountCtrl = TextEditingController(text: '999');
    final planCtrl = TextEditingController(text: 'Standard Monthly');
    final refCtrl = TextEditingController();
    String status = 'PAID';
    String mode = 'UPI';
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Monthly Subscription Record'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: selectedPharmaId,
                    decoration: const InputDecoration(labelText: 'Pharmacy'),
                    items: _pharmacies
                        .map((p) => DropdownMenuItem(
                              value: p['id'].toString(),
                              child: Text(p['name'].toString()),
                            ))
                        .toList(),
                    onChanged: (v) => setLocal(() => selectedPharmaId = v!),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                      controller: planCtrl,
                      decoration: const InputDecoration(labelText: 'Plan Name')),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                        child: TextField(
                            controller: monthCtrl,
                            decoration: const InputDecoration(
                                labelText: 'Month (YYYY-MM)'))),
                    const SizedBox(width: 10),
                    Expanded(
                        child: TextField(
                            controller: amountCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                                labelText: 'Amount (INR)'))),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: status,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: const ['PAID', 'PENDING', 'OVERDUE', 'WAIVED']
                            .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setLocal(() => status = v!),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: mode,
                        decoration: const InputDecoration(labelText: 'Mode'),
                        items: const ['UPI', 'BANK_TRANSFER', 'CASH', 'CARD']
                            .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                            .toList(),
                        onChanged: (v) => setLocal(() => mode = v!),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 10),
                  TextField(
                      controller: refCtrl,
                      decoration: const InputDecoration(
                          labelText: 'Transaction Reference No.')),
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
                      setLocal(() => saving = true);
                      try {
                        await AdminApiClient.instance
                            .post('/api/super-admin/subscriptions', {
                          'pharmacy_id': selectedPharmaId,
                          'plan_name': planCtrl.text.trim(),
                          'billing_month': monthCtrl.text.trim(),
                          'amount': double.tryParse(amountCtrl.text.trim()) ?? 0,
                          'status': status,
                          'payment_mode': mode,
                          'reference_no': refCtrl.text.trim(),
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
              label: Text(saving ? 'Saving...' : 'Save Record'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 12,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Monthly Subscriptions',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                Text('Manually record monthly subscription payments per pharmacy.',
                    style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _addSubscriptionDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add Manual Record'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading)
          const TwSkeletonTable(rows: 5)
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: TwFullWidthDataTable(
              columns: const [
                DataColumn(label: Text('PHARMACY')),
                DataColumn(label: Text('MONTH')),
                DataColumn(label: Text('PLAN')),
                DataColumn(label: Text('AMOUNT')),
                DataColumn(label: Text('MODE')),
                DataColumn(label: Text('STATUS')),
              ],
              rows: _subs
                  .map((s) => DataRow(cells: [
                        DataCell(Text(s['pharmacy_name'] ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w600))),
                        DataCell(Text(s['billing_month'] ?? '')),
                        DataCell(Text(s['plan_name'] ?? '')),
                        DataCell(Text('₹${s['amount']}')),
                        DataCell(Text(s['payment_mode'] ?? '')),
                        DataCell(TwBadge(
                          label: s['status'] ?? '',
                          color: s['status'] == 'PAID'
                              ? TwColors.emerald700
                              : TwColors.amber700,
                          bg: s['status'] == 'PAID'
                              ? TwColors.emerald50
                              : TwColors.amber50,
                          border: s['status'] == 'PAID'
                              ? TwColors.emerald200
                              : TwColors.amber200,
                        )),
                      ]))
                  .toList(),
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// INQUIRIES VIEW (Exact match to uploaded screenshot + Convert to Pharmacy!)
// ============================================================================
class InquiriesView extends StatefulWidget {
  const InquiriesView({super.key});
  @override
  State<InquiriesView> createState() => _InquiriesViewState();
}

class _InquiriesViewState extends State<InquiriesView> {
  bool _loading = true;
  String _filter = ''; // '' | NEW | CONTACTED | CONVERTED
  List<dynamic> _inquiries = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await AdminApiClient.instance.get('/api/super-admin/inquiries');
      if (mounted) {
        setState(() => _inquiries = res['inquiries'] as List<dynamic>? ?? []);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _updateStatus(String id, String status) async {
    await AdminApiClient.instance
        .patch('/api/super-admin/inquiries/$id', {'status': status});
    _load();
  }

  Future<void> _convertToPharmacy(Map<String, dynamic> inq) async {
    final nameCtrl = TextEditingController(text: inq['pharmacy_name']?.toString() ?? '');
    final ownerCtrl = TextEditingController(text: inq['owner_name']?.toString() ?? '');
    final phoneCtrl = TextEditingController(text: inq['contact_no']?.toString() ?? '');
    final cityCtrl = TextEditingController(text: inq['city']?.toString() ?? '');
    final stateCtrl = TextEditingController(text: inq['state']?.toString() ?? '');
    final emailCtrl = TextEditingController(text: inq['email']?.toString() ?? '');
    final passCtrl = TextEditingController(text: 'Temp@123!');
    final formKey = GlobalKey<FormState>();
    bool converting = false;

    final converted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
        title: const Text('Convert Inquiry to Pharmacy'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Pharmacy Name *')),
                  const SizedBox(height: 10),
                  TextFormField(controller: ownerCtrl, decoration: const InputDecoration(labelText: 'Owner Name *')),
                  const SizedBox(height: 10),
                  TextFormField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Contact No. *')),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextFormField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City *'))),
                    const SizedBox(width: 10),
                    Expanded(child: TextFormField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State *'))),
                  ]),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: emailCtrl,
                    keyboardType: TextInputType.emailAddress,
                    decoration: const InputDecoration(
                      labelText: 'Owner Email ID * (Used as Login ID)',
                      hintText: 'owner@pharmacy.com',
                    ),
                    validator: (v) {
                      final s = (v ?? '').trim();
                      if (s.isEmpty) return 'Email is required';
                      if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) {
                        return 'Enter a valid email address';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 10),
                  TextFormField(controller: passCtrl, decoration: const InputDecoration(labelText: 'Temp Password (24h reset) *')),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: converting ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton.icon(
            onPressed: converting
                ? null
                : () async {
                    if (!formKey.currentState!.validate()) return;
                    setLocal(() => converting = true);
                    try {
                      await AdminApiClient.instance.post('/api/super-admin/pharmacies', {
                        'name': nameCtrl.text.trim(),
                        'ownerName': ownerCtrl.text.trim(),
                        'contactNo': phoneCtrl.text.trim(),
                        'city': cityCtrl.text.trim(),
                        'state': stateCtrl.text.trim(),
                        'email': emailCtrl.text.trim().toLowerCase(),
                        'password': passCtrl.text,
                      });
                      await AdminApiClient.instance.patch(
                        '/api/super-admin/inquiries/${inq['id']}',
                        {'status': 'CONVERTED'},
                      );
                      if (ctx.mounted) Navigator.pop(ctx, true);
                    } catch (e) {
                      if (ctx.mounted) {
                        setLocal(() => converting = false);
                        TwToast.error(ctx, e.toString());
                      }
                    }
                  },
            icon: converting
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.check_circle_outline_rounded, size: 17),
            label: Text(converting ? 'Creating...' : 'Create & Mark Converted'),
          ),
        ],
      ),
      ),
    );

    if (converted == true && mounted) {
      TwToast.success(context, 'Inquiry converted to pharmacy successfully!');
      _load();
    }
  }

  Widget _filterPill(String label, String value) {
    final active = _filter == value;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () => setState(() => _filter = value),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: active ? TwColors.teal700 : TwColors.slate100,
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

  TwBadge _statusBadge(String status) {
    if (status == 'NEW') {
      return const TwBadge(
        label: 'New',
        color: TwColors.amber700,
        bg: TwColors.amber50,
        border: TwColors.amber200,
      );
    }
    if (status == 'CONTACTED') {
      return const TwBadge(
        label: 'Contacted',
        color: TwColors.blue700,
        bg: TwColors.blue50,
        border: TwColors.blue200,
      );
    }
    if (status == 'CONVERTED') {
      return const TwBadge(
        label: 'Converted',
        color: TwColors.emerald700,
        bg: TwColors.emerald50,
        border: TwColors.emerald200,
      );
    }
    return TwBadge(
      label: status,
      color: TwColors.slate700,
      bg: TwColors.slate100,
      border: TwColors.slate200,
    );
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _inquiries
        .where((i) => _filter.isEmpty || i['status']?.toString() == _filter)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'New Pharmacy Inquiries',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: TwColors.slate900,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Review inbound pharmacy leads and convert them directly into onboarded stores.',
          style: TextStyle(fontSize: 13.5, color: TwColors.slate500),
        ),
        const SizedBox(height: 18),

        // SINGLE UNIFIED CARD: Status Pills + Full-Width Table
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _filterPill('All', ''),
                    _filterPill('New', 'NEW'),
                    _filterPill('Contacted', 'CONTACTED'),
                    _filterPill('Converted', 'CONVERTED'),
                  ],
                ),
              ),
              const Divider(height: 1),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeleton(height: 180, borderRadius: 12),
                )
              else if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text('No inquiries found in this status.',
                        style: TextStyle(color: TwColors.slate500)),
                  ),
                )
              else
                TwFullWidthDataTable(
                  dataRowMinHeight: 68,
                  dataRowMaxHeight: 82,
                  columnSpacing: 22,
                  columns: const [
                    DataColumn(label: Text('LEAD & PHARMACY')),
                    DataColumn(label: Text('CITY')),
                    DataColumn(label: Text('CONTACT')),
                    DataColumn(label: Text('PLAN & PRICE')),
                    DataColumn(label: Text('MESSAGE')),
                    DataColumn(label: Text('STATUS')),
                    DataColumn(label: Text('ACTIONS')),
                  ],
                  rows: filtered.map((raw) {
                    final inq = raw as Map<String, dynamic>;
                    final status = inq['status']?.toString() ?? 'NEW';
                    final planName = inq['plan_name']?.toString() ?? '';
                    final billingCycle = inq['billing_cycle']?.toString() ?? '';
                    final planPrice = inq['plan_price']?.toString() ?? '';
                    return DataRow(cells: [
                      DataCell(Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            inq['owner_name']?.toString() ?? '',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: TwColors.slate900,
                            ),
                          ),
                          Text(
                            inq['pharmacy_name']?.toString() ?? '',
                            style: const TextStyle(
                              fontSize: 12,
                              color: TwColors.slate500,
                            ),
                          ),
                        ],
                      )),
                      DataCell(Text('${inq['city']}, ${inq['state']}',
                          style: const TextStyle(fontSize: 13))),
                      DataCell(Text(inq['contact_no']?.toString() ?? '',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                            color: TwColors.slate700,
                          ))),
                      DataCell(
                        planName.isEmpty && planPrice.isEmpty
                            ? const Text('—',
                                style: TextStyle(color: TwColors.slate400))
                            : Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TwBadge(
                                    label: planName.isNotEmpty
                                        ? planName
                                        : 'Selected Plan',
                                    color: TwColors.teal700,
                                    bg: TwColors.teal50,
                                    border: TwColors.teal100,
                                  ),
                                  if (planPrice.isNotEmpty ||
                                      billingCycle.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      [
                                        if (planPrice.isNotEmpty) planPrice,
                                        if (billingCycle.isNotEmpty)
                                          billingCycle,
                                      ].join(' • '),
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: TwColors.slate600,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                      ),
                      DataCell(Text(
                        inq['message']?.toString() ?? '—',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: TwColors.slate700,
                        ),
                      )),
                      DataCell(_statusBadge(status)),
                      DataCell(
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (status == 'NEW') ...[
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 12, vertical: 8),
                                ),
                                onPressed: () => _updateStatus(
                                    inq['id'].toString(), 'CONTACTED'),
                                child: const Text('Mark Contacted'),
                              ),
                              const SizedBox(width: 8),
                            ],
                            if (status != 'CONVERTED')
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                ),
                                onPressed: () => _convertToPharmacy(inq),
                                child: const Text('Convert to Pharmacy'),
                              )
                            else
                              const TwBadge(
                                label: '✓ Onboarded',
                                color: TwColors.emerald700,
                                bg: TwColors.emerald50,
                                border: TwColors.emerald200,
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

// ============================================================================
// NOTIFICATION PERMISSIONS (APP & WHATSAPP) + CONTROL FILE EDITOR
// ============================================================================
class NotificationControlView extends StatefulWidget {
  const NotificationControlView({super.key});
  @override
  State<NotificationControlView> createState() => _NotificationControlViewState();
}

class _NotificationControlViewState extends State<NotificationControlView> {
  bool _loading = true;
  bool _saving = false;
  int _tab = 0; // 0 = Pharmacy Permissions, 1 = Control File JSON
  final _ctrl = TextEditingController();
  Map<String, dynamic> _permSummary = {};
  List<dynamic> _permRows = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        AdminApiClient.instance.get('/api/super-admin/notification-permissions'),
        AdminApiClient.instance.get('/api/super-admin/notification-control'),
      ]);
      if (mounted) {
        _permSummary =
            results[0]['summary'] as Map<String, dynamic>? ?? {};
        _permRows = results[0]['pharmacies'] as List<dynamic>? ?? [];
        _ctrl.text =
            const JsonEncoder.withIndent('  ').convert(results[1]['config']);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final decoded = jsonDecode(_ctrl.text) as Map<String, dynamic>;
      await AdminApiClient.instance
          .put('/api/super-admin/notification-control', decoded);
      if (mounted) {
        TwToast.success(context, 'Notification control file saved!');
      }
    } catch (e) {
      if (mounted) {
        TwToast.error(context, 'Invalid JSON: $e');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _permChip(bool allowed) {
    return TwBadge(
      label: allowed ? 'ALLOWED' : 'NOT ALLOWED',
      color: allowed ? TwColors.emerald700 : TwColors.rose700,
      bg: allowed ? TwColors.emerald50 : TwColors.rose50,
      border: allowed ? TwColors.emerald200 : TwColors.rose200,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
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
                Text('Notifications & Permissions',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                Text(
                    'Track App & WhatsApp notification permissions per pharmacy and manage platform templates.',
                    style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Pharmacy Permissions'),
                  selected: _tab == 0,
                  onSelected: (_) => setState(() => _tab = 0),
                ),
                ChoiceChip(
                  label: const Text('Control File'),
                  selected: _tab == 1,
                  onSelected: (_) => setState(() => _tab = 1),
                ),
                if (_tab == 1)
                  ElevatedButton.icon(
                    onPressed: _saving ? null : _save,
                    icon: const Icon(Icons.save_rounded, size: 18),
                    label: Text(_saving ? 'Saving...' : 'Save Control File'),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading)
          const TwSkeletonTable(rows: 8)
        else if (_tab == 0) ...[
          LayoutBuilder(
            builder: (_, c) {
              final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 540 ? 2 : 1;
              final cards = [
                ['App Allowed', '${_permSummary['appAllowed'] ?? 0}', TwColors.emerald600],
                ['App Not Allowed', '${_permSummary['appDenied'] ?? 0}', TwColors.rose600],
                ['WhatsApp Allowed', '${_permSummary['whatsappAllowed'] ?? 0}', TwColors.emerald600],
                ['WhatsApp Not Allowed', '${_permSummary['whatsappDenied'] ?? 0}', TwColors.rose600],
              ];
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  mainAxisExtent: 92,
                ),
                itemCount: cards.length,
                itemBuilder: (_, i) => Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(cards[i][0] as String,
                            style: const TextStyle(
                                fontSize: 12,
                                color: TwColors.slate500,
                                fontWeight: FontWeight.w600)),
                        const SizedBox(height: 4),
                        Text(cards[i][1] as String,
                            style: TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w700,
                                color: cards[i][2] as Color)),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 16),
          Card(
            clipBehavior: Clip.antiAlias,
            child: TwFullWidthDataTable(
              columns: const [
                DataColumn(label: Text('PHARMACY')),
                DataColumn(label: Text('OWNER')),
                DataColumn(label: Text('CONTACT')),
                DataColumn(label: Text('CITY')),
                DataColumn(label: Text('APP NOTIFICATION')),
                DataColumn(label: Text('WHATSAPP NOTIFICATION')),
                DataColumn(label: Text('SEND MSG')),
              ],
              rows: _permRows.map((p) {
                final appOn = p['appNotificationsEnabled'] == true;
                final waOn = p['whatsappNotificationsEnabled'] == true;
                return DataRow(cells: [
                  DataCell(Text(p['pharmacyName']?.toString() ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600))),
                  DataCell(Text(p['ownerName']?.toString() ?? '')),
                  DataCell(Text(p['contactNo']?.toString() ?? '')),
                  DataCell(Text(p['city']?.toString() ?? '')),
                  DataCell(_permChip(appOn)),
                  DataCell(_permChip(waOn)),
                  DataCell(
                    OutlinedButton.icon(
                      onPressed: () => showSendMessageDialog(
                        context,
                        pharmacyId: p['pharmacyId'].toString(),
                        pharmacyName: p['pharmacyName']?.toString() ?? 'Pharmacy',
                      ),
                      icon: const Icon(Icons.send_rounded, size: 14),
                      label: const Text('Send'),
                    ),
                  ),
                ]);
              }).toList(),
            ),
          ),
        ] else
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _ctrl,
                maxLines: 22,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                decoration: const InputDecoration(border: InputBorder.none),
              ),
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// COMMON LEGAL SCREENS (PRIVACY POLICY & TERMS OF USE)
// ============================================================================
class LegalView extends StatelessWidget {
  const LegalView({super.key, required this.page});
  final String page; // 'privacy' | 'terms'

  @override
  Widget build(BuildContext context) {
    final isPrivacy = page == 'privacy';
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 780),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isPrivacy ? 'Privacy Policy' : 'Terms of Use',
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    const Text('Effective Date: December 28, 2026',
                        style: TextStyle(fontSize: 12, color: TwColors.slate500)),
                    const Divider(height: 28),
                    if (isPrivacy) ...const [
                      _LegalBlock('1. Encrypted .webp Document Storage',
                          'All pharmacy license and registration images are automatically converted to .webp format (EXIF stripped) and encrypted with AES-256-GCM using per-pharmacy HKDF-SHA256 derived keys before being stored as opaque ciphertext chunks in Cloud Firestore. Raw images are unreadable without server decryption keys.'),
                      _LegalBlock('2. Structured Data (Neon PostgreSQL)',
                          'Medicine inventory, daily billing records, weekly update history, subscriptions, inquiries, and audit logs are stored securely in Neon PostgreSQL.'),
                      _LegalBlock('3. Read-Only Public Subdomains',
                          'Only pharmacy registration number, drug license number, contact details, and medicine stock availability are shown on public <slug>.pharmahub.in subdomains in strict read-only mode.'),
                    ] else ...const [
                      _LegalBlock('1. 24-Hour Forced Password Change',
                          'Every newly created pharmacy owner account must change its temporary password within 24 hours before adding or editing any data.'),
                      _LegalBlock('2. Mandatory Profile Verification',
                          'Email, shop registration number, drug license number, and encrypted license document upload are required before a public subdomain may be released by Super Admin.'),
                      _LegalBlock('3. Weekly Update Compliance',
                          'Pharmacies must update medicine records weekly; Super Admin audits compliance monthly.'),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LegalBlock extends StatelessWidget {
  const _LegalBlock(this.title, this.body);
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          Text(body,
              style: const TextStyle(
                  fontSize: 13.5, height: 1.5, color: TwColors.slate700)),
        ],
      ),
    );
  }
}
