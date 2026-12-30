import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_debounce.dart';
import '../core/tw_theme.dart';
import '../core/tw_toast.dart';
import '../core/tw_widgets.dart';
import 'pharmacy_detail_page.dart';

String _formatRelativeTimestamp(String? iso) {
  if (iso == null || iso.isEmpty) return 'Never';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return iso;
  final now = DateTime.now();
  final diff = now.difference(dt);

  if (diff.inSeconds < 60 && !diff.isNegative) return 'Just now';
  if (diff.inMinutes < 60 && !diff.isNegative) return '${diff.inMinutes}m ago';

  final today = DateTime(now.year, now.month, now.day);
  final target = DateTime(dt.year, dt.month, dt.day);
  final dayDiff = today.difference(target).inDays;
  final timeStr = DateFormat('hh:mm a').format(dt);
  if (dayDiff == 0) return 'Today, $timeStr';
  if (dayDiff == 1) return 'Yesterday, $timeStr';
  return DateFormat('MMM dd, hh:mm a').format(dt);
}

String _formatAgoDays(String? iso) {
  if (iso == null || iso.isEmpty) return 'Missed';
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return 'Missed';
  final diff = DateTime.now().difference(dt);
  if (diff.inHours < 1) return 'Just now';
  if (diff.inHours < 24) return '${diff.inHours}h ago';
  if (diff.inDays == 1) return '1 day ago';
  return '${diff.inDays} days ago';
}

Widget _topStripKpi({
  required String title,
  required String value,
  String? subtitle,
  required Color accent,
  Color valueColor = TwColors.slate900,
}) {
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
                Text(
                  title,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: TwColors.slate500,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  value,
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: valueColor,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: TwColors.slate400,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    ),
  );
}

// ============================================================================
// 1. AUDIT LOGS SCREEN (Single Unified Card: Filters + Full-Width Table + Pagination)
// ============================================================================
class AuditLogsView extends StatefulWidget {
  const AuditLogsView({super.key});
  @override
  State<AuditLogsView> createState() => _AuditLogsViewState();
}

