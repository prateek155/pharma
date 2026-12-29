import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

// ============================================================================
// EXPIRY MANAGEMENT SCREEN (Across all pharmacies)
// ============================================================================
class ExpiryManagementView extends StatefulWidget {
  const ExpiryManagementView({super.key});
  @override
  State<ExpiryManagementView> createState() => _ExpiryManagementViewState();
}

class _ExpiryManagementViewState extends State<ExpiryManagementView> {
  bool _loading = true;
  String _days = '30';
  List<dynamic> _items = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await AdminApiClient.instance.get('/api/super-admin/expiry?days=$_days');
      if (mounted) {
        setState(() => _items = res['items'] as List<dynamic>? ?? []);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
                Text('Expiry Management',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                Text('Monitor medicines expiring soon or already expired across pharmacies.',
                    style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            TwDropdown<String>(
              value: _days,
              width: 190,
              items: const [
                DropdownMenuItem(value: '30', child: Text('Expiring in 30 Days')),
                DropdownMenuItem(value: '60', child: Text('Expiring in 60 Days')),
                DropdownMenuItem(value: '90', child: Text('Expiring in 90 Days')),
                DropdownMenuItem(value: 'expired', child: Text('Already Expired')),
              ],
              onChanged: (v) {
                if (v == null) return;
                setState(() => _days = v);
                _load();
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_loading)
          const TwSkeletonTable(rows: 6)
        else if (_items.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text('No medicines found in this expiry window.',
                    style: TextStyle(color: TwColors.slate500)),
              ),
            ),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: TwFullWidthDataTable(
              columns: const [
                DataColumn(label: Text('MEDICINE')),
                DataColumn(label: Text('TYPE')),
                DataColumn(label: Text('PHARMACY')),
                DataColumn(label: Text('BATCH')),
                DataColumn(label: Text('QTY')),
                DataColumn(label: Text('EXPIRY DATE')),
                DataColumn(label: Text('DAYS LEFT')),
              ],
              rows: _items.map((m) {
                final d = (m['days_to_expiry'] as num?)?.toInt() ?? 0;
                final expired = d < 0;
                return DataRow(cells: [
                  DataCell(Text(m['name']?.toString() ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600))),
                  DataCell(Text(m['medicine_type']?.toString() ?? 'Other')),
                  DataCell(Text('${m['pharmacy_name']} (${m['pharmacy_city']})')),
                  DataCell(Text(m['batch_no']?.toString() ?? '—')),
                  DataCell(Text('${m['quantity']} ${m['unit'] ?? ''}')),
                  DataCell(Text(m['expiry_date']?.toString().split('T').first ?? '—')),
                  DataCell(TwBadge(
                    label: expired ? 'Expired ${d.abs()}d ago' : '$d days left',
                    color: expired || d <= 15 ? TwColors.rose700 : TwColors.amber700,
                    bg: expired || d <= 15 ? TwColors.rose50 : TwColors.amber50,
                    border: expired || d <= 15 ? TwColors.rose200 : TwColors.amber200,
                  )),
                ]);
              }).toList(),
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// REPORTS & ANALYTICS SCREEN
// ============================================================================
class ReportsAnalyticsView extends StatefulWidget {
  const ReportsAnalyticsView({super.key});
  @override
  State<ReportsAnalyticsView> createState() => _ReportsAnalyticsViewState();
}

class _ReportsAnalyticsViewState extends State<ReportsAnalyticsView> {
  bool _loading = true;
  Map<String, dynamic>? _report;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res =
          await AdminApiClient.instance.get('/api/super-admin/reports/complete');
      if (mounted) setState(() => _report = res);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _downloadCsv() {
    final url =
        '${ApiConfig.baseUrl}/api/super-admin/reports/complete?format=csv&token=${Uri.encodeComponent(AdminApiClient.instance.token ?? '')}';
    launchUrl(Uri.parse(url));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ListView(
          padding: const EdgeInsets.all(24),
          children: const [TwSkeletonCardGrid(count: 4), SizedBox(height: 16), TwSkeletonTable(rows: 6)]);
    }

    final s = _report?['summary'] as Map<String, dynamic>? ?? {};
    final stateRows = _report?['stateBreakdown'] as List<dynamic>? ?? [];
    final pharmacies = _report?['pharmacies'] as List<dynamic>? ?? [];
    final df = DateFormat('dd MMM yyyy');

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
                Text('Reports & Analytics',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
                Text('Complete platform snapshot with downloadable pharmacy CSV report.',
                    style: TextStyle(fontSize: 13, color: TwColors.slate500)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _downloadCsv,
              icon: const Icon(Icons.download_rounded, size: 18),
              label: const Text('Export Complete CSV'),
            ),
          ],
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 540 ? 2 : 1;
            final items = [
              ['Total Pharmacies', '${s['totalPharmacies'] ?? 0}'],
              ['Total Medicines', '${s['totalMedicines'] ?? 0}'],
              ['Paid Subscription Rev.', '₹${s['totalRevenue'] ?? 0}'],
              ['Compliance Rate', '${s['complianceRate'] ?? 100}%'],
            ];
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                mainAxisExtent: 96,
              ),
              itemCount: items.length,
              itemBuilder: (_, i) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(items[i][0],
                          style: const TextStyle(fontSize: 12, color: TwColors.slate500)),
                      const SizedBox(height: 4),
                      Text(items[i][1],
                          style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: TwColors.slate900)),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('State-wise Pharmacy Distribution',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const Divider(),
                Wrap(
                  spacing: 10,
                  runSpacing: 8,
                  children: stateRows
                      .map((r) => TwBadge(
                            label: '${r['state']}: ${r['count']}',
                            color: TwColors.teal700,
                            bg: TwColors.teal50,
                            border: TwColors.teal100,
                          ))
                      .toList(),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          clipBehavior: Clip.antiAlias,
          child: TwFullWidthDataTable(
            columns: const [
              DataColumn(label: Text('PHARMACY')),
              DataColumn(label: Text('OWNER')),
              DataColumn(label: Text('JOINED DATE')),
              DataColumn(label: Text('CITY / STATE')),
              DataColumn(label: Text('LICENSE NO.')),
              DataColumn(label: Text('MEDICINES')),
              DataColumn(label: Text('PAID SUB.')),
              DataColumn(label: Text('SUBDOMAIN')),
            ],
            rows: pharmacies.map((p) {
              final added = DateTime.tryParse(p['addedAt']?.toString() ?? '');
              return DataRow(cells: [
                DataCell(Text(p['name']?.toString() ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w600))),
                DataCell(Text(p['ownerName']?.toString() ?? '')),
                DataCell(Text(added != null ? df.format(added.toLocal()) : '—')),
                DataCell(Text('${p['city']}, ${p['state']}')),
                DataCell(Text(p['licenseNo']?.toString().isNotEmpty == true
                    ? p['licenseNo'].toString()
                    : 'Pending')),
                DataCell(Text('${p['medicineCount']} (${p['totalStockUnits']} units)')),
                DataCell(Text('₹${p['totalPaidSubscription']}')),
                DataCell(Text(p['subdomainStatus']?.toString() ?? '')),
              ]);
            }).toList(),
          ),
        ),
      ],
    );
  }
}

