import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/ui/latest_async_command.dart';

void main() {
  test(
    'serializes execution and retains only the latest pending value',
    () async {
      final first = Completer<void>();
      final executed = <int>[];
      final command = LatestAsyncCommand<int>((value) async {
        executed.add(value);
        if (value == 1) await first.future;
      });

      command.submit(1);
      command.submit(2);
      command.submit(3);
      await Future<void>.delayed(Duration.zero);
      expect(executed, [1]);

      first.complete();
      await Future<void>.delayed(Duration.zero);
      expect(executed, [1, 3]);
    },
  );

  test(
    'clearPending drops queued work without interrupting active work',
    () async {
      final first = Completer<void>();
      final executed = <int>[];
      final command = LatestAsyncCommand<int>((value) async {
        executed.add(value);
        if (value == 1) await first.future;
      });

      command.submit(1);
      command.submit(2);
      command.clearPending();
      first.complete();
      await Future<void>.delayed(Duration.zero);

      expect(executed, [1]);
    },
  );

  test('continues after a command fails', () async {
    final executed = <int>[];
    final command = LatestAsyncCommand<int>((value) async {
      executed.add(value);
      if (value == 1) throw StateError('disposed map');
    });

    command.submit(1);
    command.submit(2);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(executed, [1, 2]);
  });
}
