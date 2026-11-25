import 'dart:async';

/// Sends only the latest camera request, with one platform call in flight.
class MapUpdateQueue<T> {
  MapUpdateQueue(this.send, {this.interval = const Duration(milliseconds: 33)});
  final Future<void> Function(T) send;
  final Duration interval;
  final Stopwatch _clock = Stopwatch()..start();
  Timer? _timer;
  T? _latest;
  Duration? _lastSent;
  bool _busy = false;
  bool _disposed = false;

  void add(T value) {
    if (_disposed) return;
    _latest = value;
    _schedule();
  }

  void _schedule() {
    if (_disposed || _busy || _latest == null || _timer != null) return;
    final remaining = _lastSent == null
        ? Duration.zero
        : interval - (_clock.elapsed - _lastSent!);
    if (remaining <= Duration.zero) {
      _flush();
    } else {
      _timer = Timer(remaining, () {
        _timer = null;
        _flush();
      });
    }
  }

  Future<void> _flush() async {
    if (_disposed || _busy || _latest == null) return;
    final value = _latest as T;
    _latest = null;
    _busy = true;
    _lastSent = _clock.elapsed;
    try {
      await send(value);
    } catch (_) {
      // A platform view can disappear while its last camera command completes.
    } finally {
      _busy = false;
      _schedule();
    }
  }

  void clear() {
    _timer?.cancel();
    _timer = null;
    _latest = null;
    _lastSent = null;
  }

  void dispose() {
    _disposed = true;
    clear();
    _clock.stop();
  }
}
