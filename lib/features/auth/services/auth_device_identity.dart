import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';
import 'package:device_info_plus/device_info_plus.dart';

class AuthDeviceIdentity {
  static const key = 'auth_installation_device_id';

  Future<Map<String, String>> metadata() async {
    final box = Hive.box('landbox');
    var id = box.get(key)?.toString().trim() ?? '';
    if (id.isEmpty) {
      id = const Uuid().v4();
      await box.put(key, id);
    }
    var name = 'TaREF GPS - ${kIsWeb ? 'Web' : defaultTargetPlatform.name}';
    try {
      final info = DeviceInfoPlugin();
      if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
        final device = await info.androidInfo;
        name = '${device.manufacturer} ${device.model}';
      } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
        final device = await info.iosInfo;
        name = '${device.model} (${device.utsname.machine})';
      }
    } catch (_) {
      // Device metadata is optional; platform plugin failure must not block login.
    }
    return {
      'device_id': id,
      'device_name': name.length > 100 ? name.substring(0, 100) : name,
      'device_platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
    };
  }
}
