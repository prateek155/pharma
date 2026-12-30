import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class ClinicsAdminView extends StatefulWidget {
  const ClinicsAdminView({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  State<ClinicsAdminView> createState() => _ClinicsAdminViewState();
}

class _ClinicsAdminViewState extends State<ClinicsAdminView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loading = true;
  List<Map<String, dynamic>> _clinics = [];
  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _features = [];
  List<Map<String, dynamic>> _inquiries = [];
  List<Map<String, dynamic>> _subs = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this, initialIndex: widget.initialTab);
    _loadAll();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() => _loading = true);
    try {
      final results = await Future.wait([
        AdminApiClient.instance.get('/api/super-admin/clinic/clinics'),
        AdminApiClient.instance.get('/api/super-admin/clinic/plans'),
        AdminApiClient.instance.get('/api/super-admin/clinic/inquiries'),
        AdminApiClient.instance.get('/api/super-admin/clinic/subscriptions'),
      ]);
      if (!mounted) return;
      setState(() {
        _clinics = _asMapList(results[0]['clinics']);
        _plans = _asMapList(results[1]['plans']);
        _features = _asMapList(results[1]['featureRegistry']);
        _inquiries = _asMapList(results[2]['inquiries']);
        _subs = _asMapList(results[3]['subscriptions']);
      });
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  List<Map<String, dynamic>> _asMapList(dynamic raw) =>
      (raw as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  Future<void> _openAddClinicDialog() async {
    final nameCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final stateCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final slugCtrl = TextEditingController();
    String entityType = 'CLINIC';
    String planCode = _plans.isNotEmpty ? _plans.first['code'].toString() : 'clinic_basic';
    DateTime expiry = DateTime.now().add(const Duration(days: 30));
    bool saving = false;

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add New Clinic / Medical Lab'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TwDropdown<String>(
                    label: 'Type',
                    value: entityType,
                    items: const [
                      DropdownMenuItem(value: 'CLINIC', child: Text('Clinic')),
                      DropdownMenuItem(value: 'LAB', child: Text('Medical Lab')),
                      DropdownMenuItem(value: 'BOTH', child: Text('Clinic & Lab')),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => entityType = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Clinic / Lab Name *')),
                  const SizedBox(height: 10),
                  TextField(controller: ownerCtrl, decoration: const InputDecoration(labelText: 'Owner / Doctor Name *')),
                  const SizedBox(height: 10),
                  TextField(controller: phoneCtrl, decoration: const InputDecoration(labelText: 'Contact Number *')),
                  const SizedBox(height: 10),
                  Row(children: [
                    Expanded(child: TextField(controller: cityCtrl, decoration: const InputDecoration(labelText: 'City *'))),
                    const SizedBox(width: 10),
                    Expanded(child: TextField(controller: stateCtrl, decoration: const InputDecoration(labelText: 'State *'))),
                  ]),
                  const SizedBox(height: 10),
                  TextField(controller: emailCtrl, decoration: const InputDecoration(labelText: 'Login Email ID *')),
                  const SizedBox(height: 10),
                  TextField(controller: passCtrl, decoration: const InputDecoration(labelText: 'Password * (min 6 chars)')),
                  const SizedBox(height: 10),
                  if (_plans.isNotEmpty)
                    TwDropdown<String>(
                      label: 'Clinic Plan *',
                      value: planCode,
                      items: _plans
                          .map((p) => DropdownMenuItem(
                                value: p['code'].toString(),
                                child: Text('${p['name']} (₹${p['price_monthly']}/mo)'),
                              ))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setLocal(() => planCode = v);
                      },
                    ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: expiry,
                        firstDate: DateTime.now().subtract(const Duration(days: 1)),
                        lastDate: DateTime.now().add(const Duration(days: 1825)),
                      );
                      if (picked != null) setLocal(() => expiry = picked);
                    },
                    child: InputDecorator(
                      decoration: const InputDecoration(
                        labelText: 'Plan Expiry Date * (Admin Set)',
                        suffixIcon: Icon(Icons.calendar_today_rounded, size: 17),
                      ),
                      child: Text(DateFormat('yyyy-MM-dd').format(expiry)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: slugCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Custom Subdomain Slug (Optional)',
                      hintText: 'Auto city-safe slug if blank',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      try {
                        await AdminApiClient.instance.post('/api/super-admin/clinic/clinics', {
                          'name': nameCtrl.text.trim(),
                          'entityType': entityType,
                          'ownerName': ownerCtrl.text.trim(),
                          'contactNo': phoneCtrl.text.trim(),
                          'city': cityCtrl.text.trim(),
                          'state': stateCtrl.text.trim(),
                          'email': emailCtrl.text.trim().toLowerCase(),
                          'password': passCtrl.text,
                          'planCode': planCode,
                          'planExpiresAt': expiry.toIso8601String(),
                          if (slugCtrl.text.trim().isNotEmpty) 'customSlug': slugCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        if (mounted) TwToast.success(context, 'Clinic/Lab created cleanly!');
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) TwToast.error(ctx, e.toString());
                      }
                    },
              child: Text(saving ? 'Creating...' : 'Create Clinic/Lab'),
            ),
          ],
        ),
      ),
    );
    if (created == true) _loadAll();
  }

  Future<void> _toggleSubdomain(Map<String, dynamic> c, String action) async {
    try {
      final res = await AdminApiClient.instance
          .post('/api/super-admin/clinic/clinics/${c['id']}/subdomain', {'action': action});
      if (mounted) TwToast.success(context, res['message']?.toString() ?? 'Updated');
      _loadAll();
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    }
  }

  Future<void> _editClinicPlan(Map<String, dynamic> plan) async {
    final nameCtrl = TextEditingController(text: plan['name']?.toString() ?? '');
    final priceCtrl = TextEditingController(text: plan['price_monthly']?.toString() ?? '149');
    final pwdCtrl = TextEditingController();
    final selected = <String>{
      ...(plan['features'] as List<dynamic>? ?? []).map((e) => e.toString()),
    };
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Edit Clinic Plan — ${plan['name']}'),
          content: SizedBox(
            width: 500,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Expanded(child: TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Plan Name'))),
                    const SizedBox(width: 10),
                    SizedBox(width: 120, child: TextField(controller: priceCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '₹ / mo'))),
                  ]),
                  const SizedBox(height: 12),
                  ..._features.map((f) {
                    final key = f['key'].toString();
                    return CheckboxListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      value: selected.contains(key),
                      title: Text(f['label'].toString(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      subtitle: Text(f['description']?.toString() ?? '', style: const TextStyle(fontSize: 11)),
                      onChanged: (v) => setLocal(() {
                        if (v == true) {
                          selected.add(key);
                        } else {
                          selected.remove(key);
                        }
                      }),
                    );
                  }),
                  const Divider(height: 20),
                  TextField(
                    controller: pwdCtrl,
                    obscureText: true,
                    decoration: const InputDecoration(
                      labelText: 'Super Admin Password Required *',
                      hintText: 'Verify password to apply changes',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: saving ? null : () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (pwdCtrl.text.isEmpty) {
                        TwToast.error(ctx, 'Enter your Super Admin password.');
                        return;
                      }
                      setLocal(() => saving = true);
                      try {
                        final res = await AdminApiClient.instance.put(
                          '/api/super-admin/clinic/plans/${plan['code']}',
                          {
                            'name': nameCtrl.text.trim(),
                            'price_monthly': double.tryParse(priceCtrl.text.trim()) ?? 0,
                            'description': plan['description'] ?? '',
                            'features': selected.toList(),
                            'adminPassword': pwdCtrl.text,
                          },
                        );
                        if (ctx.mounted) Navigator.pop(ctx, true);
                        if (mounted) TwToast.success(context, res['message']?.toString() ?? 'Saved');
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) TwToast.error(ctx, e.toString());
                      }
                    },
              child: Text(saving ? 'Verifying...' : 'Verify & Save'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _loadAll();
  }

  Future<void> _openAddSubDialog() async {
    if (_clinics.isEmpty) {
      TwToast.info(context, 'Create a Clinic/Lab first.');
      return;
    }
    String clinicId = _clinics.first['id'].toString();
    String planCode = _plans.isNotEmpty ? _plans.first['code'].toString() : 'clinic_basic';
    final amountCtrl = TextEditingController(text: '149');
    final monthCtrl = TextEditingController(text: DateFormat('yyyy-MM').format(DateTime.now()));
    DateTime nextExpiry = DateTime.now().add(const Duration(days: 30));
    bool saving = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Clinic Subscription Record'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TwDropdown<String>(
                  label: 'Clinic / Lab',
                  value: clinicId,
                  items: _clinics.map((c) => DropdownMenuItem(value: c['id'].toString(), child: Text(c['name'].toString()))).toList(),
                  onChanged: (v) { if (v != null) setLocal(() => clinicId = v); },
                ),
                const SizedBox(height: 10),
                if (_plans.isNotEmpty)
                  TwDropdown<String>(
                    label: 'Plan',
                    value: planCode,
                    items: _plans.map((p) => DropdownMenuItem(value: p['code'].toString(), child: Text('${p['name']} (₹${p['price_monthly']})'))).toList(),
                    onChanged: (v) {
                      if (v != null) {
                        final match = _plans.firstWhere((p) => p['code'] == v);
                        setLocal(() {
                          planCode = v;
                          amountCtrl.text = '${match['price_monthly']}';
                        });
                      }
                    },
                  ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: TextField(controller: monthCtrl, decoration: const InputDecoration(labelText: 'Month (YYYY-MM)'))),
                  const SizedBox(width: 10),
                  Expanded(child: TextField(controller: amountCtrl, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Amount (₹)'))),
                ]),
                const SizedBox(height: 10),
                InkWell(
                  onTap: () async {
                    final p = await showDatePicker(context: ctx, initialDate: nextExpiry, firstDate: DateTime.now(), lastDate: DateTime.now().add(const Duration(days: 1825)));
                    if (p != null) setLocal(() => nextExpiry = p);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(labelText: 'Extend Expiry Until', suffixIcon: Icon(Icons.calendar_today_rounded, size: 17)),
                    child: Text(DateFormat('yyyy-MM-dd').format(nextExpiry)),
                  ),
                ),
              ],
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
                        final pl = _plans.firstWhere((p) => p['code'] == planCode, orElse: () => {'name': 'Clinic Basic'});
                        await AdminApiClient.instance.post('/api/super-admin/clinic/subscriptions', {
                          'clinic_id': clinicId,
                          'plan_code': planCode,
                          'plan_name': pl['name'],
                          'billing_month': monthCtrl.text.trim(),
                          'amount': double.tryParse(amountCtrl.text.trim()) ?? 0,
                          'status': 'PAID',
                          'payment_mode': 'UPI',
                          'planExpiresAt': nextExpiry.toIso8601String(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) TwToast.error(ctx, e.toString());
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Payment'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) _loadAll();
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
          runSpacing: 10,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Clinic & Medical Labs Control', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                Text('100% isolated from Pharmacy records, inquiries & subdomains.', style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(onPressed: _openAddSubDialog, icon: const Icon(Icons.payments_outlined, size: 16), label: const Text('Add Payment')),
                ElevatedButton.icon(onPressed: _openAddClinicDialog, icon: const Icon(Icons.add_rounded, size: 17), label: const Text('Add Clinic / Lab')),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Column(
            children: [
              TabBar(
                controller: _tabs,
                isScrollable: true,
                labelColor: TwColors.teal700,
                indicatorColor: TwColors.teal600,
                tabs: [
                  Tab(text: 'Clinics & Labs (${_clinics.length})'),
                  Tab(text: 'Clinic Plans (${_plans.length})'),
                  Tab(text: 'Clinic Inquiries (${_inquiries.length})'),
                  Tab(text: 'Clinic Subscriptions (${_subs.length})'),
                ],
              ),
              SizedBox(
                height: 600,
                child: _loading
                    ? const Padding(padding: EdgeInsets.all(20), child: TwSkeletonTable(rows: 6))
                    : TabBarView(
                        controller: _tabs,
                        children: [
                          _buildClinicsTab(),
                          _buildPlansTab(),
                          _buildInquiriesTab(),
                          _buildSubsTab(),
                        ],
                      ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildClinicsTab() {
    if (_clinics.isEmpty) {
      return const Center(child: Text('No clinics or labs added yet.', style: TextStyle(color: TwColors.slate500)));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _clinics.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final c = _clinics[i];
        final active = c['subdomain_status'] == 'ACTIVE';
        final slug = c['slug']?.toString() ?? '';
        return ListTile(
          title: Row(
            children: [
              Text(c['name'].toString(), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(width: 8),
              TwBadge(label: c['entity_type']?.toString() ?? 'CLINIC', color: TwColors.teal700, bg: TwColors.teal50, border: TwColors.teal100),
              const SizedBox(width: 6),
              TwBadge(label: active ? 'LIVE' : (c['subdomain_status']?.toString() ?? 'PENDING')),
            ],
          ),
          subtitle: Text('${c['owner_name']} • ${c['city']}, ${c['state']} • /c/$slug • Plan: ${c['plan_code']} • ${c['service_count'] ?? 0} services • ${c['booking_count'] ?? 0} bookings'),
          trailing: Wrap(
            spacing: 6,
            children: [
              if (active)
                IconButton(
                  tooltip: 'Open Public /c/$slug',
                  icon: const Icon(Icons.open_in_new_rounded, size: 18, color: TwColors.teal700),
                  onPressed: () => launchUrl(Uri.parse('${ApiConfig.baseUrl}/c/$slug')),
                ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: active ? TwColors.rose600 : TwColors.teal600),
                onPressed: () => _toggleSubdomain(c, active ? 'SUSPEND' : 'RELEASE'),
                child: Text(active ? 'Suspend' : 'Release'),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPlansTab() {
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _plans.length,
      separatorBuilder: (_, __) => const SizedBox(height: 12),
      itemBuilder: (_, i) {
        final p = _plans[i];
        final feats = (p['features'] as List<dynamic>? ?? []).map((e) => e.toString()).toList();
        return ListTile(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: TwColors.slate200)),
          title: Text('${p['name']} — ₹${p['price_monthly']}/mo', style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text('${feats.length}/${_features.length} features: ${feats.join(', ')}', style: const TextStyle(fontSize: 12)),
          trailing: OutlinedButton.icon(
            onPressed: () => _editClinicPlan(p),
            icon: const Icon(Icons.edit_outlined, size: 15),
            label: const Text('Edit Features'),
          ),
        );
      },
    );
  }

  Widget _buildInquiriesTab() {
    if (_inquiries.isEmpty) {
      return const Center(child: Text('No clinic/lab inquiries yet.', style: TextStyle(color: TwColors.slate500)));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _inquiries.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final inq = _inquiries[i];
        return ListTile(
          title: Text('${inq['clinic_name']} (${inq['entity_type']}) — ${inq['owner_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${inq['contact_no']} • ${inq['city']}, ${inq['state']}${inq['plan_name'] != null ? ' • Plan: ${inq['plan_name']} ${inq['plan_price'] ?? ''}' : ''}'),
          trailing: TwBadge(label: inq['status']?.toString() ?? 'NEW'),
        );
      },
    );
  }

  Widget _buildSubsTab() {
    if (_subs.isEmpty) {
      return const Center(child: Text('No clinic subscriptions recorded yet.', style: TextStyle(color: TwColors.slate500)));
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _subs.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final s = _subs[i];
        return ListTile(
          title: Text('${s['clinic_name']} — ₹${s['amount']} (${s['billing_month']})', style: const TextStyle(fontWeight: FontWeight.w700)),
          subtitle: Text('${s['plan_name']} • ${s['payment_mode']}'),
          trailing: TwBadge(label: s['status']?.toString() ?? 'PAID'),
        );
      },
    );
  }
}