class _AuditLogsViewState extends State<AuditLogsView> {
  bool _loading = true;
  List<dynamic> _logs = [];
  List<String> _actions = [];
  String _selectedAction = '';
  String _sort = 'desc';
  int _page = 1;
  int _limit = 20;
  int _total = 0;
  int _totalPages = 1;
  final _searchCtrl = TextEditingController();
  final _searchDebouncer = TwDebouncer();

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
      final params = <String, String>{
        'page': '$_page',
        'limit': '$_limit',
        'sort': _sort,
        if (_selectedAction.isNotEmpty) 'action': _selectedAction,
        if (_searchCtrl.text.trim().isNotEmpty) 'search': _searchCtrl.text.trim(),
      };
      final query = Uri(queryParameters: params).query;
      final res =
          await AdminApiClient.instance.get('/api/super-admin/audit-logs?$query');
      final pagination = res['pagination'] as Map<String, dynamic>? ?? {};
      if (mounted) {
        setState(() {
          _logs = res['logs'] as List<dynamic>? ?? [];
          _actions = (res['actions'] as List<dynamic>? ?? [])
              .map((e) => e.toString())
              .toList();
          _total = (pagination['total'] as num?)?.toInt() ?? _logs.length;
          _totalPages = (pagination['totalPages'] as num?)?.toInt() ?? 1;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _exportCsv() {
    final params = <String, String>{
      'format': 'csv',
      'sort': _sort,
      if (_selectedAction.isNotEmpty) 'action': _selectedAction,
      if (_searchCtrl.text.trim().isNotEmpty) 'search': _searchCtrl.text.trim(),
      'token': AdminApiClient.instance.token ?? '',
    };
    final query = Uri(queryParameters: params).query;
    launchUrl(Uri.parse('${ApiConfig.baseUrl}/api/super-admin/audit-logs?$query'));
  }

  TwBadge _actionBadge(String action) {
    if (action.contains('SUBDOMAIN_RELEASED') || action.contains('PROFILE_COMPLETED')) {
      return TwBadge(
        label: action,
        color: TwColors.emerald700,
        bg: TwColors.emerald50,
        border: TwColors.emerald200,
      );
    }
    if (action.contains('LOGIN') || action.contains('NOTIFICATION') || action.contains('REMINDER')) {
      return TwBadge(
        label: action,
        color: TwColors.blue700,
        bg: TwColors.blue50,
        border: TwColors.blue200,
      );
    }
    if (action.contains('CREATED') || action.contains('PASSWORD') || action.contains('SUSPENDED')) {
      return TwBadge(
        label: action,
        color: TwColors.amber700,
        bg: TwColors.amber50,
        border: TwColors.amber200,
      );
    }
    return TwBadge(
      label: action,
      color: TwColors.slate700,
      bg: TwColors.slate100,
      border: TwColors.slate200,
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
                Text(
                  'Audit Logs',
                  style: TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: TwColors.slate900,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  'Immutable record of logins, subdomain releases, pharmacy creations, and password resets.',
                  style: TextStyle(fontSize: 13.5, color: TwColors.slate500),
                ),
              ],
            ),
            OutlinedButton.icon(
              onPressed: _exportCsv,
              icon: const Icon(Icons.download_rounded, size: 17),
              label: const Text('Export CSV'),
            ),
          ],
        ),
        const SizedBox(height: 18),

        // SINGLE UNIFIED CARD: Filters + Full-Width Table + Pagination
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Filter Header inside Card
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 300,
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
                          hintText: 'Search actor, target, description...',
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
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        TwDropdown<String>(
                          width: 205,
                          value: _selectedAction,
                          items: [
                            const DropdownMenuItem(
                                value: '', child: Text('All Actions')),
                            ..._actions.map((a) => DropdownMenuItem(
                                  value: a,
                                  child: Text(a, overflow: TextOverflow.ellipsis),
                                )),
                          ],
                          onChanged: (v) {
                            setState(() {
                              _selectedAction = v ?? '';
                              _page = 1;
                            });
                            _load();
                          },
                        ),
                        TwDropdown<String>(
                          width: 155,
                          value: _sort,
                          items: const [
                            DropdownMenuItem(
                                value: 'desc', child: Text('Newest First')),
                            DropdownMenuItem(
                                value: 'asc', child: Text('Oldest First')),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setState(() {
                              _sort = v;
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

              // Full-Width Table Body
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeleton(height: 220, borderRadius: 12),
                )
              else
                TwFullWidthDataTable(
                  dataRowMinHeight: 58,
                  dataRowMaxHeight: 74,
                  columns: const [
                    DataColumn(label: Text('TIMESTAMP')),
                    DataColumn(label: Text('ACTOR')),
                    DataColumn(label: Text('ACTION')),
                    DataColumn(label: Text('TARGET ENTITY')),
                    DataColumn(label: Text('IP ADDRESS')),
                    DataColumn(label: Text('DESCRIPTION')),
                  ],
                  rows: _logs.map((l) {
                    final meta = l['metadata'] as Map<String, dynamic>? ?? {};
                    final target = l['pharmacy_name']?.toString() ??
                        meta['slug']?.toString() ??
                        l['entity_type']?.toString() ??
                        'Platform';
                    final ip = l['ip_address']?.toString() ?? '—';
                    return DataRow(cells: [
                      DataCell(Text(
                        _formatRelativeTimestamp(l['created_at']?.toString()),
                        style: const TextStyle(
                            fontSize: 13, color: TwColors.slate500),
                      )),
                      DataCell(Text(
                        l['actor_name']?.toString() ?? 'System',
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: TwColors.slate900,
                        ),
                      )),
                      DataCell(_actionBadge(l['action']?.toString() ?? '')),
                      DataCell(Text(
                        target,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          color: TwColors.slate700,
                        ),
                      )),
                      DataCell(Text(
                        ip,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          color: TwColors.slate500,
                        ),
                      )),
                      DataCell(Text(
                        l['description']?.toString() ?? '',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13,
                          color: TwColors.slate800,
                        ),
                      )),
                    ]);
                  }).toList(),
                ),

