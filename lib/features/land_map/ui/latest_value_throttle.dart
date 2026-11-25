import 'dart:async';

/// Emits immediately, then emits only the latest submitted value once per
/// interval while updates continue.
class LatestValueThrottle<T> {
  LatestValueThrottle({required this.interval, required this.onEmit});

  final Duration interval;
  final void Function(T value) onEmit;

  Timer? _timer;
  T? _pending;
  bool _hasPending = false;

  void submit(T value) {
    _pending = value;
    _hasPending = true;
    if (_timer == null) _flush();
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    _pending = null;
    _hasPending = false;
  }

  void _flush() {
    if (!_hasPending) return;
    final value = _pending as T;
    _pending = null;
    _hasPending = false;
    onEmit(value);
    _timer = Timer(interval, () {
      _timer = null;
      if (_hasPending) _flush();
    });
  }
}
