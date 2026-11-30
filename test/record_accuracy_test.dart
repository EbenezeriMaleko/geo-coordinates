import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:taref_gps/features/land_map/models/land_api_models.dart';
import 'package:taref_gps/features/land_map/state/land_map_notifier.dart';

void main() {
  test('coordinate requests serialize recorded device accuracy', () {
    const coordinate = LandCoordinateRequest(
      x: 39.2,
      y: -6.8,
      accuracyMeters: 4.25,
      accuracySource: 'device_location',
    );

    expect(coordinate.toJson(), containsPair('accuracy_meters', 4.25));
    expect(
      coordinate.toJson(),
      containsPair('accuracy_source', 'device_location'),
    );
  });

  test('land points parse accuracy from server raw data', () {
    final point = LandPoint.fromJson({
      'id': 8,
      'x': '39.20000000',
      'y': '-6.80000000',
      'raw_data': {
        'accuracy_meters': 6.75,
        'accuracy_source': 'device_location',
      },
    });

    expect(point.accuracyMeters, 6.75);
    expect(point.accuracySource, 'device_location');
  });

  test('manual coordinates do not claim GPS accuracy', () {
    const coordinate = LandCoordinateRequest(x: 39.2, y: -6.8);

    expect(coordinate.toJson(), isNot(contains('accuracy_meters')));
    expect(coordinate.toJson(), isNot(contains('accuracy_source')));
  });

  test('captured points retain GPS accuracy while manual points do not', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);
    final notifier = container.read(landMapProvider.notifier);

    final result = notifier.addPointFromLivePosition(
      Position(
        longitude: 39.2,
        latitude: -6.8,
        timestamp: DateTime(2026),
        accuracy: 4.5,
        altitude: 0,
        altitudeAccuracy: 0,
        heading: 0,
        headingAccuracy: 0,
        speed: 0,
        speedAccuracy: 0,
      ),
    );
    notifier.addPointAt(const LatLng(-6.8001, 39.2001));

    expect(result, isNull);
    expect(container.read(landMapProvider).pointAccuracies, [4.5, null]);

    notifier.undoLastPoint();
    expect(container.read(landMapProvider).pointAccuracies, [4.5]);
  });
}
