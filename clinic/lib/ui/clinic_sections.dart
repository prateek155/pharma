import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/clinic_api_client.dart';
import '../core/clinic_theme.dart';

// 1. DASHBOARD
class ClinicDashboardView extends StatefulWidget {
  const ClinicDashboardView({super.key, required this.clinic});
  final Map<String, dynamic> clinic;

  @override
  State<ClinicDashboardView> createState() => _ClinicDashboardViewState();
}

class _ClinicDashboardViewState extends State<ClinicDashboardView> {
  bool _loading = true;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ClinicApiClient.instance.get('/api/clinic/dashboard');
      if (mounted) setState(() => _data = res);
    } catch (e) {
      if (mounted) showClinicToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final s = _data?['stats'] as Map<String, dynamic>? ?? {};
    final c = _data?['clinic'] as Map<String, dynamic>? ?? widget.clinic;
    final cards = [
      ['Total Services', '${s['totalServices'] ?? 0}', ClinicColors.teal700],
      ['Bookings Today', '${s['todayBookings'] ?? 0}', ClinicColors.cyan600],
      ['Pending Bookings', '${s['pendingBookings'] ?? 0}', ClinicColors.amber],
      ['Collected Payments', '₹${s['totalCollected'] ?? 0}', ClinicColors.emerald],
      ['Staff Members', '${s['totalStaff'] ?? 0}', ClinicColors.navy],
      ['Pending Payments', '₹${s['pendingPayments'] ?? 0}', ClinicColors.rose],
    ];
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 10,
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c['name']?.toString() ?? 'Clinic Dashboard', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              Text('Public page: /c/${c['slug'] ?? ''} • Status: ${c['subdomain_status'] ?? 'PENDING'}', style: const TextStyle(fontSize: 12.5, color: ClinicColors.muted)),
            ]),
            if (c['subdomain_status'] == 'ACTIVE')
              OutlinedButton.icon(
                onPressed: () => launchUrl(Uri.parse('${ClinicApiConfig.baseUrl}/c/${c['slug']}')),
                icon: const Icon(Icons.open_in_new_rounded, size: 16),
                label: const Text('Open Public Page'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (_, cons) {
          final cols = cons.maxWidth > 900 ? 3 : cons.maxWidth > 540 ? 2 : 1;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: 96,
            ),
            itemCount: cards.length,
            itemBuilder: (_, i) => Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(cards[i][0] as String, style: const TextStyle(fontSize: 12, color: ClinicColors.muted, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 4),
                    Text(cards[i][1] as String, style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: cards[i][2] as Color)),
                  ],
                ),
              ),
            ),
          );
        }),
      ],
    );
  }
}

// 2. SERVICES LISTING WITH PRICE
class ClinicServicesView extends StatefulWidget {
  const ClinicServicesView({super.key});
  @override
  State<ClinicServicesView> createState() => _ClinicServicesViewState();
}

