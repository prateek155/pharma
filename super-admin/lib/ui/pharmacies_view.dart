import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_debounce.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';

class PharmaciesView extends StatefulWidget {
  const PharmaciesView({super.key});

  @override
  State<PharmaciesView> createState() => _PharmaciesViewState();
}

class _PharmaciesViewState extends State<PharmaciesView> {
  bool _loading = true;
  List<dynamic> _pharmacies = [];
  Map<String, dynamic> _summary = {};
  List<String> _states = [];
  List<String> _cities = [];
  String _statusFilter = ''; // '' | ACTIVE | PENDING | SUSPENDED
  String _selectedState = '';
  String _selectedCity = '';
  String _sortBy = 'created_at';
  String _sortDir = 'desc';
  int _page = 1;
  int _limit = 20;
  int _total = 0;
  int _totalPages = 1;
  final _searchCtrl = TextEditingController();
  final _searchDebouncer = TwDebouncer();
  String? _error;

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
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final params = <String, String>{
        'page': '$_page',
        'limit': '$_limit',
        'sortBy': _sortBy,
        'sortDir': _sortDir,
        if (_statusFilter.isNotEmpty) 'status': _statusFilter,
        if (_selectedState.isNotEmpty) 'state': _selectedState,
        if (_selectedCity.isNotEmpty) 'city': _selectedCity,
        if (_searchCtrl.text.trim().isNotEmpty) 'search': _searchCtrl.text.trim(),
      };
      final query = Uri(queryParameters: params).query;
      final res = await AdminApiClient.instance
          .get('/api/super-admin/pharmacies?$query');
      final pagination = res['pagination'] as Map<String, dynamic>? ?? {};
      final filters = res['filters'] as Map<String, dynamic>? ?? {};

