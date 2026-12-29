import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_widgets.dart';
import 'dashboard_charts.dart';

class DashboardView extends StatefulWidget {
  const DashboardView({
    super.key,
    required this.onNavigate,
    this.adminName = 'Admin',
  });

  final void Function(int index) onNavigate;
  final String adminName;

  @override
  State<DashboardView> createState() => _DashboardViewState();
}

class _DashboardViewState extends State<DashboardView> {
  bool _loading = true;
  String? _error;
  int _monthsWindow = 6;
  Map<String, dynamic>? _data;

  static const _distColors = [
    TwColors.blue600,     // Tablets
    TwColors.teal500,     // Capsules
    TwColors.emerald500,  // Syrups
    Color(0xFFF59E0B),    // Injections
    Color(0xFF8B5CF6),    // Other
  ];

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
          .get('/api/super-admin/dashboard?months=$_monthsWindow');
      if (mounted) setState(() => _data = res);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good Morning';
    if (h < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _formatAuditTimestamp(String? iso) {
    if (iso == null || iso.isEmpty) return '';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    final sameDay =
        dt.year == now.year && dt.month == now.month && dt.day == now.day;
    if (sameDay) return 'Today, ${DateFormat('hh:mm a').format(dt)}';
    return DateFormat('dd MMM, hh:mm a').format(dt);
  }

  Future<void> _openCompleteReportDialog() async {
    showDialog<void>(
      context: context,
      builder: (ctx) => _CompleteReportDialog(
        onDownloadCsv: () {
          final url =
              '${ApiConfig.baseUrl}/api/super-admin/reports/complete?format=csv&token=${Uri.encodeComponent(AdminApiClient.instance.token ?? '')}';
          launchUrl(Uri.parse(url));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          TwSkeleton(height: 156, borderRadius: 20),
          SizedBox(height: 18),
          TwSkeletonCardGrid(count: 5),
          SizedBox(height: 20),
          TwSkeletonTable(rows: 6),
        ],
      );
    }
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: TwColors.rose600)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }

    final d = _data!;
    final currency = NumberFormat.currency(symbol: '₹', decimalDigits: 0);
    final recentPharmas = (d['recentPharmacies'] as List<dynamic>? ?? []);
    final recentLogs = (d['recentAuditLogs'] as List<dynamic>? ?? []);
    final revenueSeries = (d['monthlyRevenueSeries'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final distribution = (d['medicineDistribution'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final totalRevenue = (d['totalRevenue'] as num?)?.toDouble() ?? 0;
    final monthlyRevenue = (d['monthlyRevenue'] as num?)?.toDouble() ?? 0;
    final pendingRevenue = (d['pendingRevenue'] as num?)?.toDouble() ?? 0;
    final complianceRate = (d['complianceRate'] as num?)?.toInt() ?? 100;
    final firstName = widget.adminName.split(' ').first;

    final kpis = [
      _KpiItem(
        title: 'Total Revenue',
        value: currency.format(totalRevenue),
        subtitle: '${currency.format(monthlyRevenue)} this month (Subscriptions)',
        badge: 'Paid',
        badgeColor: TwColors.emerald700,
        badgeBg: TwColors.emerald50,
        accent: TwColors.blue600,
        icon: Icons.trending_up_rounded,
        spark: const [12, 18, 16, 24, 22, 30, 36],
      ),
      _KpiItem(
        title: 'Medicines in Stock',
        value: '${d['totalMedicines'] ?? 0}',
        subtitle: '${d['totalUnitsInStock'] ?? 0} total units across stores',
        badge: '${d['totalPharmacies']} stores',
        badgeColor: TwColors.teal700,
        badgeBg: TwColors.teal50,
        accent: TwColors.teal600,
        icon: Icons.inventory_2_outlined,
        spark: const [10, 14, 15, 20, 22, 26, 28],
      ),
      _KpiItem(
        title: 'Low Stock Alerts',
        value: '${d['lowStockCount'] ?? 0}',
        subtitle: 'Needs owner restock attention',
        badge: 'Alert',
        badgeColor: TwColors.amber700,
        badgeBg: TwColors.amber50,
        accent: const Color(0xFFF59E0B),
        icon: Icons.warning_amber_rounded,
        spark: const [8, 12, 10, 14, 11, 13, 9],
      ),
      _KpiItem(
        title: 'Expiring Soon',
        value: '${d['expiringSoonCount'] ?? 0}',
        subtitle: 'Review pharmacy batches',
        badge: '30 days',
        badgeColor: TwColors.rose700,
        badgeBg: TwColors.rose50,
        accent: TwColors.rose600,
        icon: Icons.event_busy_outlined,
        spark: const [16, 14, 15, 11, 13, 12, 10],
      ),
      _KpiItem(
        title: "Today's Inquiries",
        value: '${d['todayInquiries'] ?? 0}',
        subtitle: '${d['newInquiries'] ?? 0} total new pending',
        badge: 'Today',
        badgeColor: TwColors.blue700,
        badgeBg: TwColors.blue50,
        accent: TwColors.blue500,
        icon: Icons.mark_email_unread_outlined,
        spark: const [4, 7, 6, 9, 8, 12, 11],
      ),
    ];

    final noScrollbar =
        ScrollConfiguration.of(context).copyWith(scrollbars: false);

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          // 1. HERO BANNER (Teal-Emerald Gradient matching PharmaCore ERP)
          Container(
            decoration: BoxDecoration(
              gradient: TwColors.heroGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x1F06373E),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  right: 24,
                  top: -12,
                  bottom: -12,
                  child: Transform.rotate(
                    angle: 0.45,
                    child: Icon(
                      Icons.medication_rounded,
                      size: 170,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(26),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                                radius: 4, backgroundColor: Color(0xFF34D399)),
                            SizedBox(width: 7),
                            Text(
                              'All systems operational',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(
                        '${_greeting()}, $firstName 👋',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Monitor pharmacies, subscription revenue, medicine stock distribution, and weekly compliance from one centralized dashboard.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: TwColors.teal950,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: _openCompleteReportDialog,
                            icon: const Icon(Icons.description_outlined,
                                size: 17),
                            label: const Text('Generate Report'),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.12),
                              side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.3)),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => widget.onNavigate(1),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Add Pharmacy'),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            '•  ${d['activeSubdomains']} live subdomains',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '•  Compliance: $complianceRate%',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // 2. KPI CARDS (5 Cards — Active Prescriptions removed, Today's Inquiries added!)
          LayoutBuilder(
            builder: (_, c) {
              final cols = c.maxWidth > 1180
                  ? 5
                  : c.maxWidth > 860
                      ? 3
                      : c.maxWidth > 540
                          ? 2
                          : 1;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: 14,
                  mainAxisSpacing: 14,
                  mainAxisExtent: 158,
                ),
                itemCount: kpis.length,
                itemBuilder: (_, i) => _KpiCard(item: kpis[i]),
              );
            },
          ),
          const SizedBox(height: 18),

          // 3. CHARTS ROW: Monthly Subscription Revenue + Medicine Distribution Donut
          LayoutBuilder(
            builder: (_, c) {
              final revenueCard = Card(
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
                          const Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Monthly Subscription Revenue',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  color: TwColors.slate900,
                                ),
                              ),
                              Text(
                                'Revenue collected from registered pharmacy subscriptions',
                                style: TextStyle(
                                    fontSize: 12, color: TwColors.slate500),
                              ),
                            ],
                          ),
                          TwDropdown<int>(
                            value: _monthsWindow,
                            items: const [
                              DropdownMenuItem(
                                  value: 6, child: Text('Last 6 months')),
                              DropdownMenuItem(
                                  value: 12, child: Text('Last 12 months')),
                            ],
                            onChanged: (v) {
                              if (v == null) return;
                              _monthsWindow = v;
                              _load();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 12,
                        runSpacing: 10,
                        children: [
                          _MiniMetric('Total Collected',
                              currency.format(totalRevenue), TwColors.blue600),
                          _MiniMetric('This Month',
                              currency.format(monthlyRevenue), TwColors.teal600),
                          _MiniMetric('Pending Dues',
                              currency.format(pendingRevenue), const Color(0xFFF59E0B)),
                          _MiniMetric('Active Pharmacies',
                              '${d['totalPharmacies']}', TwColors.emerald600),
                        ],
                      ),
                      const SizedBox(height: 16),
                      RevenueAreaChart(series: revenueSeries),
                    ],
                  ),
                ),
              );

              final distCard = Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Medicine Distribution',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: TwColors.slate900,
                        ),
                      ),
                      const Text(
                        'Breakdown by type (Tablet, Capsule, Syrup, etc.)',
                        style: TextStyle(fontSize: 12, color: TwColors.slate500),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: MedicineDonutChart(
                          totalCount: (d['totalMedicines'] as num?)?.toInt() ?? 0,
                          segments: distribution,
                          colors: _distColors,
                        ),
                      ),
                      const SizedBox(height: 16),
                      ...List.generate(distribution.length, (i) {
                        final seg = distribution[i];
                        final color = _distColors[i % _distColors.length];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 7),
                          child: Row(
                            children: [
                              CircleAvatar(radius: 4.5, backgroundColor: color),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  seg['label']?.toString() ?? '',
                                  style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w500,
                                      color: TwColors.slate700),
                                ),
                              ),
                              Text(
                                '${seg['count']}',
                                style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: TwColors.slate900),
                              ),
                              const SizedBox(width: 10),
                              SizedBox(
                                width: 36,
                                child: Text(
                                  '${seg['percent']}%',
                                  textAlign: TextAlign.right,
                                  style: const TextStyle(
                                      fontSize: 12, color: TwColors.slate500),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              );

              if (c.maxWidth > 1000) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 65, child: revenueCard),
                    const SizedBox(width: 16),
                    Expanded(flex: 35, child: distCard),
                  ],
                );
              }
              return Column(
                children: [revenueCard, const SizedBox(height: 16), distCard],
              );
            },
          ),
          const SizedBox(height: 18),

          // 4. BOTTOM ROW: Recent Pharmacies + Recent Audit Events (Fixed Height + Hidden Scrollbar)
          LayoutBuilder(
            builder: (context, c) {
              final pharmasCard = SizedBox(
                height: 360,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Recent Pharmacies',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: TwColors.slate900)),
                            TextButton(
                              onPressed: () => widget.onNavigate(1),
                              child: const Text('Manage all'),
                            ),
                          ],
                        ),
                        const Divider(),
                        Expanded(
                          child: ScrollConfiguration(
                            behavior: noScrollbar,
                            child: ListView.builder(
                              itemCount: recentPharmas.length,
                              itemBuilder: (_, i) {
                                final p = recentPharmas[i];
                                final status =
                                    p['subdomain_status']?.toString() ?? 'PENDING';
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(p['name'] ?? '',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 14,
                                          color: TwColors.slate900)),
                                  subtitle: Text(
                                      '${p['owner_name']} • ${p['city']}, ${p['state']}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: TwColors.slate500)),
                                  trailing: TwBadge(
                                    label: status,
                                    color: status == 'ACTIVE'
                                        ? TwColors.emerald700
                                        : status == 'READY'
                                            ? TwColors.blue700
                                            : TwColors.amber700,
                                    bg: status == 'ACTIVE'
                                        ? TwColors.emerald50
                                        : status == 'READY'
                                            ? TwColors.blue50
                                            : TwColors.amber50,
                                    border: status == 'ACTIVE'
                                        ? TwColors.emerald200
                                        : status == 'READY'
                                            ? TwColors.blue200
                                            : TwColors.amber200,
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );

              final logsCard = SizedBox(
                height: 360,
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Recent Audit Events',
                                style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    color: TwColors.slate900)),
                            TextButton(
                              onPressed: () => widget.onNavigate(3),
                              child: const Text('View all'),
                            ),
                          ],
                        ),
                        const Divider(),
                        Expanded(
                          child: ScrollConfiguration(
                            behavior: noScrollbar,
                            child: ListView.builder(
                              itemCount: recentLogs.length,
                              itemBuilder: (_, i) {
                                final l = recentLogs[i];
                                return ListTile(
                                  contentPadding: EdgeInsets.zero,
                                  dense: true,
                                  leading: const Icon(Icons.history_rounded,
                                      size: 18, color: TwColors.teal600),
                                  title: Text(l['description'] ?? '',
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 13,
                                          color: TwColors.slate900)),
                                  subtitle: Text(
                                      '${l['actor_name']} • ${l['action']}',
                                      style: const TextStyle(
                                          fontSize: 11,
                                          color: TwColors.slate500)),
                                  trailing: Text(
                                    _formatAuditTimestamp(
                                        l['created_at']?.toString()),
                                    textAlign: TextAlign.right,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: TwColors.slate400,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );

              if (c.maxWidth > 920) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: pharmasCard),
                    const SizedBox(width: 16),
                    Expanded(child: logsCard),
                  ],
                );
              }
              return Column(
                children: [pharmasCard, const SizedBox(height: 16), logsCard],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.item});
  final _KpiItem item;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TwColors.slate200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 3.5, color: item.accent),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(6),
                        decoration: BoxDecoration(
                          color: item.accent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: Icon(item.icon, size: 16, color: item.accent),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: item.badgeBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          item.badge,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: item.badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    item.title,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: TwColors.slate500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.value,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: TwColors.slate900,
                    ),
                  ),
                  Text(
                    item.subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 10.5, color: TwColors.slate400),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: 22,
                    width: double.infinity,
                    child: CustomPaint(
                      painter: MiniSparklinePainter(
                        color: item.accent,
                        points: item.spark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniMetric extends StatelessWidget {
  const _MiniMetric(this.label, this.value, this.color);
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: TwColors.slate50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TwColors.slate200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircleAvatar(radius: 3.5, backgroundColor: color),
              const SizedBox(width: 6),
              Text(label,
                  style: const TextStyle(
                      fontSize: 11, color: TwColors.slate500)),
            ],
          ),
          const SizedBox(height: 3),
          Text(value,
              style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: TwColors.slate900)),
        ],
      ),
    );
  }
}