class _ClinicServicesViewState extends State<ClinicServicesView> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ClinicApiClient.instance.get('/api/clinic/services');
      if (mounted) {
        setState(() => _items = (res['services'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList());
      }
    } catch (e) {
      if (mounted) showClinicToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openEditor({Map<String, dynamic>? item}) async {
    final nameCtrl = TextEditingController(text: item?['name']?.toString() ?? '');
    final catCtrl = TextEditingController(text: item?['category']?.toString() ?? 'Consultation');
    final priceCtrl = TextEditingController(text: item?['price']?.toString() ?? '300');
    final durCtrl = TextEditingController(text: item?['duration_mins']?.toString() ?? '20');
    final descCtrl = TextEditingController(text: item?['description']?.toString() ?? '');
    bool avail = item?['is_available'] != false;
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(item == null ? 'Add Service / Lab Test' : 'Edit Service'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Service / Test Name *')),
                const SizedBox(height: 10),
                TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'Category (e.g. Blood Test, Consultation)')),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Price (₹) *'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: durCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Duration (mins)'))),
                ]),
                const SizedBox(height: 10),
                TextField(controller: descCtrl, decoration: const InputDecoration(labelText: 'Description')),
                SwitchListTile(contentPadding: EdgeInsets.zero, title: const Text('Available on public page'), value: avail, onChanged: (v) => setLocal(() => avail = v)),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      try {
                        final body = {
                          'name': nameCtrl.text.trim(),
                          'category': catCtrl.text.trim(),
                          'price': double.tryParse(priceCtrl.text.trim()) ?? 0,
                          'duration_mins': int.tryParse(durCtrl.text.trim()) ?? 20,
                          'description': descCtrl.text.trim(),
                          'is_available': avail,
                        };
                        if (item == null) {
                          await ClinicApiClient.instance.post('/api/clinic/services', body);
                        } else {
                          await ClinicApiClient.instance.put('/api/clinic/services/${item['id']}', body);
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) showClinicToast(ctx, e.toString(), error: true);
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save'),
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
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
          const Text('Services & Price List', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ElevatedButton.icon(onPressed: () => _openEditor(), icon: const Icon(Icons.add_rounded, size: 17), label: const Text('Add Service')),
        ]),
        const SizedBox(height: 14),
        Card(
          child: _loading
              ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              : _items.isEmpty
                  ? const Padding(padding: EdgeInsets.all(28), child: Center(child: Text('No services added yet.')))
                  : Column(
                      children: _items.map((s) => ListTile(
                            title: Text('${s['name']} — ₹${s['price']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${s['category']} • ${s['duration_mins']} mins${s['is_available'] == false ? ' • Unavailable' : ''}'),
                            trailing: Wrap(children: [
                              IconButton(icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => _openEditor(item: s)),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: ClinicColors.rose),
                                onPressed: () async {
                                  await ClinicApiClient.instance.delete('/api/clinic/services/${s['id']}');
                                  _load();
                                },
                              ),
                            ]),
                          )).toList(),
                    ),
        ),
      ],
    );
  }
}

// 3. STAFF MANAGEMENT
class ClinicStaffView extends StatefulWidget {
  const ClinicStaffView({super.key});
  @override
  State<ClinicStaffView> createState() => _ClinicStaffViewState();
}

class _ClinicStaffViewState extends State<ClinicStaffView> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ClinicApiClient.instance.get('/api/clinic/staff');
      if (mounted) {
        setState(() => _items = (res['staff'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addStaff() async {
    final nameCtrl = TextEditingController();
    final roleCtrl = TextEditingController(text: 'Lab Technician');
    final qualCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final salCtrl = TextEditingController(text: '15000');
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Staff / Doctor'),
          content: SizedBox(
            width: 400,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Full Name *')),
              const SizedBox(height: 10),
              TextField(controller: roleCtrl, decoration: const InputDecoration(labelText: 'Role / Designation')),
              const SizedBox(height: 10),
              TextField(controller: qualCtrl, decoration: const InputDecoration(labelText: 'Qualification (e.g. MBBS, DMLT)')),
              const SizedBox(height: 10),
              TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Phone *')),
              const SizedBox(height: 10),
              TextField(controller: salCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Monthly Salary (₹)')),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      try {
                        await ClinicApiClient.instance.post('/api/clinic/staff', {
                          'name': nameCtrl.text.trim(),
                          'role_title': roleCtrl.text.trim(),
                          'qualification': qualCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'monthly_salary': double.tryParse(salCtrl.text.trim()) ?? 0,
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) showClinicToast(ctx, e.toString(), error: true);
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Staff'),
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
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
          const Text('Staff & Doctors Roster', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ElevatedButton.icon(onPressed: _addStaff, icon: const Icon(Icons.person_add_alt_1_rounded, size: 17), label: const Text('Add Staff')),
        ]),
        const SizedBox(height: 14),
        Card(
          child: _loading
              ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              : _items.isEmpty
                  ? const Padding(padding: EdgeInsets.all(28), child: Center(child: Text('No staff added yet.')))
                  : Column(
                      children: _items.map((s) => ListTile(
                            title: Text('${s['name']} (${s['role_title']})', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${s['phone']} • Salary: ₹${s['monthly_salary']}${s['qualification'] != null && s['qualification'].toString().isNotEmpty ? ' • ${s['qualification']}' : ''}'),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline_rounded, size: 18, color: ClinicColors.rose),
                              onPressed: () async {
                                await ClinicApiClient.instance.delete('/api/clinic/staff/${s['id']}');
                                _load();
                              },
                            ),
                          )).toList(),
                    ),
        ),
      ],
    );
  }
}

// 4. WEEKLY TIMINGS (Sunday to Saturday)
class ClinicTimingsView extends StatefulWidget {
  const ClinicTimingsView({super.key});
  @override
  State<ClinicTimingsView> createState() => _ClinicTimingsViewState();
}

class _ClinicTimingsViewState extends State<ClinicTimingsView> {
  bool _loading = true;
  bool _saving = false;
  List<Map<String, dynamic>> _days = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ClinicApiClient.instance.get('/api/clinic/timings');
      if (mounted) {
        setState(() => _days = (res['timings'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await ClinicApiClient.instance.put('/api/clinic/timings', {'timings': _days});
      if (mounted) showClinicToast(context, 'Sunday–Saturday timings saved & synced to public page!');
    } catch (e) {
      if (mounted) showClinicToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
          const Text('Weekly Timings (Sunday – Saturday)', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          ElevatedButton.icon(onPressed: _saving ? null : _save, icon: const Icon(Icons.save_outlined, size: 17), label: Text(_saving ? 'Saving...' : 'Save Timings')),
        ]),
        const SizedBox(height: 14),
        Card(
          child: _loading
              ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              : Column(
                  children: _days.map((d) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            SizedBox(
                              width: 150,
                              child: Row(children: [
                                Switch(
                                  value: d['is_open'] == true,
                                  onChanged: (v) => setState(() => d['is_open'] = v),
                                ),
                                Expanded(child: Text(d['day_name']?.toString() ?? '', style: const TextStyle(fontWeight: FontWeight.w700))),
                              ]),
                            ),
                            if (d['is_open'] == true) ...[
                              SizedBox(
                                width: 100,
                                child: TextFormField(
                                  initialValue: d['open_time']?.toString() ?? '09:00',
                                  decoration: const InputDecoration(labelText: 'Open', isDense: true),
                                  onChanged: (v) => d['open_time'] = v,
                                ),
                              ),
                              SizedBox(
                                width: 100,
                                child: TextFormField(
                                  initialValue: d['close_time']?.toString() ?? '20:00',
                                  decoration: const InputDecoration(labelText: 'Close', isDense: true),
                                  onChanged: (v) => d['close_time'] = v,
                                ),
                              ),
                            ] else
                              const ClinicBadge(label: 'CLOSED', color: ClinicColors.rose, bg: ClinicColors.roseSoft),
                          ],
                        ),
                      )).toList(),
                ),
        ),
      ],
    );
  }
}

