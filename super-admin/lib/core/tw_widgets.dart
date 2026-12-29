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

/// Attached same-width rounded dropdown matching the top-bar account menu style.
class TwDropdown<T> extends StatefulWidget {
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
  State<TwDropdown<T>> createState() => _TwDropdownState<T>();
}

class _TwDropdownState<T> extends State<TwDropdown<T>> {
  final LayerLink _link = LayerLink();
  final GlobalKey _triggerKey = GlobalKey();
  OverlayEntry? _entry;
  bool _open = false;

  void _toggle() {
    if (_open) {
      _close();
    } else {
      _show();
    }
  }

  void _close() {
    _entry?.remove();
    _entry = null;
    if (mounted && _open) setState(() => _open = false);
  }

  void _show() {
    final box = _triggerKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final size = box.size;
    final menuHeight = (widget.items.length * 42.0).clamp(42.0, 260.0);

    _entry = OverlayEntry(
      builder: (_) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _close,
            ),
          ),
          CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: Offset(0, size.height - 1),
            child: Material(
              color: Colors.transparent,
              child: Container(
                width: size.width,
                constraints: BoxConstraints(maxHeight: menuHeight),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius:
                      BorderRadius.vertical(bottom: Radius.circular(14)),
                  border: Border(
                    left: BorderSide(color: TwColors.slate200),
                    right: BorderSide(color: TwColors.slate200),
                    bottom: BorderSide(color: TwColors.slate200),
                    top: BorderSide(color: TwColors.slate100),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x180F172A),
                      blurRadius: 16,
                      offset: Offset(0, 10),
                    ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: ListView.separated(
                  padding: EdgeInsets.zero,
                  shrinkWrap: true,
                  itemCount: widget.items.length,
                  separatorBuilder: (_, __) =>
                      const Divider(height: 1, color: TwColors.slate100),
                  itemBuilder: (_, i) {
                    final item = widget.items[i];
                    final selected = item.value == widget.value;
                    return _TwDropdownOptionRow(
                      selected: selected,
                      child: item.child,
                      onTap: () {
                        _close();
                        widget.onChanged(item.value);
                      },
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_entry!);
    setState(() => _open = true);
  }

  @override
  void dispose() {
    _entry?.remove();
    _entry = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final selectedItem = widget.items.cast<DropdownMenuItem<T>?>().firstWhere(
          (i) => i?.value == widget.value,
          orElse: () => widget.items.isNotEmpty ? widget.items.first : null,
        );

    final control = CompositedTransformTarget(
      link: _link,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _toggle,
          child: Container(
            key: _triggerKey,
            height: 42,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: _open
                  ? const BorderRadius.vertical(top: Radius.circular(14))
                  : BorderRadius.circular(14),
              border: _open
                  ? const Border(
                      top: BorderSide(color: TwColors.slate200),
                      left: BorderSide(color: TwColors.slate200),
                      right: BorderSide(color: TwColors.slate200),
                    )
                  : Border.all(color: TwColors.slate200),
              boxShadow: _open
                  ? const []
                  : const [
                      BoxShadow(
                        color: Color(0x0A0F1E3A),
                        blurRadius: 8,
                        offset: Offset(0, 2),
                      ),
                    ],
            ),
            child: Row(
              mainAxisSize:
                  widget.width != null ? MainAxisSize.max : MainAxisSize.min,
              children: [
                if (widget.width != null)
                  Expanded(
                    child: DefaultTextStyle(
                      style: const TextStyle(
                        color: TwColors.navy900,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      overflow: TextOverflow.ellipsis,
                      child: selectedItem?.child ?? const SizedBox.shrink(),
                    ),
                  )
                else
                  DefaultTextStyle(
                    style: const TextStyle(
                      color: TwColors.navy900,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                    child: selectedItem?.child ?? const SizedBox.shrink(),
                  ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: _open ? 0.5 : 0.0,
                  duration: const Duration(milliseconds: 160),
                  child: Icon(widget.icon, color: TwColors.slate500, size: 19),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (widget.label == null) {
      return widget.width != null
          ? SizedBox(width: widget.width, child: control)
          : control;
    }

    return SizedBox(
      width: widget.width,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 4),
            child: Text(
              widget.label!,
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

class _TwDropdownOptionRow extends StatefulWidget {
  const _TwDropdownOptionRow({
    required this.selected,
    required this.child,
    required this.onTap,
  });

  final bool selected;
  final Widget child;
  final VoidCallback onTap;

  @override
  State<_TwDropdownOptionRow> createState() => _TwDropdownOptionRowState();
}

class _TwDropdownOptionRowState extends State<_TwDropdownOptionRow> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final bg = _hovered
        ? TwColors.teal50
        : widget.selected
            ? const Color(0xFFF3FAF9)
            : Colors.white;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 110),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          color: bg,
          child: Row(
            children: [
              Expanded(
                child: DefaultTextStyle(
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight:
                        widget.selected ? FontWeight.w700 : FontWeight.w500,
                    color: (widget.selected || _hovered)
                        ? TwColors.teal700
                        : TwColors.slate800,
                  ),
                  overflow: TextOverflow.ellipsis,
                  child: widget.child,
                ),
              ),
              if (widget.selected)
                const Icon(Icons.check_rounded,
                    size: 15, color: TwColors.teal700),
            ],
          ),
        ),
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
