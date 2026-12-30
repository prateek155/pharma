import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/clinic_api_client.dart';
import '../core/clinic_debounce.dart';
import '../core/clinic_theme.dart';
import 'clinic_charts.dart';

// 1. DASHBOARD (PharmaHub-matched KPI Grid + Service Distribution Donut + Recent Cards)
class ClinicDashboardView extends StatefulWidget {
  const ClinicDashboardView({
    super.key,
    required this.clinic,
    this.onNavigate,
  });
  final Map<String, dynamic> clinic;
  final ValueChanged<int>? onNavigate;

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
    if (_loading) return const ClinicSkeletonDashboard();
    final s = _data?['stats'] as Map<String, dynamic>? ?? {};
    final c = _data?['clinic'] as Map<String, dynamic>? ?? widget.clinic;
    final dist = (_data?['serviceDistribution'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final recentBookings = (_data?['recentBookings'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final recentPayments = (_data?['recentPayments'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();

    final slug = c['slug']?.toString() ?? '';
    final isLive = c['subdomain_status'] == 'ACTIVE';

    final kpis = [
      _KpiData('Total Services', '${s['totalServices'] ?? 0}', '${s['availableServices'] ?? 0} available live', Icons.medical_services_outlined, ClinicColors.teal700, ClinicColors.teal50),
      _KpiData('Bookings Today', '${s['todayBookings'] ?? 0}', '${s['totalBookings'] ?? 0} total bookings', Icons.event_available_rounded, ClinicColors.cyan600, const Color(0xFFECFEFF)),
      _KpiData('Pending Bookings', '${s['pendingBookings'] ?? 0}', 'Awaiting confirmation', Icons.pending_actions_rounded, ClinicColors.amber, ClinicColors.amberSoft),
      _KpiData('Collected Revenue', '₹${s['totalCollected'] ?? 0}', 'Manual payment ledger', Icons.payments_outlined, ClinicColors.emerald, ClinicColors.emeraldSoft),
      _KpiData('Pending Payments', '₹${s['pendingPayments'] ?? 0}', 'Follow up with patients', Icons.account_balance_wallet_outlined, ClinicColors.rose, ClinicColors.roseSoft),
      _KpiData('Staff & Doctors', '${s['totalStaff'] ?? 0}', 'Active roster members', Icons.groups_outlined, const Color(0xFF4338CA), const Color(0xFFEEF2FF)),
    ];

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          // Header Banner
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              gradient: ClinicColors.brandGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(color: Color(0x280F766E), blurRadius: 18, offset: Offset(0, 6)),
              ],
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 14,
              runSpacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            '${c['entity_type'] ?? 'CLINIC'} • ${isLive ? 'SUBDOMAIN LIVE' : (c['subdomain_status'] ?? 'PENDING')}',
                            style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      c['name']?.toString() ?? 'ClinicHub Dashboard',
                      style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: -0.3),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Public booking link: /c/$slug',
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (isLive)
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: Colors.white, foregroundColor: ClinicColors.teal900),
                        onPressed: () => launchUrl(Uri.parse('${ClinicApiConfig.baseUrl}/c/$slug')),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('Open Public Page'),
                      ),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.white,
                        side: BorderSide(color: Colors.white.withValues(alpha: 0.45)),
                      ),
                      onPressed: () => widget.onNavigate?.call(1),
                      icon: const Icon(Icons.upload_file_rounded, size: 16),
                      label: const Text('Bulk Import Services'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 6 Modern KPI Cards
          LayoutBuilder(builder: (_, cons) {
            final cols = cons.maxWidth > 980
                ? 3
                : cons.maxWidth > 540
                    ? 2
                    : 2;
            final compact = cons.maxWidth <= 540;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: compact ? 10 : 14,
                mainAxisSpacing: compact ? 10 : 14,
                mainAxisExtent: compact ? 114 : 112,
              ),
              itemCount: kpis.length,
              itemBuilder: (_, i) {
                final k = kpis[i];
                return Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: ClinicColors.border),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Container(height: 3, color: k.color),
                      Expanded(
                        child: Padding(
                          padding: EdgeInsets.all(compact ? 12 : 16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Expanded(
                                    child: Text(
                                      k.label,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: compact ? 11 : 12,
                                        color: ClinicColors.muted,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.all(6),
                                    decoration: BoxDecoration(
                                      color: k.bg,
                                      borderRadius: BorderRadius.circular(9),
                                    ),
                                    child: Icon(k.icon, size: 16, color: k.color),
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    k.value,
                                    style: TextStyle(
                                      fontSize: compact ? 20 : 24,
                                      fontWeight: FontWeight.w900,
                                      color: ClinicColors.navy,
                                      height: 1.05,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    k.sub,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: compact ? 10 : 11, color: ClinicColors.muted),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          }),
          const SizedBox(height: 18),

          // Service Distribution Donut Circle + Recent Bookings / Payments
          LayoutBuilder(builder: (_, cons) {
            final donutCard = Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Service Distribution',
                              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: ClinicColors.navy),
                            ),
                            Text(
                              'Consultations, lab tests & diagnostics by category',
                              style: TextStyle(fontSize: 12, color: ClinicColors.muted),
                            ),
                          ],
                        ),
                        TextButton(
                          onPressed: () => widget.onNavigate?.call(1),
                          child: const Text('Manage'),
                        ),
                      ],
                    ),
                    const Divider(height: 22),
                    ServiceDistributionDonut(
                      distribution: dist,
                      totalServices: (s['totalServices'] as num?)?.toInt() ?? 0,
                    ),
                  ],
                ),
              ),
            );

            final bookingsCard = Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent Online Bookings',
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: ClinicColors.navy),
                        ),
                        TextButton(
                          onPressed: () => widget.onNavigate?.call(3),
                          child: const Text('View all'),
                        ),
                      ],
                    ),
                    const Divider(height: 14),
                    SizedBox(
                      height: 220,
                      child: recentBookings.isEmpty
                          ? const Center(
                              child: Text('No bookings received yet.', style: TextStyle(fontSize: 12.5, color: ClinicColors.muted)),
                            )
                          : ScrollConfiguration(
                              behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                              child: ListView.separated(
                                itemCount: recentBookings.length,
                                separatorBuilder: (_, __) => const Divider(height: 1),
                                itemBuilder: (_, i) {
                                  final b = recentBookings[i];
                                  return ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    title: Text('${b['patient_name']} • ${b['service_name_snapshot']}',
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                                    subtitle: Text('${b['booking_date']} • ${b['patient_phone']}', style: const TextStyle(fontSize: 11)),
                                    trailing: ClinicBadge(
                                      label: b['status']?.toString() ?? 'PENDING',
                                      color: b['status'] == 'COMPLETED'
                                          ? ClinicColors.emerald
                                          : b['status'] == 'CANCELLED'
                                              ? ClinicColors.rose
                                              : ClinicColors.amber,
                                      bg: b['status'] == 'COMPLETED'
                                          ? ClinicColors.emeraldSoft
                                          : b['status'] == 'CANCELLED'
                                              ? ClinicColors.roseSoft
                                              : ClinicColors.amberSoft,
                                    ),
                                  );
                                },
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            );

            if (cons.maxWidth >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 6, child: donutCard),
                  const SizedBox(width: 16),
                  Expanded(flex: 5, child: bookingsCard),
                ],
              );
            }
            return Column(
              children: [
                donutCard,
                const SizedBox(height: 16),
                bookingsCard,
              ],
            );
          }),

          const SizedBox(height: 16),
          // Recent Manual Payments Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Recent Payment Records',
                        style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: ClinicColors.navy),
                      ),
                      TextButton(
                        onPressed: () => widget.onNavigate?.call(5),
                        child: const Text('Open ledger'),
                      ),
                    ],
                  ),
                  const Divider(height: 14),
                  if (recentPayments.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Center(
                        child: Text('No manual payment entries recorded yet.', style: TextStyle(fontSize: 12.5, color: ClinicColors.muted)),
                      ),
                    )
                  else
                    ...recentPayments.map((p) => ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            radius: 17,
                            backgroundColor: p['status'] == 'PAID' ? ClinicColors.emeraldSoft : ClinicColors.amberSoft,
                            child: Icon(
                              Icons.currency_rupee_rounded,
                              size: 16,
                              color: p['status'] == 'PAID' ? ClinicColors.emerald : ClinicColors.amber,
                            ),
                          ),
                          title: Text('${p['patient_name']} — ₹${p['amount']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                          subtitle: Text('${p['service_name'] ?? 'Service'} • ${p['payment_mode']} • ${p['payment_date']}', style: const TextStyle(fontSize: 11)),
                          trailing: ClinicBadge(
                            label: p['status']?.toString() ?? 'PAID',
                            color: p['status'] == 'PAID' ? ClinicColors.emerald : ClinicColors.amber,
                            bg: p['status'] == 'PAID' ? ClinicColors.emeraldSoft : ClinicColors.amberSoft,
                          ),
                        )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KpiData {
  const _KpiData(this.label, this.value, this.sub, this.icon, this.color, this.bg);
  final String label;
  final String value;
  final String sub;
  final IconData icon;
  final Color color;
  final Color bg;
}