// 5. ONLINE BOOKINGS FROM SUBDOMAIN
class ClinicBookingsView extends StatefulWidget {
  const ClinicBookingsView({super.key});
  @override
  State<ClinicBookingsView> createState() => _ClinicBookingsViewState();
}

class _ClinicBookingsViewState extends State<ClinicBookingsView> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ClinicApiClient.instance.get('/api/clinic/bookings');
      if (mounted) {
        setState(() => _items = (res['bookings'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _setStatus(String id, String status) async {
    await ClinicApiClient.instance.patch('/api/clinic/bookings/$id/status', {'status': status});
    _load();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Online Bookings (from Subdomain)', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Card(
          child: _loading
              ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              : _items.isEmpty
                  ? const Padding(padding: EdgeInsets.all(28), child: Center(child: Text('No online bookings received yet.')))
                  : Column(
                      children: _items.map((b) => ListTile(
                            title: Text('${b['booking_no']} • ${b['patient_name']} (${b['patient_phone']})', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${b['service_name_snapshot']} • ₹${b['service_price_snapshot']} • ${b['booking_date']} ${b['booking_slot'] ?? ''}'),
                            trailing: DropdownButton<String>(
                              value: b['status']?.toString() ?? 'PENDING',
                              underline: const SizedBox(),
                              items: const [
                                DropdownMenuItem(value: 'PENDING', child: Text('PENDING')),
                                DropdownMenuItem(value: 'CONFIRMED', child: Text('CONFIRMED')),
                                DropdownMenuItem(value: 'COMPLETED', child: Text('COMPLETED')),
                                DropdownMenuItem(value: 'CANCELLED', child: Text('CANCELLED')),
                              ],
                              onChanged: (v) {
                                if (v != null) _setStatus(b['id'].toString(), v);
                              },
                            ),
                          )).toList(),
                    ),
        ),
      ],
    );
  }
}

// 6. MANUAL PAYMENT RECORDS (Add & Edit)
class ClinicPaymentsView extends StatefulWidget {
  const ClinicPaymentsView({super.key});
  @override
  State<ClinicPaymentsView> createState() => _ClinicPaymentsViewState();
}

class _ClinicPaymentsViewState extends State<ClinicPaymentsView> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ClinicApiClient.instance.get('/api/clinic/payments');
      if (mounted) {
        setState(() => _items = (res['payments'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList());
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openPaymentEditor({Map<String, dynamic>? item}) async {
    final patCtrl = TextEditingController(text: item?['patient_name']?.toString() ?? '');
    final svcCtrl = TextEditingController(text: item?['service_name']?.toString() ?? '');
    final amtCtrl = TextEditingController(text: item?['amount']?.toString() ?? '300');
    final dateCtrl = TextEditingController(text: item?['payment_date']?.toString() ?? DateFormat('yyyy-MM-dd').format(DateTime.now()));
    final refCtrl = TextEditingController(text: item?['reference_no']?.toString() ?? '');
    String mode = item?['payment_mode']?.toString() ?? 'UPI';
    String status = item?['status']?.toString() ?? 'PAID';
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(item == null ? 'Add Payment Record' : 'Edit Payment Record'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: patCtrl, decoration: const InputDecoration(labelText: 'Patient Name *')),
                const SizedBox(height: 10),
                TextField(controller: svcCtrl, decoration: const InputDecoration(labelText: 'Service / Test Name')),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: TextField(controller: amtCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹) *'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: dateCtrl, decoration: const InputDecoration(labelText: 'Date (YYYY-MM-DD)'))),
                ]),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: mode,
                      decoration: const InputDecoration(labelText: 'Mode'),
                      items: const [
                        DropdownMenuItem(value: 'CASH', child: Text('CASH')),
                        DropdownMenuItem(value: 'UPI', child: Text('UPI')),
                        DropdownMenuItem(value: 'CARD', child: Text('CARD')),
                        DropdownMenuItem(value: 'BANK_TRANSFER', child: Text('BANK')),
                      ],
                      onChanged: (v) { if (v != null) setLocal(() => mode = v); },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: status,
                      decoration: const InputDecoration(labelText: 'Status'),
                      items: const [
                        DropdownMenuItem(value: 'PAID', child: Text('PAID')),
                        DropdownMenuItem(value: 'PENDING', child: Text('PENDING')),
                        DropdownMenuItem(value: 'REFUNDED', child: Text('REFUNDED')),
                      ],
                      onChanged: (v) { if (v != null) setLocal(() => status = v); },
                    ),
                  ),
                ]),
                const SizedBox(height: 10),
                TextField(controller: refCtrl, decoration: const InputDecoration(labelText: 'Reference No. (Optional)')),
              ]),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      try {
                        final body = {
                          'patient_name': patCtrl.text.trim(),
                          'service_name': svcCtrl.text.trim(),
                          'amount': double.tryParse(amtCtrl.text.trim()) ?? 0,
                          'payment_date': dateCtrl.text.trim(),
                          'payment_mode': mode,
                          'status': status,
                          'reference_no': refCtrl.text.trim(),
                        };
                        if (item == null) {
                          await ClinicApiClient.instance.post('/api/clinic/payments', body);
                        } else {
                          await ClinicApiClient.instance.put('/api/clinic/payments/${item['id']}', body);
                        }
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) showClinicToast(ctx, e.toString(), error: true);
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Payment'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final totalPaid = _items.where((p) => p['status'] == 'PAID').fold<double>(0, (s, p) => s + ((p['amount'] as num?)?.toDouble() ?? 0));
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Manual Payment Records', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text('Total Collected: ₹${totalPaid.toStringAsFixed(2)}', style: const TextStyle(fontSize: 13, color: ClinicColors.emerald, fontWeight: FontWeight.w700)),
          ]),
          ElevatedButton.icon(onPressed: () => _openPaymentEditor(), icon: const Icon(Icons.add_rounded, size: 17), label: const Text('Add Payment')),
        ]),
        const SizedBox(height: 14),
        Card(
          child: _loading
              ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
              : _items.isEmpty
                  ? const Padding(padding: EdgeInsets.all(28), child: Center(child: Text('No payment records added yet.')))
                  : Column(
                      children: _items.map((p) => ListTile(
                            title: Text('${p['patient_name']} — ₹${p['amount']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${p['service_name'] ?? ''} • ${p['payment_mode']} • ${p['payment_date']}'),
                            trailing: Wrap(spacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                              ClinicBadge(
                                label: p['status']?.toString() ?? 'PAID',
                                color: p['status'] == 'PAID' ? ClinicColors.emerald : ClinicColors.amber,
                                bg: p['status'] == 'PAID' ? ClinicColors.emeraldSoft : ClinicColors.amberSoft,
                              ),
                              IconButton(icon: const Icon(Icons.edit_outlined, size: 18), onPressed: () => _openPaymentEditor(item: p)),
                            ]),
                          )).toList(),
                    ),
        ),
      ],
    );
  }
}

