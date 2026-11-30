import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:latlong2/latlong.dart';

import 'placemark_display.dart';

typedef PlacemarkLookup =
    Future<List<Placemark>> Function(double latitude, double longitude);

class RecordPlaceResolver {
  const RecordPlaceResolver({this.lookup = placemarkFromCoordinates});

  final PlacemarkLookup lookup;

  LatLng? representativePoint(List<LatLng> points) {
    if (points.isEmpty) return null;
    final latitude =
        points.fold<double>(0, (sum, point) => sum + point.latitude) /
        points.length;
    final longitude =
        points.fold<double>(0, (sum, point) => sum + point.longitude) /
        points.length;
    return LatLng(latitude, longitude);
  }

  Future<String?> resolve(List<LatLng> points) async {
    final point = representativePoint(points);
    if (point == null) return null;
    try {
      final placemarks = await lookup(point.latitude, point.longitude);
      if (placemarks.isEmpty) return null;
      final place = PlacemarkDisplay.place(placemarks.first).trim();
      return place.isEmpty ? null : place;
    } catch (_) {
      return null;
    }
  }
}

final recordPlaceResolverProvider = Provider<RecordPlaceResolver>(
  (ref) => const RecordPlaceResolver(),
);
