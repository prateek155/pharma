import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/api_client.dart';
import '../core/tw_theme.dart';
import '../core/tw_widgets.dart';
import 'dashboard_charts.dart';

class OwnerDashboardView extends StatefulWidget {
  const OwnerDashboardView({
    super.key,
    required this.onNavigate,
    this.ownerName = 'Owner',
  });

  final void Function(int index) onNavigate;
  final String ownerName;

  @override
  State<OwnerDashboardView> createState() => _OwnerDashboardViewState();
}

class _OwnerDashboardViewState extends State<OwnerDashboardView> {
  bool _loading = true;
  Map<String, dynamic>? _data;

  static const _distColors = [
    TwColors.indigo700, // Tablets
    TwColors.violet500, // Capsules
    TwColors.cyan500,   // Syrups
    Color(0xFFF59E0B),  // Injections
    TwColors.emerald500,// Other
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await OwnerApiClient.instance.get('/api/owner/dashboard');
      if (mounted) setState(() => _data = res);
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return ListView(
        padding: const EdgeInsets.all(20),
        children: const [
          TwSkeleton(height: 152, borderRadius: 20),
          SizedBox(height: 16),
          TwSkeletonCardGrid(count: 5),
          SizedBox(height: 18),
          TwSkeletonList(rows: 5),
        ],
      );
    }

    final pharmacy = _data?['pharmacy'] as Map<String, dynamic>? ?? {};
    final stats = _data?['stats'] as Map<String, dynamic>? ?? {};
    final recentBills = _data?['recentBills'] as List<dynamic>? ?? [];
    final salesSeries = (_data?['salesSeries'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final distribution = (_data?['medicineDistribution'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    final currency = NumberFormat.currency(symbol: '₹', decimalDigits: 0);
    final updatedThisWeek = stats['updatedThisWeek'] == true;
    final subStatus = pharmacy['subdomain_status']?.toString() ?? 'PENDING';
    final slug = pharmacy['slug']?.toString() ?? '';
    final profileDone = pharmacy['profile_completed'] == true;
    final firstName = widget.ownerName.split(' ').first;

    final kpis = [
      _KpiItem(
        title: "Today's Sales",
        value: currency.format(stats['todaySales'] ?? 0),
        subtitle: '${stats['todayBillsCount'] ?? 0} bills today',
        badge: 'Today',
        badgeColor: TwColors.indigo800,
        badgeBg: TwColors.indigo50,
        accent: TwColors.indigo700,
        icon: Icons.trending_up_rounded,
        spark: const [8, 12, 10, 18, 15, 22, 26],
      ),
      _KpiItem(
        title: 'Medicines in Stock',
        value: '${stats['totalMedicines'] ?? 0}',
        subtitle: '${stats['totalUnitsInStock'] ?? 0} total units',
        badge: 'Catalog',
        badgeColor: TwColors.violet600,
        badgeBg: TwColors.violet50,
        accent: TwColors.violet600,
        icon: Icons.inventory_2_outlined,
        spark: const [10, 12, 14, 15, 19, 20, 22],
      ),
      _KpiItem(
        title: 'Low Stock Alerts',
        value: '${stats['lowStockCount'] ?? 0}',
        subtitle: 'Needs restocking',
        badge: 'Alert',
        badgeColor: TwColors.amber700,
        badgeBg: TwColors.amber50,
        accent: const Color(0xFFF59E0B),
        icon: Icons.warning_amber_rounded,
        spark: const [6, 9, 8, 12, 10, 11, 7],
      ),
      _KpiItem(
        title: 'Expiring Soon',
        value: '${stats['expiringSoonCount'] ?? 0}',
        subtitle: 'Check batches soon',
        badge: '30 days',
        badgeColor: TwColors.rose700,
        badgeBg: TwColors.rose50,
        accent: TwColors.rose600,
        icon: Icons.event_busy_outlined,
        spark: const [12, 10, 11, 8, 9, 7, 6],
      ),
      _KpiItem(
        title: 'Weekly Compliance',
        value: updatedThisWeek ? 'ON TRACK' : 'PENDING',
        subtitle: subStatus == 'ACTIVE' ? 'Subdomain LIVE' : 'Subdomain $subStatus',
        badge: updatedThisWeek ? 'Done' : 'Action',
        badgeColor: updatedThisWeek ? TwColors.emerald700 : TwColors.amber700,
        badgeBg: updatedThisWeek ? TwColors.emerald50 : TwColors.amber50,
        accent: updatedThisWeek ? TwColors.emerald500 : const Color(0xFFF59E0B),
        icon: Icons.verified_outlined,
        spark: const [5, 7, 8, 10, 11, 13, 15],
      ),
    ];

    final noScrollbar =
        ScrollConfiguration.of(context).copyWith(scrollbars: false);

    final isMobile = MediaQuery.sizeOf(context).width < 600;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: EdgeInsets.all(isMobile ? 14 : 20),
        children: [
          // 1. HERO BANNER (Sapphire-Indigo gradient)
          Container(
            decoration: BoxDecoration(
              gradient: TwColors.heroGradient,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x22172554),
                  blurRadius: 18,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  right: 22,
                  top: -12,
                  bottom: -12,
                  child: Transform.rotate(
                    angle: 0.45,
                    child: Icon(
                      Icons.local_pharmacy_rounded,
                      size: 165,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(24),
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
                              color: Colors.white.withValues(alpha: 0.22)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 4,
                              backgroundColor: profileDone
                                  ? const Color(0xFF34D399)
                                  : const Color(0xFFFBBF24),
                            ),
                            const SizedBox(width: 7),
                            Text(
                              profileDone
                                  ? '${pharmacy['name'] ?? 'Store'} operational'
                                  : 'Profile verification pending',
                              style: const TextStyle(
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
                          fontSize: 25,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.3,
                        ),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        'Track your medicine inventory, daily billing, expiry alerts, and weekly catalog updates.',
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.85),
                          fontSize: 13.5,
                        ),
                      ),
                      const SizedBox(height: 18),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: TwColors.indigo950,
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => widget.onNavigate(2),
                            icon: const Icon(Icons.receipt_long_rounded,
                                size: 17),
                            label: const Text('New Bill'),
                          ),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              backgroundColor:
                                  Colors.white.withValues(alpha: 0.14),
                              side: BorderSide(
                                  color: Colors.white.withValues(alpha: 0.3)),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 18, vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => widget.onNavigate(1),
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: const Text('Add Medicine'),
                          ),
                          if (subStatus == 'ACTIVE')
                            TextButton.icon(
                              style: TextButton.styleFrom(
                                  foregroundColor: Colors.white),
                              onPressed: () => launchUrl(
                                  Uri.parse('${ApiConfig.baseUrl}/p/$slug')),
                              icon: const Icon(Icons.public_rounded, size: 16),
                              label: Text('$slug.pharmahub.in'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // Alert banners (Profile Incomplete / Weekly Pending)
          if (!profileDone)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: TwColors.indigo50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: TwColors.indigo100),
              ),
              child: Row(
                children: [
                  const Icon(Icons.badge_outlined, color: TwColors.indigo700),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Complete your profile & upload encrypted license doc to unlock full access and your public subdomain.',
                      style: TextStyle(fontSize: 13),
                    ),
                  ),
                  ElevatedButton(
                    onPressed: () => widget.onNavigate(7),
                    child: const Text('Complete'),
                  ),
                ],
              ),
            ),

