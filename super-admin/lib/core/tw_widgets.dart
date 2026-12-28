import 'package:flutter/material.dart';
import 'tw_theme.dart';

/// Fast shimmer skeleton loaders used across every PharmaHub screen.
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
  const TwSkeletonCardGrid({super.key, this.count = 4});
  final int count;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cols = constraints.maxWidth > 1000
            ? 4
            : constraints.maxWidth > 600
                ? 2
                : 1;
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: cols,
            crossAxisSpacing: 16,
            mainAxisSpacing: 16,
            mainAxisExtent: 112,
          ),
          itemCount: count,
          itemBuilder: (_, __) => Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: TwColors.slate200),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                TwSkeleton(width: 110, height: 12),
                TwSkeleton(width: 72, height: 26),
                TwSkeleton(width: 140, height: 10),
              ],
            ),
          ),
        );
      },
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
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: TwColors.slate200),
      ),
      child: Column(
        children: List.generate(
          rows,
          (i) => Padding(
            padding: EdgeInsets.only(bottom: i == rows - 1 ? 0 : 12),
            child: const TwSkeleton(height: 36, borderRadius: 10),
          ),
        ),
      ),
    );
  }
}

class TwBadge extends StatelessWidget {
  const TwBadge({
    super.key,
    required this.label,
    this.color = TwColors.emerald700,
    this.bg = TwColors.emerald50,
    this.border = TwColors.emerald200,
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
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Polished rounded dropdown with soft blue border & rounded popup menu.
class TwDropdown<T> extends StatelessWidget {
  const TwDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.label,
    this.width,
    this.icon = Icons.keyboard_arrow_down_rounded,
  });

  final T value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?> onChanged;
  final String? label;
  final double? width;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final control = Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: TwColors.slate200),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A0F1E3A),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: width != null,
          borderRadius: BorderRadius.circular(14),
          dropdownColor: Colors.white,
          elevation: 6,
          icon: Icon(icon, color: TwColors.blue600, size: 20),
          style: const TextStyle(
            color: TwColors.navy900,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
          items: items,
          onChanged: onChanged,
        ),
      ),
    );

    if (label == null) {
      return width != null ? SizedBox(width: width, child: control) : control;
    }

    return SizedBox(
      width: width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text(
              label!,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: TwColors.slate500,
              ),
            ),
          ),
          control,
        ],
      ),
    );
  }
}

/// Wraps a DataTable so it ALWAYS stretches 100% edge-to-edge inside its Card
/// (eliminating blank white space on the right) while still scrolling cleanly on narrow screens.
class TwFullWidthDataTable extends StatelessWidget {
  const TwFullWidthDataTable({
    super.key,
    required this.columns,
    required this.rows,
    this.dataRowMinHeight = 56,
    this.dataRowMaxHeight = 72,
    this.columnSpacing = 24,
    this.horizontalMargin = 20,
  });

  final List<DataColumn> columns;
  final List<DataRow> rows;
  final double dataRowMinHeight;
  final double dataRowMaxHeight;
  final double columnSpacing;
  final double horizontalMargin;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: ConstrainedBox(
            constraints: BoxConstraints(minWidth: constraints.maxWidth),
            child: DataTable(
              headingRowColor: const WidgetStatePropertyAll(Color(0xFFF8FAFC)),
              headingTextStyle: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.6,
                color: TwColors.slate500,
              ),
              dataRowMinHeight: dataRowMinHeight,
              dataRowMaxHeight: dataRowMaxHeight,
              columnSpacing: columnSpacing,
              horizontalMargin: horizontalMargin,
              columns: columns,
              rows: rows,
            ),
          ),
        );
      },
    );
  }
}

/// Reusable rounded Pagination bar with 20 / 50 per page options.
/// Set `embedded: true` to sit cleanly inside a unified table Card without extra borders.
class TwPaginationBar extends StatelessWidget {
  const TwPaginationBar({
    super.key,
    required this.page,
    required this.totalPages,
    required this.totalItems,
    required this.limit,
    required this.onPageChanged,
    required this.onLimitChanged,
    this.embedded = false,
  });

  final int page;
  final int totalPages;
  final int totalItems;
  final int limit;
  final ValueChanged<int> onPageChanged;
  final ValueChanged<int> onLimitChanged;
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final start = totalItems == 0 ? 0 : ((page - 1) * limit) + 1;
    final end = (page * limit) > totalItems ? totalItems : (page * limit);

    return Container(
      margin: embedded ? EdgeInsets.zero : const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      decoration: embedded
          ? const BoxDecoration(
              color: Color(0xFFFAFCFE),
              border: Border(top: BorderSide(color: TwColors.slate200)),
            )
          : BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: TwColors.slate200),
            ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          Text(
            'Showing $start–$end of $totalItems records',
            style: const TextStyle(
              fontSize: 12.5,
              color: TwColors.slate600,
              fontWeight: FontWeight.w500,
            ),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              const Text(
                'Per page:',
                style: TextStyle(fontSize: 12, color: TwColors.slate500),
              ),
              TwDropdown<int>(
                value: limit == 50 ? 50 : 20,
                items: const [
                  DropdownMenuItem(value: 20, child: Text('20')),
                  DropdownMenuItem(value: 50, child: Text('50')),
                ],
                onChanged: (v) {
                  if (v != null && v != limit) onLimitChanged(v);
                },
              ),
              OutlinedButton.icon(
                onPressed: page > 1 ? () => onPageChanged(page - 1) : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 18),
                label: const Text('Prev'),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: TwColors.teal50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: TwColors.teal100),
                ),
                child: Text(
                  'Page $page / $totalPages',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: TwColors.teal700,
                  ),
                ),
              ),
              OutlinedButton.icon(
                onPressed: page < totalPages ? () => onPageChanged(page + 1) : null,
                label: const Text('Next'),
                icon: const Icon(Icons.chevron_right_rounded, size: 18),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