      if (mounted) {
        setState(() {
          _pharmacies = res['pharmacies'] as List<dynamic>? ?? [];
          _summary = res['summary'] as Map<String, dynamic>? ?? {};
          _total = (pagination['total'] as num?)?.toInt() ?? _pharmacies.length;
          _totalPages = (pagination['totalPages'] as num?)?.toInt() ?? 1;
          _states = (filters['states'] as List<dynamic>? ?? [])
              .map((e) => e.toString())
              .toList();
          _cities = (filters['cities'] as List<dynamic>? ?? [])
              .map((e) => e.toString())
              .toList();
          if (_selectedCity.isNotEmpty && !_cities.contains(_selectedCity)) {
            _selectedCity = '';
          }
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _toggleSubdomain(Map<String, dynamic> p, String action) async {
    try {
      final res = await AdminApiClient.instance
          .post('/api/super-admin/pharmacies/${p['id']}/subdomain', {
        'action': action,
      });
      if (!mounted) return;
      TwToast.success(context, res['message']?.toString() ?? 'Updated');
      _load();
    } catch (e) {
      if (!mounted) return;
      TwToast.error(context, e.toString());
    }
  }

  Future<void> _openAddDialog() async {
    final nameCtrl = TextEditingController();
    final ownerCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final stateCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    final customSlugCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    bool creating = false;

    // Fetch live plans from backend so Admin selects plan & sets manual expiry date on create
    List<Map<String, dynamic>> plans = [];
    try {
      final pRes = await AdminApiClient.instance.get('/api/super-admin/plans');
      plans = (pRes['plans'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } catch (_) {}
    String selectedPlanCode =
        plans.isNotEmpty ? plans.first['code'].toString() : 'starter_99';
    DateTime expiryDate = DateTime.now().add(const Duration(days: 30));
    if (!mounted) return;

    final created = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('Add New Pharmacy'),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: TwColors.teal50,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: TwColors.teal100),
                      ),
                      child: const Text(
                        'Owner must change this temporary password within 24 hours and complete profile (license + encrypted .webp doc) before subdomain release.',
                        style: TextStyle(fontSize: 12, color: TwColors.teal700),
                      ),
                    ),
                    const SizedBox(height: 12),
                    _field(nameCtrl, 'Pharmacy Name *', 'e.g. Gupta Pharmacy'),
                    _field(ownerCtrl, 'Owner Full Name *', 'e.g. Rajesh Gupta'),
                    _field(phoneCtrl, 'Contact Number *', '+91 9876543210'),
                    Row(
                      children: [
                        Expanded(child: _field(cityCtrl, 'City *', 'Jaipur')),
                        const SizedBox(width: 12),
                        Expanded(child: _field(stateCtrl, 'State *', 'Rajasthan')),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextFormField(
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
                    ),
                    _field(passCtrl, 'Temporary Password * (min 6 chars)', 'Temp@123!'),
                    if (plans.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: TwDropdown<String>(
                          label: 'Subscription Plan *',
                          value: selectedPlanCode,
                          items: plans
                              .map((pl) => DropdownMenuItem(
                                    value: pl['code'].toString(),
                                    child: Text(
                                        '${pl['name']} (₹${pl['price_monthly']}/mo)'),
                                  ))
                              .toList(),
                          onChanged: (v) {
                            if (v != null) {
                              setLocal(() => selectedPlanCode = v);
                            }
                          },
                        ),
                      ),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () async {
                          final picked = await showDatePicker(
                            context: ctx,
                            initialDate: expiryDate,
                            firstDate: DateTime.now()
                                .subtract(const Duration(days: 1)),
                            lastDate:
                                DateTime.now().add(const Duration(days: 1825)),
                          );
                          if (picked != null) {
                            setLocal(() => expiryDate = picked);
                          }
                        },
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Plan Expiry Date * (Admin Set)',
                            suffixIcon: Icon(Icons.calendar_today_rounded,
                                size: 17),
                          ),
                          child: Text(
                            '${expiryDate.year.toString().padLeft(4, '0')}-${expiryDate.month.toString().padLeft(2, '0')}-${expiryDate.day.toString().padLeft(2, '0')}',
                            style: const TextStyle(
                                fontSize: 13.5, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: TextFormField(
                        controller: customSlugCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Custom / Premium Subdomain (Optional)',
                          hintText: 'Leave blank for auto city-safe slug',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: creating ? null : () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton.icon(
              onPressed: creating
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setLocal(() => creating = true);
                      try {
                        await AdminApiClient.instance
                            .post('/api/super-admin/pharmacies', {
                          'name': nameCtrl.text.trim(),
                          'ownerName': ownerCtrl.text.trim(),
                          'contactNo': phoneCtrl.text.trim(),
                          'city': cityCtrl.text.trim(),
                          'state': stateCtrl.text.trim(),
                          'email': emailCtrl.text.trim().toLowerCase(),
                          'password': passCtrl.text,
                          'planCode': selectedPlanCode,
                          'planExpiresAt': expiryDate.toIso8601String(),
                          if (customSlugCtrl.text.trim().isNotEmpty)
                            'customSlug': customSlugCtrl.text.trim(),
                        });
                        if (ctx.mounted) Navigator.pop(ctx, true);
                      } catch (e) {
                        if (ctx.mounted) {
                          setLocal(() => creating = false);
                          TwToast.error(ctx, e.toString());
                        }
                      }
                    },
              icon: creating
                  ? const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.add_business_rounded, size: 17),
              label: Text(creating ? 'Creating...' : 'Create Pharmacy'),
            ),
          ],
        ),
      ),
    );

    if (created == true) {
      _page = 1;
      _load();
      if (mounted) {
        TwToast.success(
          context,
          'Pharmacy added with 24h forced password change!',
        );
      }
    }
  }

