import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

/// Opens a clean modal dialog to send a direct message/reminder via FCM + portal inbox.
Future<void> showSendMessageDialog(
  BuildContext context, {
  required String pharmacyId,
  required String pharmacyName,
  String defaultTitle = 'Weekly Update Reminder',
  String defaultMessage =
      'Please update your weekly medicine stock records on PharmaHub to stay compliant.',
  VoidCallback? onSent,
}) async {
  final titleCtrl = TextEditingController(text: defaultTitle);
  final msgCtrl = TextEditingController(text: defaultMessage);
  bool sending = false;
  String? error;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.notifications_active_rounded,
                color: TwColors.indigo600, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Send Message — $pharmacyName',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 17),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 440,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Message is sent to the owner via Firebase Cloud Messaging (FCM) and delivered live to their portal inbox.',
                style: TextStyle(fontSize: 12, color: TwColors.slate500),
              ),
              const SizedBox(height: 12),
              if (error != null) ...[
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: TwColors.rose50,
                    border: Border.all(color: TwColors.rose200),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(error!,
                      style: const TextStyle(
                          fontSize: 12, color: TwColors.rose700)),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: titleCtrl,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: msgCtrl,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Message *',
                  hintText: 'Type your reminder or message for this owner...',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: sending ? null : () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            onPressed: sending
                ? null
                : () async {
                    final body = msgCtrl.text.trim();
                    if (body.isEmpty) {
                      setLocal(() => error = 'Please enter a message.');
                      return;
                    }
                    setLocal(() {
                      sending = true;
                      error = null;
                    });
                    try {
                      final res = await AdminApiClient.instance
                          .post('/api/super-admin/notifications/send', {
                        'pharmacyId': pharmacyId,
                        'title': titleCtrl.text.trim(),
                        'message': body,
                      });
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        TwToast.success(
                          context,
                          res['message']?.toString() ?? 'Message sent!',
                        );
                      }
                      onSent?.call();
                    } catch (e) {
                      setLocal(() {
                        error = e.toString();
                        sending = false;
                      });
                    }
                  },
            icon: const Icon(Icons.send_rounded, size: 16),
            label: Text(sending ? 'Sending...' : 'Send via FCM'),
          ),
        ],
      ),
    ),
  );
}

class PharmacyDetailPage extends StatefulWidget {
  const PharmacyDetailPage({
    super.key,
    required this.pharmacyId,
    required this.pharmacyName,
  });

  final String pharmacyId;
  final String pharmacyName;

  @override
  State<PharmacyDetailPage> createState() => _PharmacyDetailPageState();
}