              // Embedded Pagination Footer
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

// ============================================================================
// 2. ALL PLATFORM USERS SCREEN (Single Unified Card: Filters + Table + Pagination)
// ============================================================================
class UsersView extends StatefulWidget {
  const UsersView({super.key});
  @override
  State<UsersView> createState() => _UsersViewState();
}

class _UsersViewState extends State<UsersView> {
  bool _loading = true;
  List<dynamic> _users = [];
  Map<String, dynamic> _summary = {};
  String _roleFilter = '';
  String _gateFilter = '';
  int _page = 1;
  int _limit = 20;
  int _total = 0;
  int _totalPages = 1;
  final _searchCtrl = TextEditingController();
  final _searchDebouncer = TwDebouncer();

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
      final params = <String, String>{
        'page': '$_page',
        'limit': '$_limit',
        if (_roleFilter.isNotEmpty) 'role': _roleFilter,
        if (_gateFilter.isNotEmpty) 'passwordGate': _gateFilter,
        if (_searchCtrl.text.trim().isNotEmpty) 'search': _searchCtrl.text.trim(),
      };
      final query = Uri(queryParameters: params).query;
      final res =
          await AdminApiClient.instance.get('/api/super-admin/users?$query');
      final pagination = res['pagination'] as Map<String, dynamic>? ?? {};
      if (mounted) {
        setState(() {
          _users = res['users'] as List<dynamic>? ?? [];
          _summary = res['summary'] as Map<String, dynamic>? ?? {};
          _total = (pagination['total'] as num?)?.toInt() ?? _users.length;
          _totalPages = (pagination['totalPages'] as num?)?.toInt() ?? 1;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty);
    final chars = parts.take(2).map((e) => e[0].toUpperCase()).join();
    return chars.isEmpty ? 'U' : chars;
  }

  @override
  Widget build(BuildContext context) {
    final pendingGate = (_summary['pendingPasswordGate'] as num?)?.toInt() ?? 0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          'All Platform Users',
          style: TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: TwColors.slate900,
          ),
        ),
        const SizedBox(height: 2),
        const Text(
          'Manage super admins, pharmacy owners, and 24-hour mandatory password security gates.',
          style: TextStyle(fontSize: 13.5, color: TwColors.slate500),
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
              childAspectRatio: cols == 4 ? 2.1 : 2.6,
              children: [
                _topStripKpi(
                  title: 'Total Users',
                  value: '${_summary['totalUsers'] ?? _total}',
                  accent: TwColors.blue600,
                ),
                _topStripKpi(
                  title: 'Super Admins',
                  value: '${_summary['superAdmins'] ?? 0}',
                  accent: const Color(0xFF6366F1),
                ),
                _topStripKpi(
                  title: 'Pharmacy Owners',
                  value: '${_summary['pharmacyOwners'] ?? 0}',
                  accent: TwColors.teal600,
                ),
                _topStripKpi(
                  title: '24h Password Gate Pending',
                  value: '$pendingGate',
                  accent: TwColors.rose600,
                  valueColor: TwColors.rose600,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // SINGLE UNIFIED CARD: Filters + Full-Width Table + Pagination
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    SizedBox(
                      width: 300,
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
                          hintText: 'Search name, login ID, or pharmacy...',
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
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        TwDropdown<String>(
                          width: 150,
                          value: _roleFilter,
                          items: const [
                            DropdownMenuItem(value: '', child: Text('All Roles')),
                            DropdownMenuItem(
                                value: 'super_admin', child: Text('Super Admin')),
                            DropdownMenuItem(value: 'owner', child: Text('Owner')),
                          ],
                          onChanged: (v) {
                            setState(() {
                              _roleFilter = v ?? '';
                              _page = 1;
                            });
                            _load();
                          },
                        ),
                        TwDropdown<String>(
                          width: 185,
                          value: _gateFilter,
                          items: const [
                            DropdownMenuItem(
                                value: '', child: Text('All Password Gates')),
                            DropdownMenuItem(value: 'ok', child: Text('OK')),
                            DropdownMenuItem(
                                value: 'pending', child: Text('Pending 24h')),
                          ],
                          onChanged: (v) {
                            setState(() {
                              _gateFilter = v ?? '';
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

              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeleton(height: 220, borderRadius: 12),
                )
              else
                TwFullWidthDataTable(
                  dataRowMinHeight: 62,
                  dataRowMaxHeight: 70,
                  columns: const [
                    DataColumn(label: Text('USER')),
                    DataColumn(label: Text('LOGIN ID')),
                    DataColumn(label: Text('ROLE')),
                    DataColumn(label: Text('ASSIGNED PHARMACY')),
                    DataColumn(label: Text('PASSWORD GATE')),
                    DataColumn(label: Text('LAST ACTIVE')),
                    DataColumn(label: Text('ACTION')),
                  ],
                  rows: _users.map((u) {
                    final fullName = u['full_name']?.toString() ?? 'User';
                    final isSuperAdmin = u['role'] == 'super_admin';
                    final mustChange = u['must_change_password'] == true;
                    final pharmacyId = u['pharmacy_id']?.toString();
                    final pharmacyName =
                        u['pharmacy_name']?.toString() ?? 'Platform';
                    final pharmacyCity = u['pharmacy_city']?.toString() ??
                        (isSuperAdmin ? 'Headquarters' : '');

                    return DataRow(cells: [
                      DataCell(Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircleAvatar(
                            radius: 17,
                            backgroundColor: TwColors.teal700,
                            child: Text(
                              _initials(fullName),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            fullName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: TwColors.slate900,
                            ),
                          ),
                        ],
                      )),
                      DataCell(Text(
                        u['login_id']?.toString() ?? '',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12.5,
                          color: TwColors.slate700,
                        ),
                      )),
                      DataCell(TwBadge(
                        label: u['role']?.toString() ?? '',
                        color: isSuperAdmin
                            ? const Color(0xFF4338CA)
                            : TwColors.teal700,
                        bg: isSuperAdmin
                            ? const Color(0xFFEEF2FF)
                            : TwColors.teal50,
                        border: isSuperAdmin
                            ? const Color(0xFFC7D2FE)
                            : TwColors.teal100,
                      )),
                      DataCell(Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pharmacyName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: TwColors.slate900,
                            ),
                          ),
                          if (pharmacyCity.isNotEmpty)
                            Text(
                              pharmacyCity,
                              style: const TextStyle(
                                fontSize: 11.5,
                                color: TwColors.slate500,
                              ),
                            ),
                        ],
                      )),
                      DataCell(TwBadge(
                        label: mustChange ? 'Pending 24h' : 'OK',
                        color:
                            mustChange ? TwColors.rose700 : TwColors.emerald700,
                        bg: mustChange ? TwColors.rose50 : TwColors.emerald50,
                        border: mustChange
                            ? TwColors.rose200
                            : TwColors.emerald200,
                      )),
                      DataCell(Text(
                        _formatRelativeTimestamp(u['last_login_at']?.toString()),
                        style: const TextStyle(
                            fontSize: 12.5, color: TwColors.slate500),
                      )),
                      DataCell(
                        pharmacyId != null
                            ? OutlinedButton(
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 14, vertical: 8),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => PharmacyDetailPage(
                                        pharmacyId: pharmacyId,
                                        pharmacyName: pharmacyName,
                                      ),
                                    ),
                                  );
                                },
                                child: const Text('View Detail'),
                              )
                            : const Text('—',
                                style: TextStyle(color: TwColors.slate400)),
                      ),
                    ]);
                  }).toList(),
                ),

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

