import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../core/tw_theme.dart';

/// Smooth mini sparkline painter used inside the Dashboard KPI cards.
class MiniSparklinePainter extends CustomPainter {
  MiniSparklinePainter({required this.color, required this.points});
  final Color color;
  final List<double> points;

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final minV = points.reduce(math.min);
    final maxV = points.reduce(math.max);
    final span = (maxV - minV).abs() < 0.001 ? 1.0 : (maxV - minV);

    final path = Path();
    final fillPath = Path();

    Offset pt(int i) {
      final x = (i / (points.length - 1)) * size.width;
      final norm = (points[i] - minV) / span;
      final y = size.height - (norm * (size.height * 0.72) + size.height * 0.14);
      return Offset(x, y);
    }

    final first = pt(0);
    path.moveTo(first.dx, first.dy);
    fillPath.moveTo(first.dx, size.height);
    fillPath.lineTo(first.dx, first.dy);

    for (int i = 0; i < points.length - 1; i++) {
      final p0 = pt(i);
      final p1 = pt(i + 1);
      final cx = (p0.dx + p1.dx) / 2;
      path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
      fillPath.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    final last = pt(points.length - 1);
    fillPath.lineTo(last.dx, size.height);
    fillPath.close();

    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [color.withValues(alpha: 0.20), color.withValues(alpha: 0.0)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      path,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant MiniSparklinePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.points != points;
}

/// Smooth curved Monthly Subscription Revenue area chart.
class RevenueAreaChart extends StatelessWidget {
  const RevenueAreaChart({super.key, required this.series});
  final List<Map<String, dynamic>> series;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 220,
      width: double.infinity,
      child: CustomPaint(
        painter: _RevenueAreaPainter(series: series),
      ),
    );
  }
}

class _RevenueAreaPainter extends CustomPainter {
  _RevenueAreaPainter({required this.series});
  final List<Map<String, dynamic>> series;

  @override
  void paint(Canvas canvas, Size size) {
    if (series.isEmpty) return;

    const leftPad = 46.0;
    const rightPad = 14.0;
    const topPad = 14.0;
    const bottomPad = 28.0;
    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;
    if (chartW <= 0 || chartH <= 0) return;

    final values = series
        .map((e) => (e['paidAmount'] as num?)?.toDouble() ?? 0.0)
        .toList();
    final rawMax = values.reduce(math.max);
    final maxVal = rawMax <= 0 ? 1000.0 : rawMax * 1.25;

    final gridPaint = Paint()
      ..color = TwColors.slate200
      ..strokeWidth = 1;

    // Horizontal grid lines + Y axis labels
    const steps = 4;
    for (int i = 0; i <= steps; i++) {
      final y = topPad + (chartH * i / steps);
      canvas.drawLine(Offset(leftPad, y), Offset(size.width - rightPad, y), gridPaint);

      final v = maxVal * (1 - i / steps);
      final label = v >= 1000 ? '₹${(v / 1000).toStringAsFixed(1)}k' : '₹${v.round()}';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(fontSize: 10, color: TwColors.slate400),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(leftPad - tp.width - 8, y - tp.height / 2));
    }

    Offset pt(int i) {
      final x = series.length == 1
          ? leftPad + chartW / 2
          : leftPad + (i / (series.length - 1)) * chartW;
      final norm = (values[i] / maxVal).clamp(0.0, 1.0);
      final y = topPad + chartH - norm * chartH;
      return Offset(x, y);
    }

    final line = Path();
    final area = Path();
    final first = pt(0);
    line.moveTo(first.dx, first.dy);
    area.moveTo(first.dx, topPad + chartH);
    area.lineTo(first.dx, first.dy);

    for (int i = 0; i < series.length - 1; i++) {
      final p0 = pt(i);
      final p1 = pt(i + 1);
      final cx = (p0.dx + p1.dx) / 2;
      line.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
      area.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
    }

    final last = pt(series.length - 1);
    area.lineTo(last.dx, topPad + chartH);
    area.close();

    canvas.drawPath(
      area,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x552563EB), Color(0x0D0D9488)],
        ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH)),
    );

    canvas.drawPath(
      line,
      Paint()
        ..shader = const LinearGradient(
          colors: [TwColors.teal600, TwColors.blue600],
        ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.8
        ..strokeCap = StrokeCap.round,
    );

    // Data point dots + X-axis month labels
    for (int i = 0; i < series.length; i++) {
      final p = pt(i);
      canvas.drawCircle(p, 4.2, Paint()..color = Colors.white);
      canvas.drawCircle(
        p,
        3.2,
        Paint()..color = i == series.length - 1 ? TwColors.blue600 : TwColors.teal600,
      );

      final label = series[i]['label']?.toString() ?? '';
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: const TextStyle(
            fontSize: 10.5,
            color: TwColors.slate500,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(p.dx - tp.width / 2, topPad + chartH + 8));
    }
  }

  @override
  bool shouldRepaint(covariant _RevenueAreaPainter oldDelegate) =>
      oldDelegate.series != series;
}

/// Donut / Circle ring chart for Medicine Distribution (Tablets, Capsules, Syrups, Injections, Other).
class MedicineDonutChart extends StatelessWidget {
  const MedicineDonutChart({
    super.key,
    required this.totalCount,
    required this.segments,
    required this.colors,
  });

  final int totalCount;
  final List<Map<String, dynamic>> segments;
  final List<Color> colors;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 176,
      height: 176,
      child: Stack(
        alignment: Alignment.center,
        children: [
          CustomPaint(
            size: const Size(176, 176),
            painter: _DonutPainter(segments: segments, colors: colors),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Total Medicines',
                style: TextStyle(fontSize: 11, color: TwColors.slate500),
              ),
              const SizedBox(height: 2),
              Text(
                '$totalCount',
                style: const TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: TwColors.slate900,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DonutPainter extends CustomPainter {
  _DonutPainter({required this.segments, required this.colors});
  final List<Map<String, dynamic>> segments;
  final List<Color> colors;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 24.0;
    final rect = Offset(stroke / 2, stroke / 2) &
        Size(size.width - stroke, size.height - stroke);

    final total = segments.fold<double>(
      0,
      (sum, s) => sum + ((s['count'] as num?)?.toDouble() ?? 0),
    );

    if (total <= 0) {
      canvas.drawArc(
        rect,
        0,
        math.pi * 2,
        false,
        Paint()
          ..color = TwColors.slate200
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke,
      );
      return;
    }

    double startAngle = -math.pi / 2;
    const gap = 0.04;
    for (int i = 0; i < segments.length; i++) {
      final count = (segments[i]['count'] as num?)?.toDouble() ?? 0;
      if (count <= 0) continue;
      final sweep = (count / total) * (math.pi * 2);
      final paint = Paint()
        ..color = colors[i % colors.length]
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.butt;
      canvas.drawArc(rect, startAngle + gap / 2, math.max(0.02, sweep - gap), false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _DonutPainter oldDelegate) =>
      oldDelegate.segments != segments;
}