class _PharmacyDetailPageState extends State<PharmacyDetailPage> {
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _data;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await AdminApiClient.instance
          .get('/api/super-admin/pharmacies/${widget.pharmacyId}/details');
      if (mounted) setState(() => _data = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('dd MMM yyyy, hh:mm a');

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Text(
          '${widget.pharmacyName} — Full Details',
          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ElevatedButton.icon(
              onPressed: () => showSendMessageDialog(
                context,
                pharmacyId: widget.pharmacyId,
                pharmacyName: widget.pharmacyName,
                onSent: _load,
              ),
              icon: const Icon(Icons.send_rounded, size: 16),
              label: const Text('Send Msg'),
            ),
          ),
        ],
      ),
      body: _loading
          ? ListView(
              padding: const EdgeInsets.all(24),
              children: const [
                TwSkeletonCardGrid(count: 4),
                SizedBox(height: 18),
                TwSkeletonTable(rows: 6),
              ],
            )
          : _error != null
              ? Center(
                  child: Text(_error!,
                      style: const TextStyle(color: TwColors.rose600)),
                )
              : _buildContent(df),
    );
  }

  Future<void> _openEditPlanDialog(Map<String, dynamic> access) async {
    List<Map<String, dynamic>> plans = [];
    try {
      final res = await AdminApiClient.instance.get('/api/super-admin/plans');
      plans = (res['plans'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
      return;
    }
    if (!mounted || plans.isEmpty) return;

    String selected = access['planCode']?.toString() ?? plans.first['code'].toString();
    if (!plans.any((pl) => pl['code'] == selected)) {
      selected = plans.first['code'].toString();
    }
    final existingExp = access['planExpiresAt']?.toString();
    DateTime expDate = (existingExp != null ? DateTime.tryParse(existingExp) : null) ??
        DateTime.now().add(const Duration(days: 30));
    bool saving = false;

    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Change Plan & Expiry Date'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TwDropdown<String>(
                  label: 'Plan',
                  value: selected,
                  items: plans
                      .map((pl) => DropdownMenuItem(
                            value: pl['code'].toString(),
                            child: Text('${pl['name']} (₹${pl['price_monthly']}/mo)'),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setLocal(() => selected = v);
                  },
                ),
                const SizedBox(height: 12),
                InkWell(
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: expDate,
                      firstDate: DateTime.now().subtract(const Duration(days: 365)),
                      lastDate: DateTime.now().add(const Duration(days: 1825)),
                    );
                    if (picked != null) setLocal(() => expDate = picked);
                  },
                  child: InputDecorator(
                    decoration: const InputDecoration(
                      labelText: 'Expiry Date (Valid Until)',
                      suffixIcon: Icon(Icons.calendar_today_rounded, size: 17),
                    ),
                    child: Text(
                      DateFormat('yyyy-MM-dd').format(expDate),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      try {
                        final res = await AdminApiClient.instance.patch(
                          '/api/super-admin/pharmacies/${widget.pharmacyId}/plan',
                          {
                            'planCode': selected,
                            'planExpiresAt': expDate.toIso8601String(),
                          },
                        );
                        if (ctx.mounted) {
                          Navigator.pop(ctx, true);
                        }
                        if (mounted) {
                          TwToast.success(context,
                              res['message']?.toString() ?? 'Plan updated');
                        }
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) TwToast.error(ctx, e.toString());
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Save Plan'),
            ),
          ],
        ),
      ),
    );
    if (updated == true) _load();
  }

  Future<void> _openChangeSlugDialog(String currentSlug) async {
    final slugCtrl = TextEditingController(text: currentSlug);
    bool isPremium = false;
    bool saving = false;

    final updated = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Assign / Change Subdomain'),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: slugCtrl,
                  decoration: const InputDecoration(
                    labelText: 'New Subdomain Slug *',
                    hintText: 'e.g. care or gupta-jaipur',
                  ),
                ),
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: isPremium,
                  title: const Text('Mark as Premium Subdomain',
                      style: TextStyle(fontSize: 13)),
                  onChanged: (v) => setLocal(() => isPremium = v == true),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      setLocal(() => saving = true);
                      try {
                        final res = await AdminApiClient.instance.patch(
                          '/api/super-admin/pharmacies/${widget.pharmacyId}/slug',
                          {
                            'slug': slugCtrl.text.trim(),
                            'isPremiumSlug': isPremium,
                          },
                        );
                        if (ctx.mounted) {
                          Navigator.pop(ctx, true);
                        }
                        if (mounted) {
                          TwToast.success(context,
                              res['message']?.toString() ?? 'Subdomain updated');
                        }
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) TwToast.error(ctx, e.toString());
                      }
                    },
              child: Text(saving ? 'Saving...' : 'Update Subdomain'),
            ),
          ],
        ),
      ),
    );
    if (updated == true) _load();
  }

  Widget _buildContent(DateFormat df) {
    final p = _data!['pharmacy'] as Map<String, dynamic>? ?? {};
    final owner = _data!['owner'] as Map<String, dynamic>? ?? {};
    final access = _data!['access'] as Map<String, dynamic>? ?? {};
    final templates = (_data!['templates'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final stats = _data!['medicineStats'] as Map<String, dynamic>? ?? {};
    final history = _data!['weeklyHistory'] as List<dynamic>? ?? [];
    final medicines = _data!['medicines'] as List<dynamic>? ?? [];
    final logs = _data!['recentAuditLogs'] as List<dynamic>? ?? [];
    final notifs = _data!['notifications'] as List<dynamic>? ?? [];
    final subStatus = p['subdomain_status']?.toString() ?? 'PENDING';
    final slug = p['slug']?.toString() ?? '';
    final activeTpl = p['storefront_template']?.toString() ?? 'classic_blue';
    final expRaw = access['planExpiresAt']?.toString();

    final infoRows = [
      ['Pharmacy Name', p['name']],
      ['Owner Name', p['owner_name']],
      ['Login ID', owner['login_id']],
      ['Contact No.', p['contact_no']],
      ['Email', p['email'] ?? 'Not completed'],
      ['City / State', '${p['city'] ?? ''}, ${p['state'] ?? ''}'],
      ['Address', '${p['address'] ?? '—'} ${p['pincode'] ?? ''}'],
      ['Shop Reg. No.', p['shop_registration_no'] ?? 'Pending'],
      ['Drug License No.', p['license_no'] ?? 'Pending'],
      ['Subdomain', '$slug.pharmahub.in ($subStatus)'],
      ['Public WhatsApp', p['whatsapp_number'] ?? 'Not set'],
      [
        'Active Plan & Expiry',
        '${access['planName'] ?? p['plan_code'] ?? 'Starter'} (${expRaw != null && expRaw.length >= 10 ? expRaw.substring(0, 10) : 'Not set'})'
      ],
      ['Website Template', activeTpl],
      [
        'Password Gate',
        owner['must_change_password'] == true
            ? 'Pending 24h change'
            : 'Updated'
      ],
      [
        'Pharmacist Photo (Required)',
        p['pharmacist_photo_doc_id'] != null
            ? 'Uploaded (${p['pharmacist_photo_doc_id']})'
            : 'Pending'
      ],
      [
        'License Doc (Optional)',
        p['license_doc_id'] != null ? 'Uploaded (${p['license_doc_id']})' : 'Not uploaded'
      ],
    ];

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Stats Row
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 540 ? 2 : 1;
            final cards = [
              ['Total Medicines', '${stats['totalMedicines'] ?? 0}', TwColors.indigo600],
              ['Total Stock Units', '${stats['totalUnitsInStock'] ?? 0}', TwColors.emerald600],
              ['Low Stock Items', '${stats['lowStockCount'] ?? 0}', TwColors.amber600],
              ['Expiring (30d)', '${stats['expiringSoonCount'] ?? 0}', TwColors.rose600],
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
                      const SizedBox(height: 6),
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
        const SizedBox(height: 18),

        // Full Info + Notification Permissions
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    const Text('Complete Pharmacy Information',
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                    Wrap(
                      spacing: 8,
                      children: [
                        TwBadge(
                          label: p['app_notifications_enabled'] == true
                              ? 'App Notif: ALLOWED'
                              : 'App Notif: OFF',
                          color: p['app_notifications_enabled'] == true
                              ? TwColors.emerald700
                              : TwColors.rose700,
                          bg: p['app_notifications_enabled'] == true
                              ? TwColors.emerald50
                              : TwColors.rose50,
                          border: p['app_notifications_enabled'] == true
                              ? TwColors.emerald200
                              : TwColors.rose200,
                        ),
                        TwBadge(
                          label: p['whatsapp_notifications_enabled'] == true
                              ? 'WhatsApp: ALLOWED'
                              : 'WhatsApp: OFF',
                          color: p['whatsapp_notifications_enabled'] == true
                              ? TwColors.emerald700
                              : TwColors.rose700,
                          bg: p['whatsapp_notifications_enabled'] == true
                              ? TwColors.emerald50
                              : TwColors.rose50,
                          border: p['whatsapp_notifications_enabled'] == true
                              ? TwColors.emerald200
                              : TwColors.rose200,
                        ),
                        if (subStatus == 'ACTIVE')
                          OutlinedButton.icon(
                            onPressed: () =>
                                launchUrl(Uri.parse('${ApiConfig.baseUrl}/p/$slug')),
                            icon: const Icon(Icons.open_in_new_rounded, size: 14),
                            label: const Text('Public Page'),
                          ),
                      ],
                    ),
                  ],
                ),
                const Divider(height: 22),
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  children: infoRows
                      .map((r) => SizedBox(
                            width: 280,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(r[0].toString(),
                                    style: const TextStyle(
                                        fontSize: 11,
                                        color: TwColors.slate500,
                                        fontWeight: FontWeight.w600)),
                                const SizedBox(height: 2),
                                Text(r[1]?.toString() ?? '—',
                                    style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                        color: TwColors.slate900)),
                              ],
                            ),
                          ))
                    .toList(),
                ),
                const Divider(height: 24),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (templates.isNotEmpty)
                      SizedBox(
                        width: 240,
                        child: TwDropdown<String>(
                          label: 'Override Public Website Template',
                          value: templates.any((t) => t['id'] == activeTpl)
                              ? activeTpl
                              : templates.first['id'].toString(),
                          items: templates
                              .map((t) => DropdownMenuItem(
                                    value: t['id'].toString(),
                                    child: Text(t['name'].toString()),
                                  ))
                              .toList(),
                          onChanged: (tplId) async {
                            if (tplId == null || tplId == activeTpl) return;
                            try {
                              final res = await AdminApiClient.instance.patch(
                                '/api/super-admin/pharmacies/${widget.pharmacyId}/template',
                                {'templateId': tplId},
                              );
                              if (!mounted) return;
                              TwToast.success(context,
                                  res['message']?.toString() ?? 'Template updated');
                              _load();
                            } catch (e) {
                              if (mounted) TwToast.error(context, e.toString());
                            }
                          },
                        ),
                      ),
                    OutlinedButton.icon(
                      onPressed: () => _openEditPlanDialog(access),
                      icon: const Icon(Icons.workspace_premium_outlined, size: 16),
                      label: const Text('Change Plan & Expiry'),
                    ),
                    OutlinedButton.icon(
                      onPressed: () => _openChangeSlugDialog(slug),
                      icon: const Icon(Icons.language_rounded, size: 16),
                      label: const Text('Change Subdomain'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Weekly Update History
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Weekly Medicine Update History',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Divider(height: 18),
                if (history.isEmpty)
                  const Text('No weekly updates recorded yet.',
                      style: TextStyle(color: TwColors.slate500))
                else
                  ...history.map((h) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const Icon(Icons.check_circle_outline,
                            color: TwColors.emerald600),
                        title: Text(
                            'Week ${h['iso_week']}, ${h['iso_year']} (${h['week_start']} to ${h['week_end']})',
                            style: const TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 13.5)),
                        subtitle: Text(h['last_summary']?.toString() ?? '',
                            style: const TextStyle(fontSize: 12)),
                        trailing: TwBadge(label: '${h['update_count']} updates'),
                      )),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Medicines Preview
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Medicines Inventory (${medicines.length})',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w700)),
                const Divider(height: 18),
                if (medicines.isEmpty)
                  const Text('No medicines added yet.',
                      style: TextStyle(color: TwColors.slate500))
                else
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: const [
                        DataColumn(label: Text('Name')),
                        DataColumn(label: Text('Brand')),
                        DataColumn(label: Text('Qty')),
                        DataColumn(label: Text('MRP')),
                        DataColumn(label: Text('Expiry')),
                      ],
                      rows: medicines
                          .map((m) => DataRow(cells: [
                                DataCell(Text(m['name']?.toString() ?? '',
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w600))),
                                DataCell(Text(m['brand_name']?.toString() ?? '—')),
                                DataCell(Text('${m['quantity']} ${m['unit'] ?? ''}')),
                                DataCell(Text('₹${m['mrp']}')),
                                DataCell(Text(m['expiry_date']
                                        ?.toString()
                                        .split('T')
                                        .first ??
                                    '—')),
                              ]))
                          .toList(),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),

        // Sent Notifications + Audit Logs
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Sent Notifications & Activity History',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                const Divider(height: 18),
                if (notifs.isNotEmpty) ...[
                  const Text('Recent FCM / Portal Messages',
                      style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: TwColors.indigo600)),
                  const SizedBox(height: 6),
                  ...notifs.map((n) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        leading: const Icon(Icons.notifications_outlined,
                            color: TwColors.indigo600, size: 18),
                        title: Text('${n['title']}: ${n['message']}',
                            style: const TextStyle(fontSize: 13)),
                        subtitle: Text('Status: ${n['fcm_status']}',
                            style: const TextStyle(fontSize: 11)),
                      )),
                  const Divider(height: 18),
                ],
                const Text('Audit Logs',
                    style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: TwColors.slate600)),
                const SizedBox(height: 6),
                if (logs.isEmpty)
                  const Text('No audit entries yet.',
                      style: TextStyle(color: TwColors.slate500))
                else
                  ...logs.map((l) {
                    final dt = DateTime.tryParse(l['created_at']?.toString() ?? '');
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: const Icon(Icons.history_rounded,
                          size: 16, color: TwColors.slate400),
                      title: Text(l['description']?.toString() ?? '',
                          style: const TextStyle(fontSize: 12.5)),
                      subtitle: Text(
                          '${l['actor_name']} • ${dt != null ? df.format(dt.toLocal()) : ''}',
                          style: const TextStyle(fontSize: 11)),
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