// ============================================================================
// 3. UPDATE HISTORY / WEEKLY COMPLIANCE (Unified Card: Header + Table + Pagination)
// ============================================================================
class ComplianceView extends StatefulWidget {
  const ComplianceView({super.key});
  @override
  State<ComplianceView> createState() => _ComplianceViewState();
}

class _ComplianceViewState extends State<ComplianceView> {
  bool _loading = true;
  bool _sendingBulk = false;
  final String _month = DateFormat('yyyy-MM').format(DateTime.now());
  int _page = 1;
  int _limit = 20;
  int _total = 0;
  int _totalPages = 1;
  Map<String, dynamic>? _matrix;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await AdminApiClient.instance.get(
          '/api/super-admin/compliance?month=$_month&page=$_page&limit=$_limit');
      final pagination = res['pagination'] as Map<String, dynamic>? ?? {};
      if (mounted) {
        setState(() {
          _matrix = res;
          _total = (pagination['total'] as num?)?.toInt() ??
              ((res['pharmacies'] as List<dynamic>?)?.length ?? 0);
          _totalPages = (pagination['totalPages'] as num?)?.toInt() ?? 1;
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _sendReminderToAllMissed() async {
    setState(() => _sendingBulk = true);
    try {
      final res = await AdminApiClient.instance.post(
        '/api/super-admin/notifications/send-bulk-missed',
        {'month': _month},
      );
      if (mounted) {
        TwToast.success(
          context,
          res['message']?.toString() ?? 'Reminders sent!',
        );
      }
    } catch (e) {
      if (mounted) {
        TwToast.error(context, e.toString());
      }
    } finally {
      if (mounted) setState(() => _sendingBulk = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final summary = _matrix?['summary'] as Map<String, dynamic>? ?? {};
    final rows = (_matrix?['pharmacies'] as List<dynamic>? ?? []);
    final complianceRate = (summary['complianceRate'] as num?)?.toInt() ?? 0;
    final updatedThisWeek = (summary['updatedThisWeek'] as num?)?.toInt() ?? 0;
    final missedThisWeek = (summary['missedThisWeek'] as num?)?.toInt() ?? 0;
    final totalMedsSynced = (summary['totalMedicinesSynced'] as num?)?.toInt() ?? 0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 26, vertical: 22),
          decoration: BoxDecoration(
            gradient: TwColors.heroGradient,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 16,
            runSpacing: 14,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Weekly Medicine Catalog Compliance',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    '$complianceRate% of pharmacies synced their medicine catalog this week. $missedThisWeek store(s) need follow-up.',
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.88),
                      fontSize: 13.5,
                    ),
                  ),
                ],
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.white,
                  foregroundColor: TwColors.teal900,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: (_sendingBulk || missedThisWeek == 0)
                    ? null
                    : _sendReminderToAllMissed,
                child: Text(
                  _sendingBulk ? 'Sending...' : 'Send Reminder to All Missed',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        LayoutBuilder(
          builder: (_, c) {
            final cols = c.maxWidth > 760 ? 3 : 1;
            return GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: cols,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              childAspectRatio: cols == 3 ? 2.5 : 3.2,
              children: [
                _topStripKpi(
                  title: 'Updated This Week',
                  value: '$updatedThisWeek',
                  subtitle: 'On-track stores',
                  accent: TwColors.emerald500,
                ),
                _topStripKpi(
                  title: 'Missed Weekly Update',
                  value: '$missedThisWeek',
                  subtitle: 'Requires reminder',
                  accent: TwColors.rose600,
                ),
                _topStripKpi(
                  title: 'Total Medicines Synced',
                  value: '$totalMedsSynced',
                  subtitle: 'Across all catalogs',
                  accent: TwColors.teal600,
                ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),

        // SINGLE UNIFIED CARD: Title + Full-Width Table + Pagination
        Card(
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 18, 20, 14),
                child: Text(
                  'Pharmacy Catalog Sync Status',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: TwColors.slate900,
                  ),
                ),
              ),
              const Divider(height: 1),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: TwSkeleton(height: 200, borderRadius: 12),
                )
              else
                TwFullWidthDataTable(
                  dataRowMinHeight: 62,
                  dataRowMaxHeight: 72,
                  columns: const [
                    DataColumn(label: Text('PHARMACY')),
                    DataColumn(label: Text('OWNER')),
                    DataColumn(label: Text('LAST CATALOG UPDATE')),
                    DataColumn(label: Text('MEDICINES LISTED')),
                    DataColumn(label: Text('WEEKLY STATUS')),
                    DataColumn(label: Text('ACTION')),
                  ],
                  rows: rows.map((r) {
                    final onTrack = r['updatedThisWeek'] == true;
                    final pharmacyId = r['pharmacyId']?.toString() ?? '';
                    final pharmacyName =
                        r['pharmacyName']?.toString() ?? 'Pharmacy';
                    final medCount =
                        (r['medicineCount'] as num?)?.toInt() ?? 0;

                    return DataRow(cells: [
                      DataCell(Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            pharmacyName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 13.5,
                              color: TwColors.slate900,
                            ),
                          ),
                          Text(
                            r['city']?.toString() ?? '',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: TwColors.slate500,
                            ),
                          ),
                        ],
                      )),
                      DataCell(Text(r['ownerName']?.toString() ?? '')),
                      DataCell(Text(
                        onTrack
                            ? _formatAgoDays(r['lastUpdatedAt']?.toString())
                            : 'Missed',
                        style: const TextStyle(
                          fontSize: 13,
                          color: TwColors.slate700,
                        ),
                      )),
                      DataCell(RichText(
                        text: TextSpan(
                          style: const TextStyle(
                            fontSize: 13,
                            color: TwColors.slate700,
                          ),
                          children: [
                            TextSpan(
                              text: '$medCount ',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                color: TwColors.slate900,
                              ),
                            ),
                            const TextSpan(text: 'medicines'),
                          ],
                        ),
                      )),
                      DataCell(TwBadge(
                        label: onTrack ? 'On Track' : 'Missed',
                        color:
                            onTrack ? TwColors.emerald700 : TwColors.rose700,
                        bg: onTrack ? TwColors.emerald50 : TwColors.rose50,
                        border: onTrack
                            ? TwColors.emerald200
                            : TwColors.rose200,
                      )),
                      DataCell(OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        onPressed: () => showSendMessageDialog(
                          context,
                          pharmacyId: pharmacyId,
                          pharmacyName: pharmacyName,
                          defaultTitle: onTrack
                              ? 'Compliance Update'
                              : 'Weekly Medicine Update Reminder',
                          defaultMessage: onTrack
                              ? 'Thank you for keeping your weekly medicine catalog updated on PharmaHub.'
                              : 'Reminder: You missed your weekly medicine catalog update. Please sync your stock records today.',
                        ),
                        child: const Text('Send Reminder'),
                      )),
                    ]);
                  }).toList(),
                ),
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
