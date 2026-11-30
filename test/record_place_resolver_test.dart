import 'package:flutter_test/flutter_test.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';
import 'package:taref_gps/features/land_map/services/record_place_resolver.dart';

void main() {
  test(
    'resolves a provider-independent place from the geometry center',
    () async {
      double? latitude;
      double? longitude;
      final resolver = RecordPlaceResolver(
        lookup: (lat, lng) async {
          latitude = lat;
          longitude = lng;
          return [
            Placemark(
              locality: 'Dodoma',
              administrativeArea: 'Dodoma Region',
              country: 'Tanzania',
            ),
          ];
        },
      );

      final place = await resolver.resolve(const [
        LatLng(-6.2, 35.7),
        LatLng(-6.1, 35.8),
        LatLng(-6.0, 35.9),
      ]);

      expect(latitude, closeTo(-6.1, 0.000001));
      expect(longitude, closeTo(35.8, 0.000001));
      expect(place, 'Dodoma');
    },
  );

  test('returns no automatic place when geocoding fails', () async {
    final resolver = RecordPlaceResolver(
      lookup: (_, _) async => throw Exception('offline'),
    );
    expect(await resolver.resolve(const [LatLng(-6.8, 39.2)]), isNull);
    expect(await resolver.resolve(const []), isNull);
  });
}
