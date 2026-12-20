import 'package:hive/hive.dart';

/// Map display choices belong to this installation, across app restarts.
class MapDisplayPreferences {
  MapDisplayPreferences(this.box);

  static const mapTypeKey = 'prefs_land_map_type';
  static const mapProviderKey = 'prefs_land_map_provider';
  static const _providerMigratedKey = 'prefs_land_map_provider_device_choice';

  final Box<dynamic> box;

  String get mapTypeName => box.get(mapTypeKey)?.toString() ?? 'hybrid';

  bool get prefersGoogleMap {
    // On the first run after upgrading, honor the signed-in user's old choice.
    if (box.get(_providerMigratedKey) != true) {
      final userId = box.get('auth_user_id')?.toString().trim();
      if (userId != null && userId.isNotEmpty) {
        final legacy = box.get('${mapProviderKey}_$userId');
        if (legacy is bool) return legacy;
      }
    }
    return box.get(mapProviderKey) == true;
  }

  Future<void> saveMapType(String type) => box.put(mapTypeKey, type);

  Future<void> saveMapProvider(bool useGoogle) =>
      box.putAll({mapProviderKey: useGoogle, _providerMigratedKey: true});
}

/// The detail preview follows the saved provider while retaining Hybrid style.
bool shouldUseGoogleMapPreview(
  MapDisplayPreferences preferences, {
  required bool googleAllowed,
  required bool googleSupported,
}) => preferences.prefersGoogleMap && googleAllowed && googleSupported;