          if (!updatedThisWeek)
            Container(
              padding: const EdgeInsets.all(14),
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                color: TwColors.amber50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: TwColors.amber200),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded,
                      color: TwColors.amber600),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Weekly update pending! Please update your medicine stock records this week.',
                      style: TextStyle(fontSize: 13, color: TwColors.amber700),
                    ),
                  ),
                  TextButton(
                    onPressed: () => widget.onNavigate(1),
                    child: const Text('Update Now'),
                  ),
                ],
              ),
            ),

          // 2. 5 KPI CARDS (2-col compact grid on mobile!)
          LayoutBuilder(
            builder: (_, c) {
              final cols = c.maxWidth > 1180
                  ? 5
                  : c.maxWidth > 840
                      ? 3
                      : 2;
              final compact = cols == 2 && c.maxWidth < 540;
              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  crossAxisSpacing: compact ? 10 : 14,
                  mainAxisSpacing: compact ? 10 : 14,
                  mainAxisExtent: compact ? 132 : 156,
                ),
                itemCount: kpis.length,
                itemBuilder: (_, i) => _KpiCard(item: kpis[i], compact: compact),
              );
            },
          ),
          const SizedBox(height: 18),

          // 3. CHARTS ROW: Daily Sales Trend + OWN Pharmacy Medicine Distribution Donut
          LayoutBuilder(
            builder: (_, c) {
              final salesCard = Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Daily Sales Performance (Last 7 Days)',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: TwColors.slate900,
                        ),
                      ),
                      const Text(
                        'Billing revenue recorded across your pharmacy',
                        style:
                            TextStyle(fontSize: 12, color: TwColors.slate500),
                      ),
                      const SizedBox(height: 14),
                      LayoutBuilder(
                        builder: (_, mc) {
                          final miniTiles = [
                            _MiniMetric('Today',
                                currency.format(stats['todaySales'] ?? 0),
                                TwColors.indigo700),
                            _MiniMetric('Last 7 Days',
                                currency.format(stats['weekSalesTotal'] ?? 0),
                                TwColors.violet600),
                            _MiniMetric('Total Bills',
                                '${stats['totalBillsCount'] ?? 0}',
                                TwColors.cyan500),
                            _MiniMetric('Stock Units',
                                '${stats['totalUnitsInStock'] ?? 0}',
                                TwColors.emerald500),
                          ];
                          if (mc.maxWidth < 460) {
                            return GridView.count(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              crossAxisCount: 2,
                              crossAxisSpacing: 8,
                              mainAxisSpacing: 8,
                              childAspectRatio: 2.35,
                              children: miniTiles,
                            );
                          }
                          return Wrap(
                            spacing: 12,
                            runSpacing: 10,
                            children: miniTiles,
                          );
                        },
                      ),
                      const SizedBox(height: 16),
                      SalesAreaChart(series: salesSeries),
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
                        'Only your pharmacy medicines by type',
                        style:
                            TextStyle(fontSize: 12, color: TwColors.slate500),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: MedicineDonutChart(
                          totalCount:
                              (stats['totalMedicines'] as num?)?.toInt() ?? 0,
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
                                    color: TwColors.slate700,
                                  ),
                                ),
                              ),
                              Text(
                                '${seg['count']}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: TwColors.slate900,
                                ),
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

              if (c.maxWidth > 980) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 65, child: salesCard),
                    const SizedBox(width: 16),
                    Expanded(flex: 35, child: distCard),
                  ],
                );
              }
              return Column(
                children: [salesCard, const SizedBox(height: 16), distCard],
              );
            },
          ),
          const SizedBox(height: 18),

          // 4. BOTTOM CARD: Recent Daily Bills ONLY (NO Audit Logs card on Owner Dashboard!)
          SizedBox(
            height: 330,
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Recent Daily Bills',
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w700,
                            color: TwColors.slate900,
                          ),
                        ),
                        TextButton(
                          onPressed: () => widget.onNavigate(2),
                          child: const Text('View / New Bill'),
                        ),
                      ],
                    ),
                    const Divider(),
                    Expanded(
                      child: recentBills.isEmpty
                          ? const Center(
                              child: Text('No bills recorded yet.',
                                  style: TextStyle(color: TwColors.slate400)),
                            )
                          : ScrollConfiguration(
                              behavior: noScrollbar,
                              child: ListView.builder(
                                itemCount: recentBills.length,
                                itemBuilder: (_, i) {
                                  final b = recentBills[i];
                                  return ListTile(
                                    contentPadding: EdgeInsets.zero,
                                    leading: const CircleAvatar(
                                      backgroundColor: TwColors.indigo50,
                                      child: Icon(Icons.receipt_rounded,
                                          size: 18, color: TwColors.indigo700),
                                    ),
                                    title: Text(
                                      '${b['invoice_no']} — ${b['customer_name']}',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 13.5),
                                    ),
                                    subtitle: Text(
                                      '${b['bill_date']} • ${b['payment_method']}',
                                      style: const TextStyle(
                                          fontSize: 12,
                                          color: TwColors.slate500),
                                    ),
                                    trailing: Text(
                                      '₹${b['total_amount']}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 14,
                                        color: TwColors.indigo800,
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
          ),
        ],
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.item, this.compact = false});
  final _KpiItem item;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(compact ? 14 : 18),
        border: Border.all(color: TwColors.slate200),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 3, color: item.accent),
          Expanded(
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 11 : 16,
                compact ? 9 : 12,
                compact ? 11 : 16,
                compact ? 6 : 8,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: EdgeInsets.all(compact ? 5 : 6),
                        decoration: BoxDecoration(
                          color: item.accent.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(item.icon,
                            size: compact ? 14 : 16, color: item.accent),
                      ),
                      Container(
                        padding: EdgeInsets.symmetric(
                            horizontal: compact ? 6 : 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: item.badgeBg,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          item.badge,
                          style: TextStyle(
                            fontSize: compact ? 9.5 : 10,
                            fontWeight: FontWeight.w700,
                            color: item.badgeColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: compact ? 6 : 8),
                  Text(
                    item.title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: compact ? 10.5 : 11.5,
                      color: TwColors.slate500,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      item.value,
                      style: TextStyle(
                        fontSize: compact ? 18 : 21,
                        fontWeight: FontWeight.w800,
                        color: TwColors.slate900,
                      ),
                    ),
                  ),
                  Text(
                    item.subtitle,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: compact ? 9.5 : 10.5,
                        color: TwColors.slate400),
                  ),
                  const Spacer(),
                  SizedBox(
                    height: compact ? 16 : 22,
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
