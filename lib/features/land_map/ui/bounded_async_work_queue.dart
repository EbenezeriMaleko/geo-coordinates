import 'dart:async';
import 'dart:collection';

class BoundedAsyncWorkQueue {
  BoundedAsyncWorkQueue({required this.maxConcurrent})
    : assert(maxConcurrent > 0);

  final int maxConcurrent;
  final Queue<Future<void> Function()> _pending = Queue();
  int _active = 0;

  void add(Future<void> Function() work) {
    _pending.add(work);
    _pump();
  }

  void clearPending() => _pending.clear();

  void _pump() {
    while (_active < maxConcurrent && _pending.isNotEmpty) {
      final work = _pending.removeFirst();
      _active++;
      unawaited(_run(work));
    }
  }

  Future<void> _run(Future<void> Function() work) async {
    try {
      await work();
    } catch (_) {
      // One failed marker render must not block the remaining queue.
    } finally {
      _active--;
      _pump();
    }
  }
}
