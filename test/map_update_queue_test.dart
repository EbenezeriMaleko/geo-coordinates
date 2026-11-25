import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/ui/map_update_queue.dart';

void main() {
  testWidgets('camera burst sends the latest target with one call in flight', (
    tester,
  ) async {
    final sent = <int>[];
    final first = Completer<void>();
    final queue = MapUpdateQueue<int>((value) {
      sent.add(value);
      return value == 0 ? first.future : Future<void>.value();
    });
    addTearDown(queue.dispose);
    for (var i = 0; i <= 100; i++) {
      queue.add(i);
    }
    expect(sent, [0]);
    first.complete();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(sent, [0, 100]);
  });

  testWidgets('clearing old commands preserves a new provider request', (
    tester,
  ) async {
    final sent = <int>[];
    final first = Completer<void>();
    final queue = MapUpdateQueue<int>((value) {
      sent.add(value);
      return value == 1 ? first.future : Future<void>.value();
    });
    addTearDown(queue.dispose);
    queue.add(1);
    queue.add(2);
    queue.clear();
    queue.add(3);
    first.complete();
    await tester.pump();
    expect(sent, [1, 3]);
  });

  testWidgets('disposing drops queued camera work', (tester) async {
    final sent = <int>[];
    final queue = MapUpdateQueue<int>((value) async {
      sent.add(value);
    });
    queue.add(1);
    await tester.pump();
    queue.add(2);
    queue.dispose();
    queue.add(3);
    await tester.pump(const Duration(seconds: 1));
    expect(sent, [1]);
  });

  testWidgets('a removed platform view does not stall later updates', (
    tester,
  ) async {
    final sent = <int>[];
    final queue = MapUpdateQueue<int>((value) async {
      sent.add(value);
      if (value == 1) throw StateError('View removed');
    });
    addTearDown(queue.dispose);
    queue.add(1);
    await tester.pump();
    queue.add(2);
    await tester.pump(const Duration(milliseconds: 50));
    expect(sent, [1, 2]);
    expect(tester.takeException(), isNull);
  });
}
