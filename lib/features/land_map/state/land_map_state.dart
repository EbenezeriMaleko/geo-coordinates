import 'package:latlong2/latlong.dart';

import '../models/display_coordinate.dart';

class LandNavigationTarget {
  final LatLng point;
  final List<LatLng> points;
  final List<String> pointLabels;
  final String label;
  final String kind;

  const LandNavigationTarget({
    required this.point,
    required this.points,
    this.pointLabels = const [],
    required this.label,
    required this.kind,
  });
}

class LandMapState {
  final LatLng? current;
  final double? accuracyMeters;
  final double? altitudeMeters;
  final double? speedMps;
  final DateTime? locationTimestamp;
  final List<LatLng> points;
  final List<double?> pointAccuracies;
  final DisplayCoordinate? displayCurrent;
  final List<DisplayCoordinate> displayPoints;
  final bool isSaving;
  final String? activeFieldId;
  final String? activeFieldName;
  final LandNavigationTarget? navigationTarget;

  const LandMapState({
    required this.current,
    required this.accuracyMeters,
    required this.altitudeMeters,
    required this.speedMps,
    required this.locationTimestamp,
    required this.points,
    required this.pointAccuracies,
    required this.displayCurrent,
    required this.displayPoints,
    required this.isSaving,
    required this.activeFieldId,
    required this.activeFieldName,
    required this.navigationTarget,
  });

  factory LandMapState.initial() => const LandMapState(
    current: null,
    accuracyMeters: null,
    altitudeMeters: null,
    speedMps: null,
    locationTimestamp: null,
    points: [],
    pointAccuracies: [],
    displayCurrent: null,
    displayPoints: [],
    isSaving: false,
    activeFieldId: null,
    activeFieldName: null,
    navigationTarget: null,
  );

  LandMapState copyWith({
    LatLng? current,
    double? accuracyMeters,
    double? altitudeMeters,
    double? speedMps,
    DateTime? locationTimestamp,
    List<LatLng>? points,
    List<double?>? pointAccuracies,
    DisplayCoordinate? displayCurrent,
    List<DisplayCoordinate>? displayPoints,
    bool? isSaving,
    String? activeFieldId,
    String? activeFieldName,
    LandNavigationTarget? navigationTarget,
    bool clearActiveField = false,
    bool clearNavigationTarget = false,
    bool clearDisplayCurrent = false,
  }) {
    return LandMapState(
      current: current ?? this.current,
      accuracyMeters: accuracyMeters ?? this.accuracyMeters,
      altitudeMeters: altitudeMeters ?? this.altitudeMeters,
      speedMps: speedMps ?? this.speedMps,
      locationTimestamp: locationTimestamp ?? this.locationTimestamp,
      points: points ?? this.points,
      pointAccuracies: pointAccuracies ?? this.pointAccuracies,
      displayCurrent: clearDisplayCurrent
          ? null
          : (displayCurrent ?? this.displayCurrent),
      displayPoints: displayPoints ?? this.displayPoints,
      isSaving: isSaving ?? this.isSaving,
      activeFieldId: clearActiveField
          ? null
          : (activeFieldId ?? this.activeFieldId),
      activeFieldName: clearActiveField
          ? null
          : (activeFieldName ?? this.activeFieldName),
      navigationTarget: clearNavigationTarget
          ? null
          : (navigationTarget ?? this.navigationTarget),
    );
  }
}
