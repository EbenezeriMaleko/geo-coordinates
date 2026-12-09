import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google;
import 'package:latlong2/latlong.dart' as geo;

const _darkGoogleMapStyle = '''
[
  {"elementType":"geometry","stylers":[{"color":"#202b36"}]},
  {"elementType":"labels.text.fill","stylers":[{"color":"#d0dbe6"}]},
  {"elementType":"labels.text.stroke","stylers":[{"color":"#202b36"}]},
  {"featureType":"administrative","elementType":"geometry.stroke","stylers":[{"color":"#465563"}]},
  {"featureType":"landscape","elementType":"geometry","stylers":[{"color":"#26343d"}]},
  {"featureType":"poi.park","elementType":"geometry","stylers":[{"color":"#1d382e"}]},
  {"featureType":"road","elementType":"geometry","stylers":[{"color":"#394955"}]},
  {"featureType":"road","elementType":"labels.text.fill","stylers":[{"color":"#d4dee8"}]},
  {"featureType":"transit","elementType":"geometry","stylers":[{"color":"#344652"}]},
  {"featureType":"water","elementType":"geometry","stylers":[{"color":"#142f43"}]}
]
''';

/// Native map surface for the Google Maps provider.
///
/// Survey overlays must be rendered by this map, not by a separately moving
/// transparent map layered over it.
class GoogleMapSurface extends StatelessWidget {
  const GoogleMapSurface({
    super.key,
    required this.initialCenter,
    required this.initialZoom,
    this.initialBearing = 0,
    required this.mapType,
    required this.onMapCreated,
    this.markers = const {},
    this.polylines = const {},
    this.polygons = const {},
    this.onLongPress,
    this.onCameraMove,
    this.onCameraMoveStarted,
    this.onCameraIdle,
  });

  final geo.LatLng initialCenter;
  final double initialZoom;
  final double initialBearing;
  final google.MapType mapType;
  final ValueChanged<google.GoogleMapController> onMapCreated;
  final Set<google.Marker> markers;
  final Set<google.Polyline> polylines;
  final Set<google.Polygon> polygons;
  final ValueChanged<geo.LatLng>? onLongPress;
  final ValueChanged<google.CameraPosition>? onCameraMove;
  final VoidCallback? onCameraMoveStarted;
  final VoidCallback? onCameraIdle;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).brightness == Brightness.dark
        ? _darkGoogleMapStyle
        : null;
    return google.GoogleMap(
      initialCameraPosition: google.CameraPosition(
        target: toGoogleLatLng(initialCenter),
        zoom: initialZoom,
        bearing: initialBearing,
      ),
      mapType: mapType,
      style: style,
      onMapCreated: onMapCreated,
      markers: markers,
      polylines: polylines,
      polygons: polygons,
      onLongPress: onLongPress == null
          ? null
          : (point) => onLongPress!(fromGoogleLatLng(point)),
      onCameraMove: onCameraMove,
      onCameraMoveStarted: onCameraMoveStarted,
      onCameraIdle: onCameraIdle,
      compassEnabled: false,
      mapToolbarEnabled: false,
      myLocationButtonEnabled: false,
      zoomControlsEnabled: false,
      tiltGesturesEnabled: false,
    );
  }
}

google.LatLng toGoogleLatLng(geo.LatLng point) =>
    google.LatLng(point.latitude, point.longitude);

geo.LatLng fromGoogleLatLng(google.LatLng point) =>
    geo.LatLng(point.latitude, point.longitude);
