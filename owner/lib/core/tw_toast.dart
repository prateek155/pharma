import 'dart:async';
import 'package:flutter/material.dart';
import 'tw_theme.dart';

enum TwToastType { info, success, warning, error }

/// Theme-matched top-left floating notification / alert toast (5–10s auto-close + X button).
class TwToast {
  TwToast._();

  static OverlayEntry? _overlayEntry;
  static final List<_ToastData> _items = [];
  static int _idCounter = 0;

  static void show(
    BuildContext context,
    String message, {
    TwToastType type = TwToastType.info,
    String? title,
    Duration duration = const Duration(seconds: 6),
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;

    // Clamp display duration strictly within 5–10s as requested.
    final ms = duration.inMilliseconds.clamp(5000, 10000);
    final safeDuration = Duration(milliseconds: ms);

    final id = ++_idCounter;
    final data = _ToastData(
      id: id,
      message: message,
      title: title,
      type: type,
      duration: safeDuration,
      actionLabel: actionLabel,
      onAction: onAction,
    );

    _items.insert(0, data);
    if (_items.length > 3) {
      final oldest = _items.removeLast();
      oldest.timer?.cancel();
    }

    data.timer = Timer(safeDuration, () => dismiss(id));

    if (_overlayEntry == null) {
      _overlayEntry = OverlayEntry(
        builder: (_) => _ToastOverlayStack(
          items: List.unmodifiable(_items),
          onDismiss: dismiss,
        ),
      );
      overlay.insert(_overlayEntry!);
    } else {
      _overlayEntry!.markNeedsBuild();
    }
  }

  static void success(BuildContext context, String message, {String? title}) =>
      show(context, message, type: TwToastType.success, title: title);

  static void error(BuildContext context, String message, {String? title}) =>
      show(context, message,
          type: TwToastType.error,
          title: title,
          duration: const Duration(seconds: 7));

  static void warning(BuildContext context, String message, {String? title}) =>
      show(context, message, type: TwToastType.warning, title: title);

  static void info(
    BuildContext context,
    String message, {
    String? title,
    String? actionLabel,
    VoidCallback? onAction,
    Duration duration = const Duration(seconds: 6),
  }) =>
      show(
        context,
        message,
        type: TwToastType.info,
        title: title,
        duration: duration,
        actionLabel: actionLabel,
        onAction: onAction,
      );

  static void dismiss(int id) {
    final idx = _items.indexWhere((e) => e.id == id);
    if (idx == -1) return;
    _items[idx].timer?.cancel();
    _items.removeAt(idx);
    if (_items.isEmpty) {
      _overlayEntry?.remove();
      _overlayEntry = null;
    } else {
      _overlayEntry?.markNeedsBuild();
    }
  }
}

class _ToastData {
  _ToastData({
    required this.id,
    required this.message,
    required this.type,
    required this.duration,
    this.title,
    this.actionLabel,
    this.onAction,
  });

  final int id;
  final String message;
  final String? title;
  final TwToastType type;
  final Duration duration;
  final String? actionLabel;
  final VoidCallback? onAction;
  Timer? timer;
}

class _ToastOverlayStack extends StatelessWidget {
  const _ToastOverlayStack({
    required this.items,
    required this.onDismiss,
  });

  final List<_ToastData> items;
  final ValueChanged<int> onDismiss;

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final topInset = MediaQuery.paddingOf(context).top;
    final maxW = (screenWidth - 32).clamp(240.0, 390.0);

    return Positioned(
      top: topInset + 12,
      left: 16,
      width: maxW,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: items
              .map(
                (item) => Padding(
                  key: ValueKey('tw-toast-${item.id}'),
                  padding: const EdgeInsets.only(bottom: 10),
                  child: _ToastCard(
                    data: item,
                    onDismiss: () => onDismiss(item.id),
                  ),
                ),
              )
              .toList(),
        ),
      ),
    );
  }
}

class _ToastCard extends StatefulWidget {
  const _ToastCard({required this.data, required this.onDismiss});
  final _ToastData data;
  final VoidCallback onDismiss;

  @override
  State<_ToastCard> createState() => _ToastCardState();
}

class _ToastCardState extends State<_ToastCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _progress;

  @override
  void initState() {
    super.initState();
    _progress = AnimationController(
      vsync: this,
      duration: widget.data.duration,
    )..forward();
  }

  @override
  void dispose() {
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (accent, softBg, border, icon, defaultTitle) =
        switch (widget.data.type) {
      TwToastType.success => (
          TwColors.emerald600,
          TwColors.emerald50,
          TwColors.emerald200,
          Icons.check_circle_rounded,
          'Success',
        ),
      TwToastType.error => (
          TwColors.rose600,
          TwColors.rose50,
          TwColors.rose200,
          Icons.error_rounded,
          'Alert',
        ),
      TwToastType.warning => (
          TwColors.amber600,
          TwColors.amber50,
          TwColors.amber200,
          Icons.warning_amber_rounded,
          'Notice',
        ),
      TwToastType.info => (
          TwColors.indigo700,
          TwColors.indigo50,
          TwColors.indigo100,
          Icons.notifications_active_rounded,
          'Notification',
        ),
    };

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Opacity(
        opacity: v,
        child: Transform.translate(
          offset: Offset(-24 * (1 - v), 0),
          child: child,
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: border),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1F0F172A),
              blurRadius: 20,
              offset: Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 4, color: accent),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(12, 11, 6, 11),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: softBg,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(icon, size: 18, color: accent),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  widget.data.title ?? defaultTitle,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  widget.data.message,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: TwColors.slate800,
                                    height: 1.35,
                                  ),
                                ),
                                if (widget.data.actionLabel != null &&
                                    widget.data.onAction != null) ...[
                                  const SizedBox(height: 6),
                                  InkWell(
                                    onTap: () {
                                      widget.data.onAction!();
                                      widget.onDismiss();
                                    },
                                    child: Text(
                                      widget.data.actionLabel!,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                        color: accent,
                                        decoration: TextDecoration.underline,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            constraints: const BoxConstraints(
                                minWidth: 28, minHeight: 28),
                            padding: const EdgeInsets.all(4),
                            iconSize: 16,
                            color: TwColors.slate400,
                            hoverColor: TwColors.slate100,
                            onPressed: widget.onDismiss,
                            icon: const Icon(Icons.close_rounded),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            AnimatedBuilder(
              animation: _progress,
              builder: (_, __) => LinearProgressIndicator(
                value: 1.0 - _progress.value,
                minHeight: 2.5,
                backgroundColor: TwColors.slate100,
                valueColor: AlwaysStoppedAnimation<Color>(
                    accent.withValues(alpha: 0.7)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