  Widget _field(TextEditingController ctrl, String label, String hint) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TextFormField(
        controller: ctrl,
        decoration: InputDecoration(labelText: label, hintText: hint),
        validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
      ),
    );
  }

  Widget _statusPill(String label, String value) {
    final active = _statusFilter == value;
    return InkWell(
      borderRadius: BorderRadius.circular(999),
      onTap: () {
        setState(() {
          _statusFilter = value;
          _page = 1;
        });
        _load();
      },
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

  Widget _topStripKpi(String title, String value, Color accent) {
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
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 12.5,
                          color: TwColors.slate500,
                          fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Text(value,
                      style: const TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          color: TwColors.slate900)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        // Header + "+ Add New Pharmacy"
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Pharmacies & Subdomains',
                    style: TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.w800,
                        color: TwColors.slate900)),
                SizedBox(height: 2),
                Text(
                    'Track 24h password gates, profile completion, and release read-only public subdomains.',
                    style: TextStyle(fontSize: 13.5, color: TwColors.slate500)),
              ],
            ),
            ElevatedButton.icon(
              onPressed: _openAddDialog,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add New Pharmacy'),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // 4 Top-Strip KPI Cards
        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth > 900 ? 4 : c.maxWidth > 540 ? 2 : 1;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: cols,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: cols == 4 ? 2.15 : 2.6,
              children: [
                _topStripKpi('Total Pharmacies',
                    '${_summary['totalPharmacies'] ?? _total}', TwColors.blue600),
                _topStripKpi('Active Subdomains',
                    '${_summary['activeSubdomains'] ?? 0}', TwColors.emerald500),
                _topStripKpi('Pending Setup',
                    '${_summary['pendingSetup'] ?? 0}', const Color(0xFFF59E0B)),
                _topStripKpi('Suspended',
                    '${_summary['suspended'] ?? 0}', TwColors.rose600),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // SINGLE UNIFIED ROUNDED CARD: Filters + Pharmacy Rows + Embedded Pagination
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 320,
                      height: 42,
                      child: TextField(
                        controller: _searchCtrl,
                        onChanged: (_) => _searchDebouncer.run(() {
                          if (!mounted) return;
                          _page = 1;
                          _load();
                        }),
                        onSubmitted: (_) {
                          _searchDebouncer.cancel();
                          _page = 1;
                          _load();
                        },
                        decoration: InputDecoration(
                          hintText: 'Search pharmacy, owner, city, subdomain...',
                          hintStyle: const TextStyle(
                              fontSize: 13, color: TwColors.slate400),
                          contentPadding:
                              const EdgeInsets.symmetric(horizontal: 14),
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.search_rounded, size: 18),
                            onPressed: () {
                              _searchDebouncer.cancel();
                              _page = 1;
                              _load();
                            },
                          ),
                        ),
                      ),
                    ),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _statusPill('All', ''),
                        _statusPill('Active', 'ACTIVE'),
                        _statusPill('Pending', 'PENDING'),
                        _statusPill('Suspended', 'SUSPENDED'),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  crossAxisAlignment: WrapCrossAlignment.end,
                  children: [
                    TwDropdown<String>(
                      label: 'State',
                      width: 170,
                      value: _selectedState,
                      items: [
                        const DropdownMenuItem(
                            value: '', child: Text('All States')),
                        ..._states.map((s) =>
                            DropdownMenuItem(value: s, child: Text(s))),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _selectedState = v ?? '';
                          _selectedCity = '';
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                    TwDropdown<String>(
                      label: 'City',
                      width: 160,
                      value: _selectedCity,
                      items: [
                        const DropdownMenuItem(
                            value: '', child: Text('All Cities')),
                        ..._cities.map((c) =>
                            DropdownMenuItem(value: c, child: Text(c))),
                      ],
                      onChanged: (v) {
                        setState(() {
                          _selectedCity = v ?? '';
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                    TwDropdown<String>(
                      label: 'Sort By',
                      width: 175,
                      value: '$_sortBy:$_sortDir',
                      items: const [
                        DropdownMenuItem(
                            value: 'created_at:desc',
                            child: Text('Newest First')),
                        DropdownMenuItem(
                            value: 'state:asc', child: Text('State (A → Z)')),
                        DropdownMenuItem(
                            value: 'state:desc', child: Text('State (Z → A)')),
                        DropdownMenuItem(
                            value: 'city:asc', child: Text('City (A → Z)')),
                        DropdownMenuItem(
                            value: 'city:desc', child: Text('City (Z → A)')),
                        DropdownMenuItem(
                            value: 'name:asc', child: Text('Name (A → Z)')),
                      ],
                      onChanged: (v) {
                        if (v == null) return;
                        final parts = v.split(':');
                        setState(() {
                          _sortBy = parts[0];
                          _sortDir = parts[1];
                          _page = 1;
                        });
                        _load();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
              const Divider(height: 1),

              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                  child: Text(_error!,
                      style: const TextStyle(color: TwColors.rose600)),
                ),

              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeletonTable(rows: 6),
                )
              else if (_pharmacies.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text('No pharmacies matched your filters.',
                        style: TextStyle(color: TwColors.slate500)),
                  ),
                )
              else
                ..._pharmacies.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final p = entry.value as Map<String, dynamic>;
                  final status = p['subdomain_status']?.toString() ?? 'PENDING';
                  final pwdOk = p['must_change_password'] != true;
                  final completed = p['profile_completed'] == true;
                  final readiness = (pwdOk ? 50 : 0) + (completed ? 50 : 0);
                  final slug = p['slug']?.toString() ?? '';
                  final subdomainText = '$slug.pharmahub.in';
                  final previewUrl = '${ApiConfig.baseUrl}/p/$slug';

                  return Column(
                    children: [
                      if (idx > 0) const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: LayoutBuilder(
                          builder: (_, c) {
                            final wide = c.maxWidth >= 780;

                            final leftInfo = Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    Text(
                                      p['name']?.toString() ?? '',
                                      style: const TextStyle(
                                        fontSize: 16.5,
                                        fontWeight: FontWeight.w800,
                                        color: TwColors.slate900,
                                      ),
                                    ),
                                    TwBadge(
                                      label: status,
                                      color: status == 'ACTIVE'
                                          ? TwColors.emerald700
                                  : status == 'SUSPENDED'
                                      ? TwColors.rose700
                                      : TwColors.amber700,
                              bg: status == 'ACTIVE'
                                  ? TwColors.emerald50
                                  : status == 'SUSPENDED'
                                      ? TwColors.rose50
                                      : TwColors.amber50,
                              border: status == 'ACTIVE'
                                  ? TwColors.emerald200
                                  : status == 'SUSPENDED'
                                      ? TwColors.rose200
                                      : TwColors.amber200,
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${p['owner_name']} • ${p['contact_no']} • ${p['city']}, ${p['state']}',
                          style: const TextStyle(
                              fontSize: 13, color: TwColors.slate500),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            Text(
                              'ID: ${p['owner_login_id'] ?? '—'}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: TwColors.slate600,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: TwColors.slate50,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: TwColors.slate200),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    subdomainText,
                                    style: const TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: TwColors.slate800,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  InkWell(
                                    onTap: () {
                                      Clipboard.setData(
                                          ClipboardData(text: subdomainText));
                                      TwToast.info(
                                        context,
                                        'Copied $subdomainText',
                                        title: 'Copied',
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: TwColors.slate200,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: const Text(
                                        'Copy',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w700,
                                          color: TwColors.slate700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    );

                    final readinessCol = Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Onboarding Readiness',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: TwColors.slate800,
                              ),
                            ),
                            Text(
                              '$readiness%',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: readiness == 100
                                    ? TwColors.teal700
                                    : TwColors.amber700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: readiness / 100,
                            minHeight: 7,
                            backgroundColor: TwColors.slate100,
                            color: readiness == 100
                                ? TwColors.emerald500
                                : const Color(0xFFF59E0B),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            TwBadge(
                              label: pwdOk
                                  ? '✓ Password Updated'
                                  : '24h Pwd Pending',
                              color: pwdOk
                                  ? TwColors.emerald700
                                  : TwColors.rose700,
                              bg: pwdOk ? TwColors.emerald50 : TwColors.rose50,
                              border: pwdOk
                                  ? TwColors.emerald200
                                  : TwColors.rose200,
                            ),
                            TwBadge(
                              label: completed
                                  ? '✓ Profile Complete'
                                  : 'Profile Incomplete',
                              color: completed
                                  ? TwColors.emerald700
                                  : TwColors.amber700,
                              bg: completed
                                  ? TwColors.emerald50
                                  : TwColors.amber50,
                              border: completed
                                  ? TwColors.emerald200
                                  : TwColors.amber200,
                            ),
                            TwBadge(
                              label: '${p['medicine_count'] ?? 0} medicines',
                              color: TwColors.slate700,
                              bg: TwColors.slate100,
                              border: TwColors.slate200,
                            ),
                          ],
                        ),
                      ],
                    );

                    final actionsCol = Column(
                      crossAxisAlignment: wide
                          ? CrossAxisAlignment.end
                          : CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        if (status == 'ACTIVE') ...[
                          OutlinedButton(
                            onPressed: () => launchUrl(Uri.parse(previewUrl)),
                            child: const Text('Open Public Page'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: TwColors.rose600,
                              side: const BorderSide(color: TwColors.rose200),
                            ),
                            onPressed: () => _toggleSubdomain(p, 'SUSPEND'),
                            child: const Text('Suspend'),
                          ),
                        ] else ...[
                          ElevatedButton(
                            onPressed: completed
                                ? () => _toggleSubdomain(p, 'RELEASE')
                                : null,
                            child: const Text('Release Subdomain'),
                          ),
                        ],
                      ],
                    );

                    if (!wide) {
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          leftInfo,
                          const Divider(height: 22),
                          readinessCol,
                          const SizedBox(height: 14),
                          actionsCol,
                        ],
                      );
                    }

                    return IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(flex: 40, child: leftInfo),
                          const VerticalDivider(width: 32),
                          Expanded(flex: 38, child: readinessCol),
                          const VerticalDivider(width: 32),
                          SizedBox(width: 165, child: actionsCol),
                        ],
                      ),
                    );
                  },
                ),
              ),
                    ],
                  );
                }),

              TwPaginationBar(
                embedded: true,
                page: _page,
                totalPages: _totalPages,
                totalItems: _total,
                limit: _limit,
                onPageChanged: (p) {
                  setState(() => _page = p);
                  _load();
                },
                onLimitChanged: (l) {
                  setState(() {
                    _limit = l;
                    _page = 1;
                  });
                  _load();
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