// 2. SERVICES LISTING WITH PRICE + BULK CSV IMPORT + DEBOUNCED SEARCH
class ClinicServicesView extends StatefulWidget {
  const ClinicServicesView({super.key});
  @override
  State<ClinicServicesView> createState() => _ClinicServicesViewState();
}

class _ClinicServicesViewState extends State<ClinicServicesView> {
  bool _loading = true;
  List<Map<String, dynamic>> _items = [];
  String _selectedCat = 'All';
  String _query = '';
  final _searchCtrl = TextEditingController();
  final _debouncer = ClinicDebouncer(delay: const Duration(milliseconds: 220));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debouncer.dispose();
    _searchCtrl.dispose();
    super.dispose();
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

  List<String> get _categories {
    final cats = <String>{'All'};
    for (final s in _items) {
      final c = s['category']?.toString().trim() ?? '';
      if (c.isNotEmpty) cats.add(c);
    }
    return cats.toList();
  }

  List<Map<String, dynamic>> get _filtered {
    final q = _query.trim().toLowerCase();
    return _items.where((s) {
      if (_selectedCat != 'All' && (s['category']?.toString() ?? '') != _selectedCat) {
        return false;
      }
      if (q.isNotEmpty) {
        final hit = [s['name'], s['category'], s['description']]
            .where((e) => e != null)
            .any((e) => e.toString().toLowerCase().contains(q));
        if (!hit) return false;
      }
      return true;
    }).toList();
  }