// ============================================================================
// DOCTORS DIRECTORY (+ Add Doctor: Name, City, Phone Number, Specialization)
// ============================================================================
class DoctorsView extends StatefulWidget {
  const DoctorsView({super.key});
  @override
  State<DoctorsView> createState() => _DoctorsViewState();
}

class _DoctorsViewState extends State<DoctorsView> {
  bool _loading = true;
  List<dynamic> _doctors = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await AdminApiClient.instance.get('/api/super-admin/doctors');
      if (mounted) {
        setState(() => _doctors = res['doctors'] as List<dynamic>? ?? []);
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openAddDoctorDialog() async {
    final nameCtrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final specCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool saving = false;

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add New Doctor'),
          content: SizedBox(
            width: 440,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Doctor Name *',
                      hintText: 'e.g. Dr. Ramesh Sharma',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: specCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Specialization *',
                      hintText: 'e.g. Cardiologist, General Physician',
                    ),
                    validator: (v) =>
                        (v == null || v.trim().isEmpty) ? 'Required' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: phoneCtrl,
                          keyboardType: TextInputType.phone,
                          decoration: const InputDecoration(
                            labelText: 'Phone Number *',
                            hintText: '+91 9876543210',
                          ),
                          validator: (v) => (v == null || v.trim().length < 6)
                              ? 'Required'
                              : null,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextFormField(
                          controller: cityCtrl,
                          decoration: const InputDecoration(
                            labelText: 'City *',
                            hintText: 'e.g. Jaipur',
                          ),
                          validator: (v) => (v == null || v.trim().isEmpty)
                              ? 'Required'
                              : null,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setLocal(() => saving = true);
                      try {
                        await AdminApiClient.instance
                            .post('/api/super-admin/doctors', {
                          'doctorName': nameCtrl.text.trim(),
                          'city': cityCtrl.text.trim(),
                          'phone': phoneCtrl.text.trim(),
                          'specialization': specCtrl.text.trim(),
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
                  : const Icon(Icons.person_add_alt_1_rounded, size: 17),
              label: Text(saving ? 'Adding...' : 'Add Doctor'),
            ),
          ],
        ),
      ),
    );

    if (created == true && mounted) {
      TwToast.success(context, 'Doctor added to directory!');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd MMM yyyy');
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
                Text('Doctors Directory',
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                SizedBox(height: 2),
                Text(
                    'Manage doctors by specialization, contact & city, plus pharmacy bill references.',
                    style: TextStyle(fontSize: 13.5, color: TwColors.slate500)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _openAddDoctorDialog,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 18),
              label: const Text('Add Doctor'),
            ),
          ],
        ),
        const SizedBox(height: 18),
        if (_loading)
          const TwSkeletonTable(rows: 5)
        else if (_doctors.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text('No doctors added yet. Click "+ Add Doctor" to start.',
                    style: TextStyle(color: TwColors.slate500)),
              ),
            ),
          )
        else
          Card(
            clipBehavior: Clip.antiAlias,
            child: TwFullWidthDataTable(
              columns: const [
                DataColumn(label: Text('DOCTOR NAME')),
                DataColumn(label: Text('SPECIALIZATION')),
                DataColumn(label: Text('PHONE NUMBER')),
                DataColumn(label: Text('CITY')),
                DataColumn(label: Text('BILLS LINKED')),
                DataColumn(label: Text('LAST REFERENCED')),
              ],
              rows: _doctors.map((d) {
                final dt = DateTime.tryParse(d['lastSeenAt']?.toString() ?? '');
                return DataRow(cells: [
                  DataCell(Text(d['doctorName']?.toString() ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w700))),
                  DataCell(TwBadge(
                    label: d['specialization']?.toString() ?? 'General',
                    color: TwColors.blue700,
                    bg: TwColors.blue50,
                    border: TwColors.blue200,
                  )),
                  DataCell(Text(d['phone']?.toString() ?? '—',
                      style: const TextStyle(fontFamily: 'monospace'))),
                  DataCell(Text(d['city']?.toString() ?? '')),
                  DataCell(TwBadge(
                    label: '${d['prescriptionBillsCount'] ?? 0} bills',
                    color: TwColors.teal700,
                    bg: TwColors.teal50,
                    border: TwColors.teal100,
                  )),
                  DataCell(Text(dt != null ? df.format(dt.toLocal()) : '—')),
                ]);
              }).toList(),
            ),
          ),
      ],
    );
  }
}

