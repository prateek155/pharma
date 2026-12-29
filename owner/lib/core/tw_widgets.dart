import 'package:flutter/material.dart';
import 'tw_theme.dart';

class TwSkeleton extends StatefulWidget {
  const TwSkeleton({
    super.key,
    this.width = double.infinity,
    this.height = 16,
    this.borderRadius = 8,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  State<TwSkeleton> createState() => _TwSkeletonState();
}

class _TwSkeletonState extends State<TwSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final shift = (_controller.value * 2) - 1;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment(-1.5 + shift, 0),
              end: Alignment(1.5 + shift, 0),
              colors: const [
                TwColors.slate200,
                TwColors.slate100,
                TwColors.slate200,
              ],
            ),
          ),
        );
      },
    );
  }
}

class TwSkeletonCardGrid extends StatelessWidget {
  const TwSkeletonCardGrid({super.key, this.count = 5});
  final int count;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final cols = c.maxWidth > 1100
            ? 5
            : c.maxWidth > 820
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
            mainAxisExtent: 120,
          ),
          itemCount: count,
          itemBuilder: (_, __) => Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: TwColors.slate200),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TwSkeleton(width: 100, height: 12),
                TwSkeleton(width: 68, height: 24),
                TwSkeleton(width: 130, height: 10),
              ],
            ),
          ),
        );
      },
    );
  }
}

class TwSkeletonList extends StatelessWidget {
  const TwSkeletonList({super.key, this.rows = 6});
  final int rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TwColors.slate200),
      ),
      child: Column(
        children: List.generate(
          rows,
          (i) => Padding(
            padding: EdgeInsets.only(bottom: i == rows - 1 ? 0 : 12),
            child: const TwSkeleton(height: 40, borderRadius: 10),
          ),
        ),
      ),
    );
  }
}

class TwSkeletonTable extends StatelessWidget {
  const TwSkeletonTable({super.key, this.rows = 6});
  final int rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TwColors.slate200),
      ),
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: 14),
            child: Row(
              children: [
                Expanded(flex: 2, child: TwSkeleton(height: 12)),
                SizedBox(width: 14),
                Expanded(flex: 2, child: TwSkeleton(height: 12)),
                SizedBox(width: 14),
                Expanded(flex: 3, child: TwSkeleton(height: 12)),
                SizedBox(width: 14),
                Expanded(child: TwSkeleton(height: 12)),
                SizedBox(width: 14),
                Expanded(child: TwSkeleton(height: 12)),
              ],
            ),
          ),
          ...List.generate(
            rows,
            (i) => Padding(
              padding: EdgeInsets.only(bottom: i == rows - 1 ? 0 : 12),
              child: const TwSkeleton(height: 40, borderRadius: 10),
            ),
          ),
        ],
      ),
    );
  }
}

class TwBadge extends StatelessWidget {
  const TwBadge({
    super.key,
    required this.label,
    this.color = TwColors.indigo800,
    this.bg = TwColors.indigo50,
    this.border = TwColors.indigo100,
  });

  final String label;
  final Color color;
  final Color bg;
  final Color border;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border),
      ),
      child: Text(
        label,
        style: TextStyle(color: color, fontSize: 11, fontWeight: FontWeight.w600),
      ),
    );
  }
}

/// Full-width DataTable eliminating right-side blank white space on wide screens.
class TwFullWidthDataTable extends StatelessWidget {
  const TwFullWidthDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.dataRowMinHeight = 56,
    this.dataRowMaxHeight = 72,
  });

  final List<DataColumn> columns;
  final List<DataRow> rows;
  final double dataRowMinHeight;
  final double dataRowMaxHeight;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 600;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              headingRowColor: const WidgetStatePropertyAll(Color(0xFFF6F8FC)),
              headingRowHeight: compact ? 42 : 48,
              headingTextStyle: TextStyle(
                fontSize: compact ? 10.5 : 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
                color: TwColors.slate500,
              ),
              dataRowMinHeight: compact ? 48 : dataRowMinHeight,
              dataRowMaxHeight: compact ? 64 : dataRowMaxHeight,
              horizontalMargin: compact ? 12 : 20,
              columnSpacing: compact ? 14 : 22,
              columns: columns,
              rows: rows,
            ),
          ),
        );
      },
    );
  }
}

/// Polished rounded dropdown matching the Owner Sapphire/Indigo palette.
class TwDropdown<T> extends StatelessWidget {
  const TwDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.width,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final control = Container(
      height: 40,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: TwColors.slate200),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: width != null,
          borderRadius: BorderRadius.circular(14),
          dropdownColor: Colors.white,
          elevation: 6,
          icon: const Icon(Icons.keyboard_arrow_down_rounded,
              color: TwColors.indigo700, size: 20),
          style: const TextStyle(
            color: TwColors.slate900,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );
    return width != null ? SizedBox(width: width, child: control) : control;
  }
}
