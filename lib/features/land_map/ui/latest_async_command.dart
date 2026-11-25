import 'dart:async';

/// Runs one asynchronous command at a time and retains only the latest command
/// submitted while execution is in progress.
class LatestAsyncCommand<T> {
  LatestAsyncCommand(this.execute);

  final Future<void> Function(T value) execute;

  T? _pending;
  bool _hasPending = false;
  bool _running = false;

  void submit(T value) {
    _pending = value;
    _hasPending = true;
    if (!_running) unawaited(_drain());
  }

  void clearPending() {
    _pending = null;
    _hasPending = false;
  }

  Future<void> _drain() async {
    _running = true;
    try {
      while (_hasPending) {
        final value = _pending as T;
        _pending = null;
        _hasPending = false;
        try {
          await execute(value);
        } catch (_) {
          // A disposed native map can reject its final queued command. Later
          // commands must still be allowed to run on the replacement map.
        }
      }
    } finally {
      _running = false;
      if (_hasPending) unawaited(_drain());
    }
  }
}
