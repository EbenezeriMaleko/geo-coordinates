import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/ui/latest_value_throttle.dart';

void main() {
  test('emits immediately and coalesces rapid updates to the latest value', () {
    fakeAsync((async) {
      final emitted = <int>[];
      final throttle = LatestValueThrottle<int>(
        interval: const Duration(milliseconds: 150),
        onEmit: emitted.add,
      );

      throttle.submit(1);
      throttle.submit(2);
      throttle.submit(3);

      expect(emitted, [1]);
      async.elapse(const Duration(milliseconds: 149));
      expect(emitted, [1]);
      async.elapse(const Duration(milliseconds: 1));
      expect(emitted, [1, 3]);
    });
  });

  test('continues emitting during a sustained stream without starvation', () {
    fakeAsync((async) {
      final emitted = <int>[];
      final throttle = LatestValueThrottle<int>(
        interval: const Duration(milliseconds: 150),
        onEmit: emitted.add,
      );

      for (var value = 0; value < 10; value++) {
        throttle.submit(value);
        async.elapse(const Duration(milliseconds: 50));
      }

      expect(emitted, [0, 2, 5, 8]);
      async.elapse(const Duration(milliseconds: 100));
      expect(emitted, [0, 2, 5, 8, 9]);
    });
  });

  test('cancel drops a pending update', () {
    fakeAsync((async) {
      final emitted = <int>[];
      final throttle = LatestValueThrottle<int>(
        interval: const Duration(milliseconds: 150),
        onEmit: emitted.add,
      );

      throttle.submit(1);
      throttle.submit(2);
      throttle.cancel();
      async.elapse(const Duration(seconds: 1));

      expect(emitted, [1]);
    });
  });
}
