import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/state/land_map_notifier.dart';

void main() {
  test('offline area save requires a record name', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final error = await container
        .read(landMapProvider.notifier)
        .saveOffline(name: '   ', description: 'Measured boundary');

    expect(error, 'Name is required.');
  });

  test('offline area save requires a description', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final error = await container
        .read(landMapProvider.notifier)
        .saveOffline(name: 'Plot 12', description: '   ');

    expect(error, 'Description is required.');
  });
}
