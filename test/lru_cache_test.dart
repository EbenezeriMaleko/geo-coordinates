import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/ui/lru_cache.dart';

void main() {
  test('evicts the least recently used entry at capacity', () {
    final cache = LruCache<String, int>(3)
      ..put('a', 1)
      ..put('b', 2)
      ..put('c', 3);

    expect(cache.get('a'), 1);
    cache.put('d', 4);

    expect(cache.containsKey('a'), isTrue);
    expect(cache.containsKey('b'), isFalse);
    expect(cache.containsKey('c'), isTrue);
    expect(cache.containsKey('d'), isTrue);
    expect(cache.length, 3);
  });

  test('replacing an entry keeps the cache within capacity', () {
    final cache = LruCache<String, int>(2)
      ..put('a', 1)
      ..put('b', 2)
      ..put('a', 3);

    expect(cache.get('a'), 3);
    expect(cache.length, 2);
  });
}