// 7. PROFILE & WHATSAPP CONNECT
class ClinicProfileView extends StatefulWidget {
  const ClinicProfileView({super.key, required this.onUpdated});
  final void Function(Map<String, dynamic> clinic, Map<String, dynamic>? access) onUpdated;

  @override
  State<ClinicProfileView> createState() => _ClinicProfileViewState();
}

class _ClinicProfileViewState extends State<ClinicProfileView> {
  bool _loading = true;
  bool _saving = false;
  Map<String, dynamic>? _access;
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _regCtrl = TextEditingController();
  final _addrCtrl = TextEditingController();
  final _waCtrl = TextEditingController();
  final _waMsgCtrl = TextEditingController();
  final _aboutCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await ClinicApiClient.instance.get('/api/clinic/profile');
      final c = res['clinic'] as Map<String, dynamic>;
      _access = res['access'] as Map<String, dynamic>?;
      _nameCtrl.text = c['name']?.toString() ?? '';
      _emailCtrl.text = c['email']?.toString() ?? '';
      _regCtrl.text = c['registration_no']?.toString() ?? '';
      _addrCtrl.text = c['address']?.toString() ?? '';
      _waCtrl.text = c['whatsapp_number']?.toString() ?? '';
      _waMsgCtrl.text = c['whatsapp_message']?.toString() ?? '';
      _aboutCtrl.text = c['about']?.toString() ?? '';
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      final res = await ClinicApiClient.instance.put('/api/clinic/profile', {
        'name': _nameCtrl.text.trim(),
        'email': _emailCtrl.text.trim(),
        'registration_no': _regCtrl.text.trim(),
        'address': _addrCtrl.text.trim(),
        'whatsapp_number': _waCtrl.text.trim(),
        'whatsapp_message': _waMsgCtrl.text.trim(),
        'about': _aboutCtrl.text.trim(),
      });
      widget.onUpdated(res['clinic'] as Map<String, dynamic>, res['access'] as Map<String, dynamic>?);
      if (mounted) showClinicToast(context, 'Clinic profile & WhatsApp settings saved!');
    } catch (e) {
      if (mounted) showClinicToast(context, e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    final canWa = (_access?['enabledFeatures'] as List<dynamic>? ?? []).contains('whatsapp_button');
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Clinic / Lab Profile & WhatsApp', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    TextField(controller: _nameCtrl, decoration: const InputDecoration(labelText: 'Clinic / Lab Name *')),
                    const SizedBox(height: 12),
                    TextField(controller: _emailCtrl, decoration: const InputDecoration(labelText: 'Email *')),
                    const SizedBox(height: 12),
                    TextField(controller: _regCtrl, decoration: const InputDecoration(labelText: 'Registration / Lab Licence No.')),
                    const SizedBox(height: 12),
                    TextField(controller: _addrCtrl, decoration: const InputDecoration(labelText: 'Full Address')),
                    const SizedBox(height: 12),
                    TextField(controller: _aboutCtrl, maxLines: 2, decoration: const InputDecoration(labelText: 'About Clinic / Lab')),
                    if (canWa) ...[
                      const SizedBox(height: 16),
                      TextField(controller: _waCtrl, decoration: const InputDecoration(labelText: 'Public Subdomain WhatsApp Number (e.g. 919829011223)')),
                      const SizedBox(height: 10),
                      TextField(controller: _waMsgCtrl, decoration: const InputDecoration(labelText: 'Default WhatsApp Greeting Message')),
                    ],
                    const SizedBox(height: 18),
                    ElevatedButton(onPressed: _saving ? null : _save, child: Text(_saving ? 'Saving...' : 'Save Profile')),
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
