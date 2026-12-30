import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/clinic_theme.dart';

const kClinicChartPalette = <Color>[
  Color(0xFF0F766E), // Deep Teal
  Color(0xFF0284C7), // Sky Blue
  Color(0xFF6366F1), // Indigo
  Color(0xFF059669), // Emerald
  Color(0xFFD97706), // Amber
  Color(0xFFE11D48), // Rose
  Color(0xFF7C3AED), // Violet
];

/// Crisp animated-style Donut Circle Chart showing Service Distribution by Category.
class ServiceDistributionDonut extends StatelessWidget {
  const ServiceDistributionDonut({
    super.key,
    required this.distribution,
    required this.totalServices,
    this.compact = false,
  });

  final List<Map<String, dynamic>> distribution;
  final int totalServices;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (distribution.isEmpty || totalServices == 0) {
      return SizedBox(
        height: compact ? 140 : 180,
        child: const Center(
          child: Text(
            'Add services or use Bulk Import to view category distribution.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: ClinicColors.muted),
          ),
        ),
      );
    }

    final chartSize = compact ? 116.0 : 168.0;
    final donut = SizedBox(
      width: chartSize,
      height: chartSize,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: Size(chartSize, chartSize),
            painter: _DonutPainter(
              values: distribution
                  .map((e) => (e['count'] as num?)?.toDouble() ?? 0)
                  .toList(),
              colors: List.generate(
                distribution.length,
                (i) => kClinicChartPalette[i % kClinicChartPalette.length],
              ),
              strokeWidth: compact ? 16 : 24,
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '$totalServices',
                style: TextStyle(
                  fontSize: compact ? 20 : 28,
                  fontWeight: FontWeight.w900,
                  color: ClinicColors.navy,
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                'Services',
                style: TextStyle(
                  fontSize: compact ? 9.5 : 11,
                  color: ClinicColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final legend = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: List.generate(distribution.length.clamp(0, 6), (i) {
        final row = distribution[i];
        final color = kClinicChartPalette[i % kClinicChartPalette.length];
        final count = (row['count'] as num?)?.toInt() ?? 0;
        final pct = (row['percent'] as num?)?.toInt() ??
            (totalServices > 0 ? ((count / totalServices) * 100).round() : 0);
        return Padding(
          padding: EdgeInsets.only(bottom: compact ? 5 : 8),
          child: Row(
            children: [
              Container(
                width: compact ? 8 : 10,
                height: compact ? 8 : 10,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  row['category']?.toString() ?? 'Other',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: compact ? 11 : 12.5,
                    fontWeight: FontWeight.w600,
                    color: ClinicColors.navy,
                  ),
                ),
              ),
              Text(
                '$count',
                style: TextStyle(
                  fontSize: compact ? 11 : 12.5,
                  fontWeight: FontWeight.w800,
                  color: ClinicColors.navy,
                ),
              ),
              const SizedBox(width: 8),
              SizedBox(
                width: compact ? 32 : 38,
                child: Text(
                  '$pct%',
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    fontSize: compact ? 10.5 : 11.5,
                    color: ClinicColors.muted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      }),
    );

    if (compact) {
      return Row(
        children: [
          donut,
          const SizedBox(width: 14),
          Expanded(child: legend),
        ],
      );
    }

    return LayoutBuilder(builder: (_, c) {
      if (c.maxWidth > 420) {
        return Row(
          children: [
            donut,
            const SizedBox(width: 24),
            Expanded(child: legend),
          ],
        );
      }
      return Column(
        children: [
          donut,
          const SizedBox(height: 18),
          legend,
        ],
      );
    });
  }
}

class _DonutPainter extends CustomPainter {
  const _DonutPainter({
    required this.values,
    required this.colors,
    required this.strokeWidth,
  });

  final List<double> values;
  final List<Color> colors;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final total = values.fold<double>(0, (s, v) => s + v);
    if (total <= 0) return;

    final rect = Offset(strokeWidth / 2, strokeWidth / 2) &
        Size(size.width - strokeWidth, size.height - strokeWidth);
    final gap = values.length > 1 ? 0.045 : 0.0;
    double start = -math.pi / 2;

    for (var i = 0; i < values.length; i++) {
      final sweep = (values[i] / total) * (2 * math.pi);
      if (sweep <= 0) continue;
      final paint = Paint()
        ..color = colors[i]
        ..style = PaintingStyle.stroke
        ..strokeWidth = strokeWidth
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(
        rect,
        start + gap / 2,
        math.max(0.02, sweep - gap),
        false,
        paint,
      );
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.values != values || oldDelegate.colors != colors;
}

/// Soft shimmer skeleton box matching PharmaHub loading polish.
class ClinicSkeletonBox extends StatefulWidget {
  const ClinicSkeletonBox({
    super.key,
    required this.height,
    this.width,
    this.radius = 12,
  });

  final double height;
  final double? width;
  final double radius;

  @override
  State<ClinicSkeletonBox> createState() => _ClinicSkeletonBoxState();
}

class _ClinicSkeletonBoxState extends State<ClinicSkeletonBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: Tween<double>(begin: 0.45, end: 0.95).animate(_ctrl),
      child: Container(
        height: widget.height,
        width: widget.width,
        decoration: BoxDecoration(
          color: const Color(0xFFE2ECF0),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    );
  }
}

class ClinicSkeletonDashboard extends StatelessWidget {
  const ClinicSkeletonDashboard({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const ClinicSkeletonBox(height: 82, radius: 18),
        const SizedBox(height: 16),
        LayoutBuilder(builder: (_, c) {
          final cols = c.maxWidth > 900 ? 3 : 2;
          return GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: cols,
              crossAxisSpacing: 14,
              mainAxisSpacing: 14,
              mainAxisExtent: 102,
            ),
            itemCount: 6,
            itemBuilder: (_, __) => const ClinicSkeletonBox(height: 102, radius: 16),
          );
        }),
        const SizedBox(height: 16),
        const ClinicSkeletonBox(height: 220, radius: 18),
      ],
    );
  }
}
