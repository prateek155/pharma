import 'dart:async';

/// Reusable debounce helper for Super Admin search inputs & live API queries.
/// Delays execution until the user stops typing for [delay] (default 300ms),
/// reducing unnecessary backend/DB requests across large tables.
class TwDebouncer {
  TwDebouncer({this.delay = const Duration(milliseconds: 300)});

  final Duration delay;
  Timer? _timer;

  void run(void Function() action) {
    _timer?.cancel();
    _timer = Timer(delay, action);
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
  }

  void dispose() => cancel();
}
