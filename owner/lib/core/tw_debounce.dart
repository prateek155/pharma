import 'dart:async';

/// Reusable debounce helper for search inputs & live API queries.
/// Delays execution until the user stops typing for [delay] (default 300ms),
/// preventing unnecessary backend/DB requests on every keystroke.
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
