import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/ui/bounded_async_work_queue.dart';

void main() {
  test('never runs more than the configured concurrency', () async {
    final queue = BoundedAsyncWorkQueue(maxConcurrent: 2);
    final blockers = List.generate(4, (_) => Completer<void>());
    var active = 0;
    var maximumActive = 0;
    var completed = 0;

    for (var index = 0; index < blockers.length; index++) {
      queue.add(() async {
        active++;
        maximumActive = active > maximumActive ? active : maximumActive;
        await blockers[index].future;
        active--;
        completed++;
      });
    }

    await Future<void>.delayed(Duration.zero);
    expect(maximumActive, 2);
    expect(active, 2);

    for (final blocker in blockers) {
      blocker.complete();
      await Future<void>.delayed(Duration.zero);
    }

    expect(completed, 4);
    expect(maximumActive, 2);
  });

  test('clearPending keeps active work and drops queued work', () async {
    final queue = BoundedAsyncWorkQueue(maxConcurrent: 1);
    final blocker = Completer<void>();
    final executed = <int>[];

    queue.add(() async {
      executed.add(1);
      await blocker.future;
    });
    queue.add(() async => executed.add(2));
    queue.clearPending();
    blocker.complete();
    await Future<void>.delayed(Duration.zero);

    expect(executed, [1]);
  });
}