// ============================================================================
// SETTINGS SCREEN (Platform Config, Legal Docs & Security Summary)
// ============================================================================
class SettingsView extends StatelessWidget {
  const SettingsView({super.key, required this.user});
  final Map<String, dynamic> user;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text('Platform Settings',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
        const Text('Manage pharmahub platform preferences, security rules, and legal documents.',
            style: TextStyle(fontSize: 13, color: TwColors.slate500)),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Admin Account',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const Divider(),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const CircleAvatar(
                    backgroundColor: TwColors.teal50,
                    child: Icon(Icons.admin_panel_settings_rounded,
                        color: TwColors.teal700),
                  ),
                  title: Text(user['full_name']?.toString() ?? 'Platform Owner',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(user['email']?.toString() ?? user['login_id']?.toString() ?? ''),
                  trailing: const TwBadge(
                    label: 'SUPER ADMIN',
                    color: TwColors.teal700,
                    bg: TwColors.teal50,
                    border: TwColors.teal100,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Security & Automation Rules',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                const Divider(),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.enhanced_encryption_rounded, color: TwColors.teal600),
                  title: Text('Document Vault Encryption'),
                  subtitle: Text('All uploaded images converted to .webp & AES-256-GCM encrypted in Firestore.'),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.lock_clock_rounded, color: TwColors.blue600),
                  title: Text('24-Hour Forced Password Reset'),
                  subtitle: Text('New pharmacy owners must change temporary password within 24 hours.'),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.auto_delete_outlined, color: TwColors.amber600),
                  title: Text('Chat Auto-Cleanup'),
                  subtitle: Text('Messages older than 7 days are automatically purged.'),
                ),
                const Divider(),
                Wrap(
                  spacing: 10,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          launchUrl(Uri.parse('${ApiConfig.baseUrl}/privacy-policy')),
                      icon: const Icon(Icons.privacy_tip_outlined, size: 16),
                      label: const Text('Open Privacy Policy'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () =>
                          launchUrl(Uri.parse('${ApiConfig.baseUrl}/terms-of-use')),
                      icon: const Icon(Icons.description_outlined, size: 16),
                      label: const Text('Open Terms of Use'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
