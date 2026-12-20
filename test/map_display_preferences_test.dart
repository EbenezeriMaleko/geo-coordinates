import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:taref_gps/features/land_map/state/map_display_preferences.dart';

void main() {
  late Directory directory;
  late Box<dynamic> box;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp(
      'map_display_preferences_',
    );
    Hive.init(directory.path);
    box = await Hive.openBox<dynamic>('landbox');
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('new installations prefer hybrid with the standard provider', () {
    final preferences = MapDisplayPreferences(box);
    expect(preferences.mapTypeName, 'hybrid');
    expect(preferences.prefersGoogleMap, isFalse);
  });

  test(
    'map provider and type survive closing and reopening the store',
    () async {
      final preferences = MapDisplayPreferences(box);
      await preferences.saveMapProvider(true);
      await preferences.saveMapType('satellite');
      await box.close();
      box = await Hive.openBox<dynamic>('landbox');

      final restored = MapDisplayPreferences(box);
      expect(restored.prefersGoogleMap, isTrue);
      expect(restored.mapTypeName, 'satellite');

      await restored.saveMapProvider(false);
      await restored.saveMapType('hybrid');
      await box.close();
      box = await Hive.openBox<dynamic>('landbox');
      expect(MapDisplayPreferences(box).prefersGoogleMap, isFalse);
      expect(MapDisplayPreferences(box).mapTypeName, 'hybrid');
    },
  );

  test(
    'existing signed-in choice is used until a new choice is saved',
    () async {
      await box.put('auth_user_id', '42');
      await box.put(MapDisplayPreferences.mapProviderKey, false);
      await box.put('${MapDisplayPreferences.mapProviderKey}_42', true);
      final preferences = MapDisplayPreferences(box);
      expect(preferences.prefersGoogleMap, isTrue);

      await preferences.saveMapProvider(false);
      expect(MapDisplayPreferences(box).prefersGoogleMap, isFalse);
    },
  );

  test('hybrid preview uses Google only when chosen and allowed', () async {
    final preferences = MapDisplayPreferences(box);
    await preferences.saveMapProvider(true);
    await preferences.saveMapType('satellite');

    expect(
      shouldUseGoogleMapPreview(
        preferences,
        googleAllowed: false,
        googleSupported: true,
      ),
      isFalse,
    );
    expect(
      shouldUseGoogleMapPreview(
        preferences,
        googleAllowed: true,
        googleSupported: true,
      ),
      isTrue,
    );
    expect(
      shouldUseGoogleMapPreview(
        preferences,
        googleAllowed: true,
        googleSupported: false,
      ),
      isFalse,
    );
  });
}
