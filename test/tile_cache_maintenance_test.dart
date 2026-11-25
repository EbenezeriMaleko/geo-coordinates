import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/services/tile_cache_maintenance.dart';

void main() {
  late Directory directory;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('tile-cache-test-');
  });

  tearDown(() async {
    if (await directory.exists()) await directory.delete(recursive: true);
  });

  Future<File> cacheFile(String name, int bytes, DateTime modified) async {
    final file = File('${directory.path}/normal/$name');
    await file.parent.create(recursive: true);
    await file.writeAsBytes(List<int>.filled(bytes, 1));
    await file.setLastModified(modified);
    return file;
  }

  test('removes files older than the configured maximum age', () async {
    final now = DateTime(2026, 11, 24, 12);
    final expired = await cacheFile(
      'expired',
      10,
      now.subtract(const Duration(days: 31)),
    );
    final current = await cacheFile(
      'current',
      20,
      now.subtract(const Duration(days: 5)),
    );

    final result = await const TileCacheMaintenance(
      maxBytes: 100,
    ).run(directory, now: now);

    expect(await expired.exists(), isFalse);
    expect(await current.exists(), isTrue);
    expect(result.removedFiles, 1);
    expect(result.removedBytes, 10);
    expect(result.remainingBytes, 20);
  });

  test('evicts oldest files until the cache fits the byte limit', () async {
    final now = DateTime(2026, 11, 24, 12);
    final oldest = await cacheFile(
      'oldest',
      40,
      now.subtract(const Duration(days: 3)),
    );
    final middle = await cacheFile(
      'middle',
      40,
      now.subtract(const Duration(days: 2)),
    );
    final newest = await cacheFile(
      'newest',
      40,
      now.subtract(const Duration(days: 1)),
    );

    final result = await const TileCacheMaintenance(
      maxBytes: 80,
    ).run(directory, now: now);

    expect(await oldest.exists(), isFalse);
    expect(await middle.exists(), isTrue);
    expect(await newest.exists(), isTrue);
    expect(result.removedFiles, 1);
    expect(result.remainingBytes, 80);
  });

  test('does nothing when the cache directory does not exist', () async {
    await directory.delete(recursive: true);

    final result = await const TileCacheMaintenance().run(directory);

    expect(result.removedFiles, 0);
    expect(result.removedBytes, 0);
    expect(result.remainingBytes, 0);
  });
}