  Future<void> _openBulkImportDialog() async {
    final csvCtrl = TextEditingController();
    bool importing = false;
    int previewCount = 0;

    List<Map<String, dynamic>> parseRows(String raw) {
      final lines = raw
          .split('\n')
          .map((l) => l.trim())
          .where((l) => l.isNotEmpty)
          .toList();
      final out = <Map<String, dynamic>>[];
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i];
        if (i == 0 && line.toLowerCase().startsWith('name')) continue;
        final parts = line.split(',').map((p) => p.trim()).toList();
        if (parts.isEmpty || parts[0].length < 2) continue;
        out.add({
          'name': parts[0],
          'category': parts.length > 1 && parts[1].isNotEmpty ? parts[1] : 'Consultation',
          'price': parts.length > 2 ? (double.tryParse(parts[2]) ?? 0) : 0,
          'duration_mins': parts.length > 3 ? (int.tryParse(parts[3]) ?? 20) : 20,
          'description': parts.length > 4 ? parts[4] : '',
          'is_available': true,
        });
      }
      return out;
    }

    const sampleCsv =
        'Name, Category, Price, DurationMins, Description\n'
        'Complete Blood Count (CBC), Blood Test, 350, 15, Routine hemogram panel\n'
        'Lipid Profile, Pathology, 550, 15, Cholesterol & triglycerides\n'
        'HbA1c Diabetes Test, Pathology, 480, 10, 3-month average sugar\n'
        'Chest X-Ray PA View, Radiology, 450, 20, Digital X-ray film\n'
        'ECG (12 Lead), Cardiology, 300, 15, Resting heart rhythm test\n'
        'General Physician Consultation, Consultation, 300, 20, OPD doctor checkup';

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.upload_file_rounded, color: ClinicColors.teal700, size: 22),
              SizedBox(width: 8),
              Text('Bulk Import Services & Tests (CSV)'),
            ],
          ),
          content: SizedBox(
            width: 560,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Format: Name, Category, Price, DurationMins, Description (one service per line)',
                    style: TextStyle(fontSize: 12, color: ClinicColors.muted),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      ClinicBadge(
                        label: '$previewCount valid row(s) detected',
                        color: previewCount > 0 ? ClinicColors.emerald : ClinicColors.muted,
                        bg: previewCount > 0 ? ClinicColors.emeraldSoft : ClinicColors.canvas,
                      ),
                      TextButton.icon(
                        onPressed: () {
                          csvCtrl.text = sampleCsv;
                          setLocal(() => previewCount = parseRows(sampleCsv).length);
                        },
                        icon: const Icon(Icons.auto_fix_high_rounded, size: 15),
                        label: const Text('Load Sample CSV'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: csvCtrl,
                    maxLines: 9,
                    style: const TextStyle(fontSize: 12, fontFamily: 'monospace'),
                    decoration: const InputDecoration(
                      hintText: 'Paste CSV rows here or tap "Load Sample CSV"...',
                    ),
                    onChanged: (v) => setLocal(() => previewCount = parseRows(v).length),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: importing ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: importing
                  ? null
                  : () async {
                      final rows = parseRows(csvCtrl.text);
                      if (rows.isEmpty) {
                        showClinicToast(ctx, 'Paste at least one valid CSV row.', error: true);
                        return;
                      }
                      setLocal(() => importing = true);
                      try {
                        final res = await ClinicApiClient.instance.post(
                          '/api/clinic/services/bulk-import',
                          {'services': rows},
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        if (mounted) {
                          showClinicToast(
                            context,
                            'Imported ${res['importedCount']} service(s)${(res['failedCount'] ?? 0) > 0 ? ' (${res['failedCount']} skipped)' : ''}!',
                          );
                        }
                      } catch (e) {
                        setLocal(() => importing = false);
                        if (ctx.mounted) showClinicToast(ctx, e.toString(), error: true);
                      }
                    },
              icon: importing
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.cloud_upload_outlined, size: 17),
              label: Text(importing ? 'Importing...' : 'Import Now'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _load();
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
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(item == null ? 'Add Service / Lab Test' : 'Edit Service'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Service / Test Name *')),
                const SizedBox(height: 10),
                TextField(controller: catCtrl, decoration: const InputDecoration(labelText: 'Category (Consultation, Blood Test, Pathology, Radiology)')),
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
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (nameCtrl.text.trim().length < 2) {
                        showClinicToast(ctx, 'Service name is required.', error: true);
                        return;
                      }
                      setLocal(() => saving = true);
                      try {
                        final body = {
                          'name': nameCtrl.text.trim(),
                          'category': catCtrl.text.trim().isEmpty ? 'Consultation' : catCtrl.text.trim(),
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
              icon: saving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(saving ? 'Saving...' : 'Save Service'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final list = _filtered;
    final cats = _categories;

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Services & Price List', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
              Text('${_items.length} total services & diagnostic tests synced to public subdomain', style: const TextStyle(fontSize: 12.5, color: ClinicColors.muted)),
            ]),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _openBulkImportDialog,
                  icon: const Icon(Icons.upload_file_rounded, size: 17),
                  label: const Text('Bulk Import CSV'),
                ),
                ElevatedButton.icon(
                  onPressed: () => _openEditor(),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Add Service'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 280,
                      height: 42,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (v) => _debouncer.run(() {
                          if (mounted) setState(() => _query = v);
                        }),
                        decoration: const InputDecoration(
                          hintText: 'Search service, test or category...',
                          prefixIcon: Icon(Icons.search_rounded, size: 18),
                          contentPadding: EdgeInsets.symmetric(horizontal: 14),
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: cats.map((cat) {
                        final active = _selectedCat == cat;
                        return ChoiceChip(
                          label: Text(cat),
                          selected: active,
                          onSelected: (_) => setState(() => _selectedCat = cat),
                        );
                      }).toList(),
                    ),
                  ],
                ),
                const Divider(height: 22),
                if (_loading)
                  const Column(
                    children: [
                      ClinicSkeletonBox(height: 54),
                      SizedBox(height: 8),
                      ClinicSkeletonBox(height: 54),
                      SizedBox(height: 8),
                      ClinicSkeletonBox(height: 54),
                    ],
                  )
                else if (list.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 34),
                    child: Column(
                      children: [
                        const Icon(Icons.biotech_outlined, size: 42, color: ClinicColors.muted),
                        const SizedBox(height: 8),
                        const Text('No services or lab tests found.', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 10),
                        OutlinedButton.icon(
                          onPressed: _openBulkImportDialog,
                          icon: const Icon(Icons.upload_file_rounded, size: 16),
                          label: const Text('Quick Bulk Import Sample Tests'),
                        ),
                      ],
                    ),
                  )
                else
                  LayoutBuilder(builder: (_, c) {
                    final cols = c.maxWidth > 900 ? 3 : c.maxWidth > 580 ? 2 : 1;
                    return GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 12,
                        mainAxisSpacing: 12,
                        mainAxisExtent: 138,
                      ),
                      itemCount: list.length,
                      itemBuilder: (_, i) {
                        final s = list[i];
                        final avail = s['is_available'] != false;
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: ClinicColors.canvas,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: ClinicColors.border),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  ClinicBadge(label: s['category']?.toString() ?? 'Service'),
                                  ClinicBadge(
                                    label: avail ? 'Active' : 'Hidden',
                                    color: avail ? ClinicColors.emerald : ClinicColors.rose,
                                    bg: avail ? ClinicColors.emeraldSoft : ClinicColors.roseSoft,
                                  ),
                                ],
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s['name'].toString(),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                                  ),
                                  Text(
                                    '${s['duration_mins'] ?? 20} mins${(s['description']?.toString() ?? '').isNotEmpty ? ' • ${s['description']}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: ClinicColors.muted),
                                  ),
                                ],
                              ),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    '₹${s['price']}',
                                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900, color: ClinicColors.teal900),
                                  ),
                                  Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.edit_outlined, size: 17, color: ClinicColors.teal700),
                                        onPressed: () => _openEditor(item: s),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(Icons.delete_outline_rounded, size: 17, color: ClinicColors.rose),
                                        onPressed: () async {
                                          await ClinicApiClient.instance.delete('/api/clinic/services/${s['id']}');
                                          _load();
                                        },
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    );
                  }),
              ],
            ),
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
      barrierDismissible: false,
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
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton.icon(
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
              icon: saving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(saving ? 'Saving...' : 'Save Staff'),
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
              ? const Padding(padding: EdgeInsets.all(20), child: ClinicSkeletonBox(height: 140))
              : _items.isEmpty
                  ? const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No staff members added yet.')))
                  : Column(
                      children: _items.map((s) => ListTile(
                            leading: CircleAvatar(
                              backgroundColor: ClinicColors.teal50,
                              child: Text(
                                (s['name']?.toString() ?? 'S').substring(0, 1).toUpperCase(),
                                style: const TextStyle(fontWeight: FontWeight.w800, color: ClinicColors.teal700),
                              ),
                            ),
                            title: Text('${s['name']} (${s['role_title']})', style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: Text('${s['phone']} • Salary: ₹${s['monthly_salary']}${(s['qualification']?.toString() ?? '').isNotEmpty ? ' • ${s['qualification']}' : ''}'),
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
          ElevatedButton.icon(
            onPressed: _saving ? null : _save,
            icon: _saving
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.save_outlined, size: 17),
            label: Text(_saving ? 'Saving...' : 'Save Timings'),
          ),
        ]),
        const SizedBox(height: 14),
        Card(
          child: _loading
              ? const Padding(padding: EdgeInsets.all(20), child: ClinicSkeletonBox(height: 220))
              : Column(
                  children: _days.map((d) => Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        child: Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            SizedBox(
                              width: 160,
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
  String _statusFilter = 'ALL';
  String _query = '';
  final _debouncer = ClinicDebouncer(delay: const Duration(milliseconds: 220));

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debouncer.dispose();
    super.dispose();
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
    final filtered = _items.where((b) {
      if (_statusFilter != 'ALL' && b['status'] != _statusFilter) return false;
      final q = _query.trim().toLowerCase();
      if (q.isNotEmpty) {
        return [b['patient_name'], b['patient_phone'], b['booking_no'], b['service_name_snapshot']]
            .where((e) => e != null)
            .any((e) => e.toString().toLowerCase().contains(q));
      }
      return true;
    }).toList();

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Online Bookings (from Subdomain)', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 260,
                      height: 40,
                      child: TextField(
                        onChanged: (v) => _debouncer.run(() {
                          if (mounted) setState(() => _query = v);
                        }),
                        decoration: const InputDecoration(
                          hintText: 'Search patient, phone, ref...',
                          prefixIcon: Icon(Icons.search_rounded, size: 18),
                          contentPadding: EdgeInsets.symmetric(horizontal: 12),
                        ),
                      ),
                    ),
                    ...['ALL', 'PENDING', 'CONFIRMED', 'COMPLETED', 'CANCELLED'].map((st) => ChoiceChip(
                          label: Text(st),
                          selected: _statusFilter == st,
                          onSelected: (_) => setState(() => _statusFilter = st),
                        )),
                  ],
                ),
                const Divider(height: 20),
                if (_loading)
                  const ClinicSkeletonBox(height: 140)
                else if (filtered.isEmpty)
                  const Padding(padding: EdgeInsets.all(28), child: Center(child: Text('No matching bookings.')))
                else
                  ...filtered.map((b) => ListTile(
                        contentPadding: EdgeInsets.zero,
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
                      )),
              ],
            ),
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
      barrierDismissible: false,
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
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton.icon(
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
              icon: saving
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(saving ? 'Saving...' : 'Save Payment'),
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
    final totalPending = _items.where((p) => p['status'] == 'PENDING').fold<double>(0, (s, p) => s + ((p['amount'] as num?)?.toDouble() ?? 0));

    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Wrap(alignment: WrapAlignment.spaceBetween, spacing: 10, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Manual Payment Records', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text(
              'Collected: ₹${totalPaid.toStringAsFixed(0)}  •  Pending: ₹${totalPending.toStringAsFixed(0)}',
              style: const TextStyle(fontSize: 13, color: ClinicColors.teal700, fontWeight: FontWeight.w700),
            ),
          ]),
          ElevatedButton.icon(onPressed: () => _openPaymentEditor(), icon: const Icon(Icons.add_rounded, size: 17), label: const Text('Add Payment')),
        ]),
        const SizedBox(height: 14),
        Card(
          child: _loading
              ? const Padding(padding: EdgeInsets.all(20), child: ClinicSkeletonBox(height: 160))
              : _items.isEmpty
                  ? const Padding(padding: EdgeInsets.all(32), child: Center(child: Text('No payment records added yet.')))
                  : Column(
                      children: _items.map((p) => ListTile(
                            leading: CircleAvatar(
                              backgroundColor: p['status'] == 'PAID' ? ClinicColors.emeraldSoft : ClinicColors.amberSoft,
                              child: Icon(Icons.currency_rupee_rounded, size: 18, color: p['status'] == 'PAID' ? ClinicColors.emerald : ClinicColors.amber),
                            ),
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
    if (_loading) {
      return const Padding(padding: EdgeInsets.all(20), child: ClinicSkeletonBox(height: 360));
    }
    final canWa = (_access?['enabledFeatures'] as List<dynamic>? ?? []).contains('whatsapp_button');
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 740),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text('Clinic / Lab Profile & WhatsApp Connect', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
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
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF0FDF4),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0xFFBBF7D0)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('Public Subdomain WhatsApp Button', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: Color(0xFF14532D))),
                            const SizedBox(height: 8),
                            TextField(controller: _waCtrl, decoration: const InputDecoration(labelText: 'WhatsApp Number (e.g. 919829011223)')),
                            const SizedBox(height: 10),
                            TextField(controller: _waMsgCtrl, decoration: const InputDecoration(labelText: 'Default Greeting Message')),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    ElevatedButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.check_rounded, size: 17),
                      label: Text(_saving ? 'Saving...' : 'Save Profile'),
                    ),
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