class _CompleteReportDialog extends StatefulWidget {
  const _CompleteReportDialog({required this.onDownloadCsv});
  final VoidCallback onDownloadCsv;

  @override
  State<_CompleteReportDialog> createState() => _CompleteReportDialogState();
}

class _CompleteReportDialogState extends State<_CompleteReportDialog> {
  bool _loading = true;
  Map<String, dynamic>? _report;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res =
          await AdminApiClient.instance.get('/api/super-admin/reports/complete');
      if (mounted) setState(() => _report = res);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _report?['summary'] as Map<String, dynamic>? ?? {};
    final pharmacies = (_report?['pharmacies'] as List<dynamic>? ?? []);
    final df = DateFormat('dd MMM yyyy');

    return AlertDialog(
      title: const Row(
        children: [
          Icon(Icons.assessment_rounded, color: TwColors.teal700),
          SizedBox(width: 8),
          Text('PharmaHub Complete Report'),
        ],
      ),
      content: SizedBox(
        width: 760,
        height: 460,
        child: _loading
            ? const TwSkeletonTable(rows: 6)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      TwBadge(
                          label: 'Pharmacies: ${s['totalPharmacies'] ?? 0}',
                          color: TwColors.teal700,
                          bg: TwColors.teal50,
                          border: TwColors.teal100),
                      TwBadge(
                          label: 'Medicines: ${s['totalMedicines'] ?? 0}',
                          color: TwColors.blue700,
                          bg: TwColors.blue50,
                          border: TwColors.blue200),
                      TwBadge(
                          label: 'Revenue: ₹${s['totalRevenue'] ?? 0}',
                          color: TwColors.emerald700,
                          bg: TwColors.emerald50,
                          border: TwColors.emerald200),
                      TwBadge(
                          label: 'Compliance: ${s['complianceRate'] ?? 100}%',
                          color: TwColors.slate700,
                          bg: TwColors.slate100,
                          border: TwColors.slate200),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.vertical,
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: DataTable(
                          columns: const [
                            DataColumn(label: Text('Pharmacy')),
                            DataColumn(label: Text('Owner')),
                            DataColumn(label: Text('Added On')),
                            DataColumn(label: Text('Location')),
                            DataColumn(label: Text('Medicines')),
                            DataColumn(label: Text('Paid Sub.')),
                            DataColumn(label: Text('Subdomain')),
                          ],
                          rows: pharmacies.map((p) {
                            final added =
                                DateTime.tryParse(p['addedAt']?.toString() ?? '');
                            return DataRow(cells: [
                              DataCell(Text(p['name']?.toString() ?? '',
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600))),
                              DataCell(Text(p['ownerName']?.toString() ?? '')),
                              DataCell(Text(added != null
                                  ? df.format(added.toLocal())
                                  : '—')),
                              DataCell(Text('${p['city']}, ${p['state']}')),
                              DataCell(Text('${p['medicineCount']} (${p['totalStockUnits']} units)')),
                              DataCell(Text('₹${p['totalPaidSubscription']}')),
                              DataCell(Text(p['subdomainStatus']?.toString() ?? '')),
                            ]);
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close')),
        ElevatedButton.icon(
          onPressed: widget.onDownloadCsv,
          icon: const Icon(Icons.download_rounded, size: 17),
          label: const Text('Download CSV Report'),
        ),
      ],
    );
  }
}

class _KpiItem {
  const _KpiItem({
    required this.title,
    required this.value,
    required this.subtitle,
    required this.badge,
    required this.badgeColor,
    required this.badgeBg,
    required this.accent,
    required this.icon,
    required this.spark,
  });

  final String title;
  final String value;
  final String subtitle;
  final String badge;
  final Color badgeColor;
  final Color badgeBg;
  final Color accent;
  final IconData icon;
  final List<double> spark;
}
