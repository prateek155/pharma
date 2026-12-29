import 'package:flutter/material.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class PlansAndDomainsView extends StatefulWidget {
  const PlansAndDomainsView({super.key});

  @override
  State<PlansAndDomainsView> createState() => _PlansAndDomainsViewState();
}

class _PlansAndDomainsViewState extends State<PlansAndDomainsView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  bool _loadingPlans = true;
  bool _loadingDomains = true;

  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _featureRegistry = [];
  List<Map<String, dynamic>> _domains = [];

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 2, vsync: this);
    _loadPlans();
    _loadDomains();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _loadPlans() async {
    setState(() => _loadingPlans = true);
    try {
      final res = await AdminApiClient.instance.get('/api/super-admin/plans');
      if (!mounted) return;
      setState(() {
        _plans = (res['plans'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        _featureRegistry = (res['featureRegistry'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _loadingPlans = false);
    }
  }

  Future<void> _loadDomains() async {
    setState(() => _loadingDomains = true);
    try {
      final res = await AdminApiClient.instance
          .get('/api/super-admin/premium-subdomains');
      if (!mounted) return;
      setState(() {
        _domains = (res['domains'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
      });
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    } finally {
      if (mounted) setState(() => _loadingDomains = false);
    }
  }

  /// Opens a secure Super Admin password verification prompt before saving plan changes.
  Future<void> _openPlanEditor({Map<String, dynamic>? existing}) async {
    final isNew = existing == null;
    final codeCtrl = TextEditingController(text: existing?['code']?.toString() ?? '');
    final nameCtrl = TextEditingController(text: existing?['name']?.toString() ?? '');
    final priceCtrl = TextEditingController(
        text: existing?['price_monthly']?.toString() ?? '199');
    final descCtrl =
        TextEditingController(text: existing?['description']?.toString() ?? '');
    final selectedFeatures = <String>{
      ...((existing?['features'] as List<dynamic>? ?? [])
          .map((e) => e.toString())),
    };

    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final f in _featureRegistry) {
      final cat = f['category']?.toString() ?? 'General';
      grouped.putIfAbsent(cat, () => []).add(f);
    }

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            isNew ? 'Create New Plan' : 'Edit Plan — ${existing['name']}',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: TwColors.amber50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: TwColors.amber200),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.lock_outline_rounded,
                            size: 16, color: TwColors.amber700),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Saving plan feature changes requires your Super Admin password verification.',
                            style: TextStyle(
                                fontSize: 11.5, color: TwColors.amber700),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      if (isNew) ...[
                        Expanded(
                          child: TextField(
                            controller: codeCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Plan Code *',
                              hintText: 'e.g. gold_199',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: TextField(
                          controller: nameCtrl,
                          decoration: const InputDecoration(labelText: 'Plan Name *'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      SizedBox(
                        width: 130,
                        child: TextField(
                          controller: priceCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Price (₹/mo) *',
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: descCtrl,
                    decoration: const InputDecoration(labelText: 'Description'),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Included Features (${selectedFeatures.length}/${_featureRegistry.length})',
                        style: const TextStyle(
                            fontSize: 13, fontWeight: FontWeight.w800),
                      ),
                      Wrap(
                        spacing: 6,
                        children: [
                          TextButton(
                            onPressed: () => setLocal(() {
                              selectedFeatures.addAll(
                                _featureRegistry.map((e) => e['key'].toString()),
                              );
                            }),
                            child: const Text('Select All',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                          TextButton(
                            onPressed: () =>
                                setLocal(() => selectedFeatures.clear()),
                            child: const Text('Clear',
                                style: TextStyle(fontSize: 11.5)),
                          ),
                        ],
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ...grouped.entries.map((entry) => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 10, bottom: 4),
                            child: Text(
                              entry.key.toUpperCase(),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.7,
                                color: TwColors.teal700,
                              ),
                            ),
                          ),
                          ...entry.value.map((feat) {
                            final key = feat['key'].toString();
                            final checked = selectedFeatures.contains(key);
                            return CheckboxListTile(
                              dense: true,
                              contentPadding:
                                  const EdgeInsets.symmetric(horizontal: 4),
                              value: checked,
                              title: Text(
                                feat['label'].toString(),
                                style: const TextStyle(
                                    fontSize: 13, fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                feat['description']?.toString() ?? '',
                                style: const TextStyle(fontSize: 11),
                              ),
                              onChanged: (v) => setLocal(() {
                                if (v == true) {
                                  selectedFeatures.add(key);
                                } else {
                                  selectedFeatures.remove(key);
                                }
                              }),
                            );
                          }),
                        ],
                      )),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final price = double.tryParse(priceCtrl.text.trim()) ?? -1;
                final code = isNew
                    ? codeCtrl.text.trim().toLowerCase()
                    : existing['code'].toString();
                if (code.length < 2 || name.length < 2 || price < 0) {
                  TwToast.error(
                      ctx, 'Please enter valid plan code, name & price.');
                  return;
                }
                final ok = await _confirmPasswordAndSavePlan(
                  isNew: isNew,
                  code: code,
                  payload: {
                    if (isNew) 'code': code,
                    'name': name,
                    'price_monthly': price,
                    'description': descCtrl.text.trim(),
                    'features': selectedFeatures.toList(),
                    'sort_order': existing?['sort_order'] ?? (_plans.length + 1),
                  },
                );
                if (ok && ctx.mounted) Navigator.pop(ctx, true);
              },
              icon: const Icon(Icons.verified_user_outlined, size: 16),
              label: const Text('Verify & Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) _loadPlans();
  }

  Future<bool> _confirmPasswordAndSavePlan({
    required bool isNew,
    required String code,
    required Map<String, dynamic> payload,
  }) async {
    final pwdCtrl = TextEditingController();
    bool saving = false;
    bool obscure = true;
    String? error;

    final result = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.shield_outlined, color: TwColors.teal600, size: 22),
              SizedBox(width: 8),
              Text('Verify Admin Password',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            ],
          ),
          content: SizedBox(
            width: 380,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Enter your Super Admin password to confirm and apply these plan feature changes to all pharmacies on this plan.',
                  style: TextStyle(fontSize: 12.5, color: TwColors.slate600),
                ),
                const SizedBox(height: 12),
                if (error != null) ...[
                  Container(
                    padding: const EdgeInsets.all(10),
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: TwColors.rose50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: TwColors.rose200),
                    ),
                    child: Text(error!,
                        style: const TextStyle(
                            fontSize: 12, color: TwColors.rose700)),
                  ),
                ],
                TextField(
                  controller: pwdCtrl,
                  obscureText: obscure,
                  autofocus: true,
                  decoration: InputDecoration(
                    labelText: 'Super Admin Password *',
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 18,
                      ),
                      onPressed: () => setLocal(() => obscure = !obscure),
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
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (pwdCtrl.text.isEmpty) {
                        setLocal(() => error = 'Please enter your password.');
                        return;
                      }
                      setLocal(() {
                        saving = true;
                        error = null;
                      });
                      try {
                        final body = {
                          ...payload,
                          'adminPassword': pwdCtrl.text,
                        };
                        final res = isNew
                            ? await AdminApiClient.instance
                                .post('/api/super-admin/plans', body)
                            : await AdminApiClient.instance
                                .put('/api/super-admin/plans/$code', body);
                        if (ctx.mounted) {
                          Navigator.pop(ctx, true);
                        }
                        if (mounted) {
                          TwToast.success(
                            context,
                            res['message']?.toString() ?? 'Plan saved!',
                          );
                        }
                      } catch (e) {
                        setLocal(() {
                          saving = false;
                          error = e.toString();
                        });
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.check_rounded, size: 17),
              label: Text(saving ? 'Verifying...' : 'Confirm & Apply'),
            ),
          ],
        ),
      ),
    );
    return result == true;
  }

  Future<void> _openAddDomainDialog() async {
    final slugCtrl = TextEditingController();
    final priceCtrl = TextEditingController(text: '999');
    final notesCtrl = TextEditingController();
    String cycle = 'YEARLY';
    bool saving = false;

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add Premium Domain'),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: slugCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Subdomain Slug *',
                    hintText: 'e.g. apollo, medcare, rx',
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Price (₹) *'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TwDropdown<String>(
                        label: 'Billing Cycle',
                        value: cycle,
                        items: const [
                          DropdownMenuItem(value: 'YEARLY', child: Text('Yearly')),
                          DropdownMenuItem(value: 'MONTHLY', child: Text('Monthly')),
                          DropdownMenuItem(
                              value: 'ONE_TIME', child: Text('One-Time')),
                        ],
                        onChanged: (v) {
                          if (v != null) setLocal(() => cycle = v);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: notesCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Notes (Optional)',
                    hintText: 'Short high-demand name',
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
            ElevatedButton.icon(
              onPressed: saving
                  ? null
                  : () async {
                      if (slugCtrl.text.trim().length < 2) {
                        TwToast.error(ctx, 'Enter at least 2 characters.');
                        return;
                      }
                      setLocal(() => saving = true);
                      try {
                        final res = await AdminApiClient.instance
                            .post('/api/super-admin/premium-subdomains', {
                          'slug': slugCtrl.text.trim(),
                          'price': double.tryParse(priceCtrl.text.trim()) ?? 999,
                          'billing_cycle': cycle,
                          'notes': notesCtrl.text.trim(),
                        });
                        if (ctx.mounted) {
                          Navigator.pop(ctx, true);
                        }
                        if (mounted) {
                          TwToast.success(
                            context,
                            res['message']?.toString() ?? 'Added!',
                          );
                        }
                      } catch (e) {
                        setLocal(() => saving = false);
                        if (ctx.mounted) TwToast.error(ctx, e.toString());
                      }
                    },
              icon: saving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.add_rounded, size: 17),
              label: Text(saving ? 'Adding...' : 'Add Domain'),
            ),
          ],
        ),
      ),
    );

    if (created == true) _loadDomains();
  }

  Future<void> _deleteDomain(Map<String, dynamic> d) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Premium Domain?'),
        content: Text(
          'Remove "${d['fullDomain'] ?? d['slug']}" from the premium domains list?',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: TwColors.rose600),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;
    try {
      final res = await AdminApiClient.instance
          .delete('/api/super-admin/premium-subdomains/${d['id']}');
      if (mounted) {
        TwToast.success(context, res['message']?.toString() ?? 'Deleted');
      }
      _loadDomains();
    } catch (e) {
      if (mounted) TwToast.error(context, e.toString());
    }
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
                Text(
                  'Plans, Features & Premium Domains',
                  style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                ),
                Text(
                  'Configure plan-based access (password protected) and manage premium subdomains.',
                  style: TextStyle(fontSize: 13, color: TwColors.slate500),
                ),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: _openAddDomainDialog,
                  icon: const Icon(Icons.language_rounded, size: 16),
                  label: const Text('Add Premium Domain'),
                ),
                ElevatedButton.icon(
                  onPressed: () => _openPlanEditor(),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('New Plan'),
                ),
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
                labelColor: TwColors.teal700,
                unselectedLabelColor: TwColors.slate500,
                indicatorColor: TwColors.teal600,
                tabs: [
                  Tab(text: 'Plans & Features (${_plans.length})'),
                  Tab(text: 'Premium Domains (${_domains.length})'),
                ],
              ),
              SizedBox(
                height: 620,
                child: TabBarView(
                  controller: _tabs,
                  children: [
                    _buildPlansTab(),
                    _buildDomainsTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPlansTab() {
    if (_loadingPlans) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: TwSkeletonCardGrid(count: 3),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              color: TwColors.teal50,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: TwColors.teal100),
            ),
            child: Text(
              'Auto-synced Feature Registry: ${_featureRegistry.length} system features available. Whenever a new feature is added in code (featureRegistry.js), it appears automatically here.',
              style: const TextStyle(fontSize: 12, color: TwColors.teal700),
            ),
          ),
          LayoutBuilder(builder: (_, c) {
            final cols = c.maxWidth > 960
                ? 3
                : c.maxWidth > 620
                    ? 2
                    : 1;
            return GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: cols,
                crossAxisSpacing: 14,
                mainAxisSpacing: 14,
                mainAxisExtent: 340,
              ),
              itemCount: _plans.length,
              itemBuilder: (_, i) {
                final plan = _plans[i];
                final features = (plan['features'] as List<dynamic>? ?? [])
                    .map((e) => e.toString())
                    .toSet();
                return Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: TwColors.slate200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            plan['name'].toString(),
                            style: const TextStyle(
                                fontSize: 17, fontWeight: FontWeight.w800),
                          ),
                          TwBadge(
                            label: '₹${plan['price_monthly']}/mo',
                            color: TwColors.teal700,
                            bg: TwColors.teal50,
                            border: TwColors.teal100,
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Code: ${plan['code']}',
                        style: const TextStyle(
                            fontSize: 11, color: TwColors.slate500),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        plan['description']?.toString() ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, color: TwColors.slate600),
                      ),
                      const Divider(height: 18),
                      Text(
                        '${features.length}/${_featureRegistry.length} features enabled',
                        style: const TextStyle(
                            fontSize: 11.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 6),
                      Expanded(
                        child: ListView(
                          children: _featureRegistry.map((f) {
                            final on = features.contains(f['key'].toString());
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Row(
                                children: [
                                  Icon(
                                    on
                                        ? Icons.check_circle_rounded
                                        : Icons.remove_circle_outline_rounded,
                                    size: 14,
                                    color: on
                                        ? TwColors.emerald600
                                        : TwColors.slate300,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      f['label'].toString(),
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: on
                                            ? TwColors.slate800
                                            : TwColors.slate400,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          onPressed: () => _openPlanEditor(existing: plan),
                          icon: const Icon(Icons.edit_outlined, size: 15),
                          label: const Text('Edit Features'),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          }),
        ],
      ),
    );
  }

  Widget _buildDomainsTab() {
    if (_loadingDomains) {
      return const Padding(
        padding: EdgeInsets.all(20),
        child: TwSkeletonTable(rows: 5),
      );
    }
    if (_domains.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.language_rounded,
                size: 40, color: TwColors.slate300),
            const SizedBox(height: 10),
            const Text('No premium domains added yet.',
                style: TextStyle(color: TwColors.slate500)),
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: _openAddDomainDialog,
              icon: const Icon(Icons.add_rounded, size: 16),
              label: const Text('Add Your First Premium Domain'),
            ),
          ],
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.all(16),
      itemCount: _domains.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (_, i) {
        final d = _domains[i];
        final assigned = d['assignedTo'] as Map<String, dynamic>?;
        return ListTile(
          leading: CircleAvatar(
            backgroundColor: assigned != null
                ? TwColors.amber50
                : TwColors.teal50,
            child: Icon(
              Icons.language_rounded,
              size: 19,
              color: assigned != null ? TwColors.amber700 : TwColors.teal700,
            ),
          ),
          title: Row(
            children: [
              Text(
                d['fullDomain']?.toString() ?? d['slug'].toString(),
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
              ),
              const SizedBox(width: 8),
              TwBadge(
                label: assigned != null ? 'Assigned' : 'Available',
                color: assigned != null ? TwColors.amber700 : TwColors.emerald700,
                bg: assigned != null ? TwColors.amber50 : TwColors.emerald50,
                border: assigned != null ? TwColors.amber200 : TwColors.emerald200,
              ),
            ],
          ),
          subtitle: Text(
            '₹${d['price']} • ${d['billing_cycle']}${d['notes'] != null ? ' • ${d['notes']}' : ''}${assigned != null ? ' • Used by ${assigned['name']}' : ''}',
            style: const TextStyle(fontSize: 12),
          ),
          trailing: IconButton(
            tooltip: 'Delete Premium Domain',
            icon: const Icon(Icons.delete_outline_rounded,
                color: TwColors.rose600),
            onPressed: () => _deleteDomain(d),
          ),
        );
      },
    );
  }
}
