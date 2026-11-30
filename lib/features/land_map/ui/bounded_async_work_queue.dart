import 'dart:async';
import 'dart:collection';

class BoundedAsyncWorkQueue {
  BoundedAsyncWorkQueue({required this.maxConcurrent})
    : assert(maxConcurrent > 0);

  final int maxConcurrent;
  final Queue<_QueuedWork> _pending = Queue();
  int _active = 0;

  void add(Future<void> Function() work, {Object? key}) {
    _pending.add(_QueuedWork(key, work));
    _pump();
  }

  void clearPending() => _pending.clear();

  Set<Object> retainPending(Set<Object> keys) {
    final removed = <Object>{};
    final retained = Queue<_QueuedWork>();
    while (_pending.isNotEmpty) {
      final work = _pending.removeFirst();
      final key = work.key;
      if (key != null && keys.contains(key)) {
        retained.add(work);
      } else if (key != null) {
        removed.add(key);
      }
    }
    _pending.addAll(retained);
    return removed;
  }

  void _pump() {
    while (_active < maxConcurrent && _pending.isNotEmpty) {
      final work = _pending.removeFirst();
      _active++;
      unawaited(_run(work));
    }
  }

  Future<void> _run(_QueuedWork queuedWork) async {
    try {
      await queuedWork.execute();
    } catch (_) {
      // One failed marker render must not block the remaining queue.
    } finally {
      _active--;
      _pump();
    }
  }
}

class _QueuedWork {
  const _QueuedWork(this.key, this.execute);

  final Object? key;
  final Future<void> Function() execute;
}
