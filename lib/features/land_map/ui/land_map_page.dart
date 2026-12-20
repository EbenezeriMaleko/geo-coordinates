import '../../widget/plan_access_lock.dart';
import 'record_photo_picker.dart';
import 'dart:async';
import '../../subscriptions/entitlement_provider.dart';
import 'dart:math';
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google;
import 'package:flutter/services.dart';
import 'package:flutter_map_compass/flutter_map_compass.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive/hive.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:taref_gps/features/land_map/services/routing_service.dart';
import 'package:uuid/uuid.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:google_fonts/google_fonts.dart';

import '../models/coordinate_format.dart';
import '../services/coordinate_converter.dart';
import '../state/land_map_notifier.dart';
import '../state/land_map_state.dart';
import '../state/settings_provider.dart';
import '../state/map_display_preferences.dart';
import 'package:flutter_map_cache/flutter_map_cache.dart';
import '../services/map_tile_cache.dart';
import '../services/measurement_formatter.dart';
import '../services/record_place_resolver.dart';
import 'latest_value_throttle.dart';
import 'map_camera_controller.dart';
import 'google_map_geometry.dart';
import 'polygon_label_layout.dart';
import 'google_map_surface.dart';
import 'google_marker_icons.dart';
import 'navigation_trip_overlay.dart';
import '../../../core/localization/app_localizations.dart';
import '../../workspaces/workspace_context.dart';
import '../../workspaces/workspace_provider.dart';

enum MapType { normal, satellite, terrain, hybrid }

enum _MapTool { none, marker, distance }

enum _MapLocationBlockReason { serviceOff, permissionDenied, permissionForever }

class _MapLocationRequiredDialog extends StatefulWidget {
  final _MapLocationBlockReason reason;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;
  final VoidCallback onTurnOnService;

  const _MapLocationRequiredDialog({
    required this.reason,
    required this.onRetry,
    required this.onOpenSettings,
    required this.onTurnOnService,
  });

  @override
  State<_MapLocationRequiredDialog> createState() =>
      _MapLocationRequiredDialogState();
}

class _MapLocationRequiredDialogState extends State<_MapLocationRequiredDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;
  late final Animation<double> _scale;
  late final Animation<double> _fade;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
    _scale = CurvedAnimation(parent: _anim, curve: Curves.easeOutBack);
    _fade = CurvedAnimation(parent: _anim, curve: Curves.easeIn);
    _anim.forward();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final isForever =
        widget.reason == _MapLocationBlockReason.permissionForever;
    final isService = widget.reason == _MapLocationBlockReason.serviceOff;

    final l10n = context.l10n;
    final headline = isService
        ? 'Location is turned off'
        : isForever
        ? 'Location access is off'
        : 'Use your current location?';

    final body = isService
        ? 'TaREF GPS needs Location Services to show your live position on the map, capture GPS points, guide navigation, measure routes, and attach coordinates to saved work. You can continue using the map and saved records without live GPS.'
        : isForever
        ? 'Location access is blocked for TaREF GPS. Enable it in Settings to use live map position, GPS point capture, navigation guidance, route measurement, and coordinate tagging. You can continue using the app without GPS.'
        : 'TaREF GPS uses your current location only for GPS features such as live map position, point capture, navigation, distance tracking, and coordinate tagging. You can continue using the map without granting location access.';

    final primaryLabel = isService
        ? 'Turn On Location'
        : isForever
        ? 'Open Settings'
        : 'Grant Permission';

    return FadeTransition(
      opacity: _fade,
      child: ScaleTransition(
        scale: _scale,
        child: Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          elevation: 0,
          backgroundColor: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.fromLTRB(28, 32, 28, 24),
            decoration: BoxDecoration(
              color: theme.colorScheme.surface,
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 40,
                  offset: const Offset(0, 16),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: HugeIcon(
                      icon: isService
                          ? HugeIcons.strokeRoundedLocationOffline01
                          : HugeIcons.strokeRoundedLocationOffline01,
                      size: 36,
                      color: primary,
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  l10n.t(headline),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w500,
                    fontSize: 20,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  l10n.t(body),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 28),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isService
                        ? widget.onTurnOnService
                        : isForever
                        ? widget.onOpenSettings
                        : widget.onRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: theme.colorScheme.onPrimary,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    child: Text(
                      l10n.t(primaryLabel),
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: 15,
                      ),
                    ),
                  ),
                ),
                ...[
                  const SizedBox(height: 10),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 13),
                        foregroundColor: theme.colorScheme.onSurfaceVariant,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: Text(
                        l10n.t('Dismiss'),
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class LandMapPage extends ConsumerStatefulWidget {
  final double bottomInset;
  final bool isActive;

  const LandMapPage({super.key, this.bottomInset = 0, this.isActive = true});

  @override
  ConsumerState<LandMapPage> createState() => _LandMapPageState();
}

class _LandMapPageState extends ConsumerState<LandMapPage>
    with
        TickerProviderStateMixin,
        AutomaticKeepAliveClientMixin,
        WidgetsBindingObserver {
  static const double _minZoom = 3;
  static const double _maxZoom = 20;
  static const double _defaultMapZoom = 16;
  static const String _layerFieldPrefKey = 'prefs_layer_field';
  static const String _layerDistancePrefKey = 'prefs_layer_distance';
  static const String _layerMarkerPrefKey = 'prefs_layer_marker';

  final MapController _mapController = MapController();
  late final MapCameraController _cameraController = MapCameraController(
    _mapController,
  );
  bool _useGoogleMap = false;
  bool _preferredGoogleMap = false;
  bool _providerPreferencesReady = false;
  bool _googleStartFailed = false;
  bool _isProviderSwitching = false;
  Timer? _providerSwitchTimer;
  int _providerSwitchGeneration = 0;
  final GoogleMarkerIcons _googleMarkerIcons = GoogleMarkerIcons();
  final GoogleMapGeometryCache _googleGeometry = GoogleMapGeometryCache();
  final ValueNotifier<int> _googleVisualRevision = ValueNotifier(0);
  final Stopwatch _visualClock = Stopwatch()..start();
  Duration? _lastGoogleVisualFrame;
  Timer? _measurementLayoutTimer;
  double _measurementZoom = _defaultMapZoom;
  double _pendingMeasurementRotation = 0;
  List<LatLng> _cachedMeasurementPoints = const [];
  Object? _cachedMeasurementStyle;
  List<Marker> _cachedMeasurements = const [];
  bool _appInForeground = true;
  bool _routeVisible = true;
  bool get _canRenderMap =>
      widget.isActive && _appInForeground && _routeVisible;

  void _notifyGoogleVisuals({bool force = false}) {
    if (!mounted || !_useGoogleMap || !_canRenderMap) return;
    final elapsed = _visualClock.elapsed;
    if (!force &&
        _lastGoogleVisualFrame != null &&
        elapsed - _lastGoogleVisualFrame! < const Duration(milliseconds: 33)) {
      return;
    }
    _lastGoogleVisualFrame = elapsed;
    _googleVisualRevision.value++;
  }

  void _scheduleMeasurementLayout() {
    _measurementLayoutTimer?.cancel();
    if (!_canRenderMap ||
        !_showFieldLayer ||
        ref.read(landMapProvider).points.length < 3) {
      return;
    }
    if ((_measurementZoom - _currentZoom).abs() < .05 &&
        _shortestHeadingDelta(
              _measurementRotation,
              _pendingMeasurementRotation,
            ).abs() <
            2) {
      return;
    }
    _measurementLayoutTimer = Timer(const Duration(milliseconds: 120), () {
      if (!mounted || !_canRenderMap) return;
      setState(() {
        _measurementZoom = _currentZoom;
        _measurementRotation = _pendingMeasurementRotation;
      });
    });
  }

  void _startNavigationCompass() {
    if (!_canRenderMap || _navigationCompassSubscription != null) return;
    _navigationCompassSubscription = FlutterCompass.events?.listen((event) {
      if (!mounted || !_canRenderMap || event.heading == null) return;
      _animateHeadingTo(_correctedHeading(event.heading!), navigation: true);
    });
  }

  void _syncMapVisibility() {
    if (!_canRenderMap) {
      _cameraController.cancelPendingMoves();
      _googleMarkerIcons.beginFrame();
      _googleMarkerIcons.endFrame();
      _measurementLayoutTimer?.cancel();
      _positionAnimationController.stop();
      _headingAnimationController.stop();
      unawaited(_stopAutoFieldCapture());
      _orientationCompassSubscription?.cancel();
      _orientationCompassSubscription = null;
      _navigationCompassSubscription?.cancel();
      _navigationCompassSubscription = null;
      return;
    }
    if (_navigationCameraActive) {
      _startNavigationCompass();
    } else if (_orientationLocked) {
      _startOrientationCompass();
    }
    unawaited(_syncLocationAvailability());
    _scheduleMeasurementLayout();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final visible = ModalRoute.of(context)?.isCurrent ?? true;
    if (visible != _routeVisible) {
      _routeVisible = visible;
      _syncMapVisibility();
    }
  }

  @override
  void didUpdateWidget(covariant LandMapPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive != oldWidget.isActive) _syncMapVisibility();
  }

  LatLng? _providerCenter;
  double? _providerZoom;
  double _providerRotation = 0;
  final TextEditingController _placeController = TextEditingController();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _descriptionController = TextEditingController();
  final TextEditingController _claimantNameController = TextEditingController();
  final TextEditingController _claimantPhoneController =
      TextEditingController();
  final TextEditingController _plotNumberController = TextEditingController();
  final TextEditingController _landUseController = TextEditingController();

  MapType _currentMapType = MapType.normal;
  MapType _preferredMapType = MapType.hybrid;
  _MapTool _activeTool = _MapTool.none;
  final Distance _distanceCalculator = const Distance();

  List<LatLng> _distancePoints = const [];
  List<String> _distanceLabels = const [];

  bool _isLocating = false;
  bool _isMarkerSaving = false;
  bool _showBottomActionBar = false;
  bool _isFullscreen = false;
  bool _isMapTypeSwitching = false;
  double _currentZoom = _defaultMapZoom;
  double _measurementRotation = 0;
  String? _locationError;
  List<_PlacedMarker> _savedMarkers = const [];
  Future<void> _passiveStreamStopped = Future<void>.value();
  StreamSubscription<Position>? _fieldTrackingSubscription;
  StreamSubscription<ServiceStatus>? _serviceStatusSubscription;
  StreamSubscription<Position>? _navigationTrackingSubscription;
  bool _showFieldLayer = true;
  bool _showDistanceLayer = true;
  bool _showMarkerLayer = true;
  bool _bottomBarExpanded = false;
  List<LatLng> _routePoints = const [];
  List<LatLng> _fullRoutePoints = const [];
  RouteResult? _currentRoute;
  bool _isFetchingRoute = false;
  LatLng? _routeDestination;
  int _consecutiveOffRouteFixes = 0;
  DateTime? _lastRerouteAttempt;
  bool _hasJoinedCurrentRoute = false;
  LatLng? _navigationDisplayPosition;
  Position? _lastAcceptedNavigationFix;
  LatLng? _liveDisplayPosition;
  Position? _lastAcceptedLiveFix;
  late final AnimationController _positionAnimationController;
  late final AnimationController _headingAnimationController;
  LatLng? _positionAnimationStart;
  LatLng? _positionAnimationEnd;
  bool _positionAnimationIsNavigation = false;
  double _headingAnimationStart = 0;
  double _headingAnimationDelta = 0;
  bool _headingAnimationIsNavigation = false;
  DateTime? _lastHeadingTargetAt;
  ProviderSubscription<LandMapState>? _landMapSubscription;
  StreamSubscription<CompassEvent>? _navigationCompassSubscription;
  StreamSubscription<CompassEvent>? _orientationCompassSubscription;
  bool _userIsInteracting = false;
  bool _followCurrentLocation = true;
  bool _skipNextFieldPointsFocus = false;
  Timer? _interactionCooldownTimer;
  double _navigationHeading = 0.0;
  bool _navigationCameraActive = false;
  late final LatestValueThrottle<LatLng> _navigationCameraThrottle;
  bool _orientationLocked = false;
  double _orientationHeading = 0.0;
  bool _locationDialogVisible = false;
  bool _isSyncingLocation = false;

  /// Remembers whether the compass orientation lock was active before
  /// navigation started, so it can be restored when navigation ends.
  bool _wasOrientationLockedBeforeNav = false;

  double _bearingDegrees(LatLng from, LatLng to) {
    final fromLat = from.latitude * pi / 180.0;
    final fromLng = from.longitude * pi / 180.0;
    final toLat = to.latitude * pi / 180.0;
    final toLng = to.longitude * pi / 180.0;

    final y = sin(toLng - fromLng) * cos(toLat);
    final x =
        cos(fromLat) * sin(toLat) -
        sin(fromLat) * cos(toLat) * cos(toLng - fromLng);
    return (atan2(y, x) * 180.0 / pi + 360.0) % 360.0;
  }

  String _compassDirection(double bearing) {
    const directions = [
      'N',
      'NNE',
      'NE',
      'ENE',
      'E',
      'ESE',
      'SE',
      'SSE',
      'S',
      'SSW',
      'SW',
      'WSW',
      'W',
      'WNW',
      'NW',
      'NNW',
    ];
    return directions[((bearing + 11.25) ~/ 22.5) % directions.length];
  }

  /// Computes corrected heading based on user's north type setting.
  double _correctedHeading(double magneticHeading) {
    final northType = ref.read(compassNorthTypeProvider);
    if (northType == CompassNorthType.trueNorth) {
      final current = ref.read(landMapProvider).current;
      if (current != null) {
        final declination = _estimateMapDeclination(
          current.latitude,
          current.longitude,
        );
        return (magneticHeading + declination) % 360;
      }
    }
    return magneticHeading;
  }

  /// Same simplified dipole model used by the compass page.
  double _estimateMapDeclination(double lat, double lon) {
    return 11.5 * sin((lon + 21) * pi / 180) * cos(lat * pi / 180);
  }

  void _startOrientationCompass() {
    if (!_canRenderMap) return;
    _orientationCompassSubscription?.cancel();
    _lastHeadingTargetAt = null;
    _orientationCompassSubscription = FlutterCompass.events?.listen((event) {
      if (!mounted || event.heading == null) return;
      if (_navigationCameraActive ||
          _userIsInteracting ||
          !_orientationLocked) {
        return;
      }
      final corrected = _correctedHeading(event.heading!);
      _animateHeadingTo(corrected, navigation: false);
    });
  }

  void _stopOrientationCompass() {
    _orientationCompassSubscription?.cancel();
    _orientationCompassSubscription = null;
    if (_orientationLocked && mounted) {
      // Reset map rotation to north-up
      _cameraController.rotate(0);
    }
    _orientationLocked = false;
    _orientationHeading = 0.0;
    _lastHeadingTargetAt = null;
    _headingAnimationController.stop();
  }

  void _applyOrientationRotation() {
    if (!mounted ||
        !_canRenderMap ||
        !_orientationLocked ||
        _navigationCameraActive) {
      return;
    }
    _cameraController.rotate(-_orientationHeading);
  }

  void _toggleOrientation() {
    setState(() {
      _orientationLocked = !_orientationLocked;
    });
    if (_orientationLocked) {
      _startOrientationCompass();
    } else {
      _stopOrientationCompass();
    }
  }

  @override
  void initState() {
    super.initState();
    _navigationCameraThrottle = LatestValueThrottle<LatLng>(
      interval: const Duration(milliseconds: 150),
      onEmit: _applyNavigationCameraUpdate,
    );
    _positionAnimationController = AnimationController(vsync: this)
      ..addListener(_onPositionAnimationTick);
    _headingAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
    )..addListener(_onHeadingAnimationTick);
    WidgetsBinding.instance.addObserver(this);
    _restorePreferences();
    _landMapSubscription = ref.listenManual(landMapProvider, (previous, next) {
      final targetChanged = previous?.navigationTarget != next.navigationTarget;
      final activeFieldChanged = previous?.activeFieldId != next.activeFieldId;
      final currentChanged = previous?.current != next.current;
      final prevLen = previous?.points.length ?? 0;
      final nextLen = next.points.length;

      if (activeFieldChanged) _googleMarkerIcons.clear();

      if (next.navigationTarget != null) {
        if (targetChanged) {
          _navigationCameraThrottle.cancel();
          unawaited(_startNavigationTracking());
          final targetPoint = next.navigationTarget!.point;
          unawaited(_fetchRoute(targetPoint));
        }
        // Navigation visuals are updated only by accepted GPS fixes. Raw fixes
        // still update LandMapState for diagnostics and survey source data.
        return;
      }

      if (currentChanged) {
        if (_isLocating && next.current != null && mounted) {
          setState(() => _isLocating = false);
        }
        _followCurrentLocationIfNeeded(_liveDisplayPosition ?? next.current);
      }

      if (previous?.navigationTarget != null) {
        unawaited(_stopNavigationTracking());
        _clearRoute();
      }

      if (nextLen == 0) return;

      final pointsChanged = previous == null || previous.points != next.points;
      if (!pointsChanged) return;

      final viewingSavedRecord =
          next.activeFieldId != null || next.activeFieldName != null;
      if (viewingSavedRecord) {
        _followCurrentLocation = false;
        _focusOnPoints(next.points);
        return;
      }

      if (_skipNextFieldPointsFocus) {
        _skipNextFieldPointsFocus = false;
        return;
      }

      if (_fieldTrackingSubscription != null &&
          _followCurrentLocation &&
          next.current != null) {
        _followCurrentLocationIfNeeded(next.current);
        return;
      }

      if (prevLen != nextLen || prevLen == 0) {
        _focusOnPoints(next.points);
      }
    });

    Future.microtask(() async {
      await _startServiceStatusListener();
      await _loadSavedMarkers();
      await _syncLocationAvailability();
    });
  }

  @override
  void reassemble() {
    super.reassemble();
    if (!mounted) return;
    Navigator.of(
      context,
      rootNavigator: true,
    ).popUntil((route) => route is! PopupRoute);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _interactionCooldownTimer?.cancel();
    _providerSwitchTimer?.cancel();
    _navigationCameraThrottle.cancel();
    _landMapSubscription?.close();
    _fieldTrackingSubscription?.cancel();
    _serviceStatusSubscription?.cancel();
    _navigationTrackingSubscription?.cancel();
    _navigationCompassSubscription?.cancel();
    _orientationCompassSubscription?.cancel();
    _positionAnimationController.dispose();
    _headingAnimationController.dispose();
    _googleMarkerIcons.dispose();
    if (_isFullscreen) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
    _placeController.dispose();
    _nameController.dispose();
    _phoneController.dispose();
    _descriptionController.dispose();
    _claimantNameController.dispose();
    _claimantPhoneController.dispose();
    _plotNumberController.dispose();
    _landUseController.dispose();
    super.dispose();
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    _appInForeground = state == AppLifecycleState.resumed;
    _syncMapVisibility();
  }

  Future<void> _syncLocationAvailability() async {
    // Serialize concurrent calls (e.g. initState + lifecycle resume arriving
    // together) so only one can reach _initLocationAndCenter at a time.
    if (!mounted || !_canRenderMap || _isLocating || _isSyncingLocation) return;
    _isSyncingLocation = true;
    try {
      final enabled = await Geolocator.isLocationServiceEnabled();
      if (!mounted) return;
      if (!enabled) {
        await _handleLocationServiceDisabled();
        return;
      }

      final permission = await Geolocator.checkPermission();
      if (!mounted) return;

      if (permission == LocationPermission.deniedForever) {
        const err =
            'Location permission permanently denied. Enable it in settings.';
        setState(() => _locationError = err);
        return;
      }

      if (permission == LocationPermission.denied) {
        const err = 'Location Permission denied';
        setState(() => _locationError = err);
        return;
      }

      if (!_navigationCameraActive) {
        _startContinuousPositionStream();
      }

      final current = ref.read(landMapProvider).current;
      if (current == null || _isLocationAccessError(_locationError)) {
        await _initLocationAndCenter();
        if (mounted &&
            !_navigationCameraActive &&
            !_isLocationAccessError(_locationError)) {
          _startContinuousPositionStream();
        }
      }
    } finally {
      _isSyncingLocation = false;
    }
  }

  bool _isLocationAccessError(String? err) {
    if (err == null) return false;
    return err.contains('Permission denied') ||
        err.contains('permanently denied') ||
        err.contains('enable location services');
  }

  Future<void> _startServiceStatusListener() async {
    await _serviceStatusSubscription?.cancel();
    _serviceStatusSubscription = Geolocator.getServiceStatusStream().listen(
      (status) async {
        if (!mounted) return;

        if (status == ServiceStatus.disabled) {
          await _handleLocationServiceDisabled();
          return;
        }

        if (!_isLocating) {
          await _syncLocationAvailability();
        }
      },
      onError: (_) {
        if (!mounted) return;
        Future.microtask(_syncLocationAvailability);
      },
    );
  }

  Future<void> _handleLocationServiceDisabled() async {
    await _fieldTrackingSubscription?.cancel();
    _fieldTrackingSubscription = null;
    await _navigationTrackingSubscription?.cancel();
    _navigationTrackingSubscription = null;
    if (!mounted) return;

    const err = 'Please enable location services.';
    setState(() {
      _isLocating = false;
      _locationError = err;
      _navigationCameraActive = false;
      _followCurrentLocation = true;
    });
  }

  _MapLocationBlockReason _locationBlockReasonFromError(String err) {
    if (err.contains('enable location services')) {
      return _MapLocationBlockReason.serviceOff;
    }
    if (err.contains('permanently denied')) {
      return _MapLocationBlockReason.permissionForever;
    }
    return _MapLocationBlockReason.permissionDenied;
  }

  Future<void> _showLocationAccessDialog(
    String err, {
    Future<void> Function()? onAccessRestored,
  }) async {
    if (!mounted || _locationDialogVisible) return;
    _locationDialogVisible = true;
    final reason = _locationBlockReasonFromError(err);

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (dialogContext) => _MapLocationRequiredDialog(
        reason: reason,
        onRetry: () {
          _locationDialogVisible = false;
          Navigator.of(dialogContext).pop();
          Future.microtask(onAccessRestored ?? _initLocationAndCenter);
        },
        onTurnOnService: () async {
          // Pop first so the dialog is gone while the user is in settings.
          _locationDialogVisible = false;
          Navigator.of(dialogContext).pop();
          // Open device location settings. The _startServiceStatusListener
          // stream already listens for ServiceStatus.enabled and calls
          // _syncLocationAvailability automatically — no polling needed.
          await Geolocator.openLocationSettings();
        },
        onOpenSettings: () async {
          _locationDialogVisible = false;
          Navigator.of(dialogContext).pop();
          // Only reached for permissionForever — open app-permission settings.
          await Geolocator.openAppSettings();
          if (!mounted) return;
          await _syncLocationAvailability();
        },
      ),
    );

    _locationDialogVisible = false;
  }

  void _dismissLocationAccessDialog() {
    if (!_locationDialogVisible || !mounted) return;
    final nav = Navigator.of(context, rootNavigator: true);
    if (nav.canPop()) nav.pop();
    _locationDialogVisible = false;
  }

  void _toggleBottomActionBar() {
    setState(() {
      _showBottomActionBar = !_showBottomActionBar;
    });
  }

  Future<void> _initLocationAndCenter() async {
    if (!mounted) return;
    setState(() {
      _isLocating = true;
      _locationError = null;
    });

    String? err;
    try {
      err = await ref
          .read(landMapProvider.notifier)
          .initLocation()
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      err = ref.read(landMapProvider).current != null
          ? null
          : 'Location request timed out.';
    }

    if (!mounted) return;

    final st = ref.read(landMapProvider);
    if (st.current != null) {
      _followCurrentLocation = true;
      _cameraController.move(st.current!, 17);
      err = null;
    }

    setState(() {
      _isLocating = false;
      _locationError = err;
    });
    if (_isLocationAccessError(err)) {
      await _fieldTrackingSubscription?.cancel();
      _fieldTrackingSubscription = null;
    } else {
      _dismissLocationAccessDialog();
      if (!_navigationCameraActive) {
        _startContinuousPositionStream();
      }
    }
  }

  Future<void> _recenterToCurrentLocation() async {
    if (_isLocating) return;
    final current =
        _navigationDisplayPosition ?? ref.read(landMapProvider).current;
    if (current != null) {
      _followCurrentLocation = true;
      _cameraController.move(current, _clampZoom(max(_currentZoom, 17)));
      _startContinuousPositionStream();
      // unawaited(ref.read(landMapProvider.notifier).refreshLocation());
      return;
    }

    // No position at all yet (true first launch, or permission just granted).
    // Show spinner until we get something.
    setState(() {
      _isLocating = true;
      _locationError = null;
    });

    final accessErr = await ref
        .read(landMapProvider.notifier)
        .requestLocationAccess();
    if (!mounted) return;
    if (accessErr != null) {
      setState(() {
        _isLocating = false;
        _locationError = accessErr;
      });
      unawaited(
        _showLocationAccessDialog(
          accessErr,
          onAccessRestored: _recenterToCurrentLocation,
        ),
      );
      return;
    }

    await ref.read(landMapProvider.notifier).refreshLocation();
    if (!mounted) return;

    final now = ref.read(landMapProvider).current;
    if (now != null) {
      _followCurrentLocation = true;
      _cameraController.move(now, _clampZoom(max(_currentZoom, 17)));
    }

    setState(() {
      _isLocating = false;
      _locationError = null;
    });
    _startContinuousPositionStream();
  }

  Future<void> _addCurrentPointToDistance() async {
    if (_isLocating) return;
    setState(() {
      _isLocating = true;
      _locationError = null;
    });

    final accessErr = await ref
        .read(landMapProvider.notifier)
        .requestLocationAccess();
    if (!mounted) return;
    if (accessErr != null) {
      setState(() {
        _isLocating = false;
        _locationError = accessErr;
      });
      unawaited(
        _showLocationAccessDialog(
          accessErr,
          onAccessRestored: _addCurrentPointToDistance,
        ),
      );
      return;
    }

    final err = await ref.read(landMapProvider.notifier).refreshLocation();
    if (!mounted) return;

    final now = ref.read(landMapProvider).current;
    if (now != null) {
      _addDistancePoint(now);
    }

    setState(() {
      _isLocating = false;
      _locationError = err;
    });

    if (err != null) _snack(err);
  }

  Future<void> _loadSavedMarkers() async {
    final box = Hive.box('landbox');
    final markerItems =
        box.values
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .where((e) {
              final entityType = e['entityType']?.toString();
              return entityType == 'marker' || entityType == 'point';
            })
            .map(
              (e) => _PlacedMarker(
                id: e['id'].toString(),
                point: _extractMarkerPoint(e),
                label: _extractMarkerLabel(e),
                createdAt: DateTime.tryParse(e['createdAt']?.toString() ?? ''),
              ),
            )
            .toList()
          ..sort((a, b) {
            final aTs = a.createdAt?.millisecondsSinceEpoch ?? 0;
            final bTs = b.createdAt?.millisecondsSinceEpoch ?? 0;
            return bTs.compareTo(aTs);
          });

    if (!mounted) return;
    setState(() {
      _savedMarkers = markerItems;
    });
  }

  LatLng _extractMarkerPoint(Map<String, dynamic> item) {
    final points = (item['points'] as List?) ?? const [];
    if (points.isNotEmpty && points.first is Map) {
      final first = Map<String, dynamic>.from(points.first as Map);
      final lat = (first['lat'] as num?)?.toDouble();
      final lng = (first['lng'] as num?)?.toDouble();
      if (lat != null && lng != null) {
        return LatLng(lat, lng);
      }
    }

    return LatLng(
      (item['lat'] as num).toDouble(),
      (item['lng'] as num).toDouble(),
    );
  }

  String _extractMarkerLabel(Map<String, dynamic> item) {
    final direct = item['label']?.toString().trim() ?? '';
    if (direct.isNotEmpty) return direct;

    final labels = item['labels'];
    if (labels is List && labels.isNotEmpty) {
      final first = labels.first?.toString().trim() ?? '';
      if (first.isNotEmpty) return first;
    }
    return '';
  }

  Future<void> _addMarkerAt(LatLng point) async {
    if (_isMarkerSaving) return;
    final draft = await _promptMarkerDetails(point);
    if (draft == null) return;
    setState(() => _isMarkerSaving = true);
    try {
      final box = Hive.box('landbox');
      final ellipsoid = ref.read(referenceEllipsoidProvider);
      final id = const Uuid().v4();
      final now = DateTime.now().toIso8601String();
      final label = draft.label.trim();
      final payload = WorkspaceContext.stampRecord({
        'id': id,
        'entityType': 'point',
        'type': 'point',
        'name': draft.name,
        'place': draft.place,
        'description': draft.description,
        'pendingPhotos': draft.photos,
        'recordPhotos': draft.photos,
        if (label.isNotEmpty) 'label': label,
        if (label.isNotEmpty) 'labels': [label],
        'referenceEllipsoid': ellipsoid.name,
        'points': [
          {'order': 0, 'lat': point.latitude, 'lng': point.longitude},
        ],
        'syncStatus': 'pending',
        'syncError': null,
        'createdAt': now,
        'updatedAt': now,
      });
      await box.put(id, payload);
      if (!mounted) return;
      setState(() {
        _activeTool = _MapTool.none;
      });
      await _loadSavedMarkers();
      if (!mounted) return;
      _snack(context.l10n.t('Location saved locally. Sync queued.'));
    } finally {
      if (mounted) {
        setState(() => _isMarkerSaving = false);
      }
    }
  }

  Future<void> _addMarkerAtCurrentLocation() async {
    if (_isLocating || _isMarkerSaving) return;

    setState(() {
      _isLocating = true;
      _locationError = null;
    });

    final err = await ref.read(landMapProvider.notifier).refreshLocation();
    if (!mounted) return;

    final current = ref.read(landMapProvider).current;
    setState(() {
      _isLocating = false;
      _locationError = err;
    });

    if (err != null) {
      _snack(err);
      return;
    }
    if (current == null) {
      _snack(context.l10n.t('No current location available.'));
      return;
    }

    await _addMarkerAt(current);
  }

  Future<_MarkerDraft?> _promptMarkerDetails(LatLng point) async {
    final resolvedPlace = await ref.read(recordPlaceResolverProvider).resolve([
      point,
    ]);
    if (!mounted) return null;
    final nameController = TextEditingController();
    final labelController = TextEditingController();
    final placeController = TextEditingController(text: resolvedPlace ?? '');
    final descriptionController = TextEditingController();
    final photoDraft = RecordPhotoDraft();
    try {
      final result = await showModalBottomSheet<_MarkerDraft>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetContext) {
          final bottomInset = MediaQuery.of(sheetContext).viewInsets.bottom;
          return Padding(
            padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          sheetContext,
                        ).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    sheetContext.l10n.t('Save location'),
                    style: GoogleFonts.inter(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                      color: Theme.of(sheetContext).colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    sheetContext.l10n.t(
                      'Add location name and point label before saving.',
                    ),
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      color: Theme.of(
                        sheetContext,
                      ).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 20),
                  _requiredSheetLabel(sheetContext, 'Name'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: nameController,
                    autofocus: true,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    onSubmitted: (_) {
                      FocusScope.of(sheetContext).nextFocus();
                    },
                    decoration: _sheetInputDecoration(
                      hint: sheetContext.l10n.t(
                        'e.g. Home, Office, Farm Entrace',
                      ),
                      icon: HugeIcons.strokeRoundedLocation01,
                    ),
                  ),
                  const SizedBox(height: 12),
                  _requiredSheetLabel(sheetContext, 'Description'),
                  const SizedBox(height: 8),
                  TextField(
                    controller: placeController,
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.next,
                    decoration: _sheetInputDecoration(
                      hint: sheetContext.l10n.t(
                        'Place resolved from coordinates',
                      ),
                      icon: HugeIcons.strokeRoundedMapsLocation01,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: descriptionController,
                    minLines: 2,
                    maxLines: 3,
                    textInputAction: TextInputAction.next,
                    decoration: _sheetInputDecoration(
                      hint: sheetContext.l10n.t('Description *'),
                      icon: HugeIcons.strokeRoundedNote01,
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: labelController,
                    textCapitalization: TextCapitalization.characters,
                    textInputAction: TextInputAction.done,
                    onSubmitted: (_) {
                      final name = nameController.text.trim();
                      final description = descriptionController.text.trim();
                      if (photoDraft.busy) return;
                      if (name.isEmpty || description.isEmpty) return;
                      Navigator.of(sheetContext).pop(
                        _MarkerDraft(
                          name: name,
                          label: labelController.text.trim(),
                          place: placeController.text.trim(),
                          description: description,
                          photos: photoDraft.photos,
                        ),
                      );
                    },
                    decoration: _sheetInputDecoration(
                      hint: sheetContext.l10n.t('Point label (e.g. A1, P1)'),
                      icon: HugeIcons.strokeRoundedTag01,
                    ),
                  ),
                  const SizedBox(height: 16),
                  RecordPhotoPicker(draft: photoDraft),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(sheetContext).pop(null),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(sheetContext.l10n.t('Cancel')),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            final name = nameController.text.trim();
                            final description = descriptionController.text
                                .trim();
                            if (photoDraft.busy) return;
                            if (name.isNotEmpty && description.isNotEmpty) {
                              Navigator.of(sheetContext).pop(
                                _MarkerDraft(
                                  name: name,
                                  label: labelController.text.trim(),
                                  place: placeController.text.trim(),
                                  description: description,
                                  photos: photoDraft.photos,
                                ),
                              );
                            } else {
                              _snack(
                                sheetContext.l10n.t(
                                  'Name and description are required.',
                                ),
                              );
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Theme.of(
                              sheetContext,
                            ).colorScheme.primary,
                            foregroundColor: Theme.of(
                              sheetContext,
                            ).colorScheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: Text(
                            sheetContext.l10n.t('Save'),
                            style: GoogleFonts.inter(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      );
      if (result != null) photoDraft.commit();
      return result;
    } finally {
      photoDraft.dispose();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        nameController.dispose();
        labelController.dispose();
        placeController.dispose();
        descriptionController.dispose();
      });
    }
  }

  Future<void> _deleteMarker(String id) async {
    final box = Hive.box('landbox');
    await box.delete(id);
    if (!mounted) return;
    await _loadSavedMarkers();
    if (!mounted) return;
    _snack(context.l10n.t('Marker deleted'));
  }

  void _addDistancePoint(LatLng point) {
    setState(() {
      _distancePoints = [..._distancePoints, point];
      _distanceLabels = [..._distanceLabels, '${_distancePoints.length}'];
    });
  }

  void _undoDistancePoint() {
    if (_distancePoints.isEmpty) return;
    setState(() {
      _distancePoints = [..._distancePoints]..removeLast();
      _distanceLabels = [..._distanceLabels]..removeLast();
    });
  }

  void _clearDistancePoints() {
    setState(() {
      _distancePoints = const [];
      _distanceLabels = const [];
    });
  }

  Future<void> _saveDistanceRecord({
    required String name,
    String? place,
    String? phone,
    String? description,
    List<Map<String, String>> photos = const [],
  }) async {
    final points = List<LatLng>.from(_distancePoints);
    final labels = List<String>.from(_distanceLabels);
    if (points.length < 2) {
      _snack(context.l10n.t('Add at least 2 points to save a distance.'));
      return;
    }

    final box = Hive.box('landbox');
    final ellipsoid = ref.read(referenceEllipsoidProvider);
    final id = const Uuid().v4();
    final now = DateTime.now().toIso8601String();
    await box.put(
      id,
      WorkspaceContext.stampRecord({
        'id': id,
        'entityType': 'polyline',
        'type': 'polyline',
        'pendingPhotos': photos,
        'recordPhotos': photos,
        'name': name,
        'referenceEllipsoid': ellipsoid.name,
        if ((place ?? '').trim().isNotEmpty) 'place': place!.trim(),
        if ((phone ?? '').trim().isNotEmpty) 'phone': phone!.trim(),
        if ((description ?? '').trim().isNotEmpty)
          'description': description!.trim(),
        if (labels.isNotEmpty) 'labels': labels,
        'points': points
            .asMap()
            .entries
            .map(
              (entry) => {
                'order': entry.key,
                'lat': entry.value.latitude,
                'lng': entry.value.longitude,
              },
            )
            .toList(),
        'syncStatus': 'pending',
        'syncError': null,
        'createdAt': now,
        'updatedAt': now,
      }),
    );

    if (!mounted) return;
    setState(() {
      _distancePoints = const [];
      _activeTool = _MapTool.none;
    });
    _snack(context.l10n.t('Distance saved locally. Sync queued.'));
  }

  double _totalDistanceMeters() {
    if (_distancePoints.length < 2) return 0;
    double total = 0;
    for (int i = 0; i < _distancePoints.length - 1; i++) {
      total += _distanceCalculator.as(
        LengthUnit.Meter,
        _distancePoints[i],
        _distancePoints[i + 1],
      );
    }
    return total;
  }

  String _formatDistance(double meters, DistanceUnit unit) {
    return MeasurementFormatter.distance(meters, unit);
  }

  List<Marker> _buildSegmentDistanceMarkers(
    List<LatLng> points, {
    required DistanceUnit unit,
    required Color color,
    bool closeLoop = false,
  }) {
    if (points.length < 2) return const [];

    final out = <Marker>[];
    for (int i = 0; i < points.length - 1; i++) {
      final a = points[i];
      final b = points[i + 1];
      final meters = _distanceCalculator.as(LengthUnit.Meter, a, b);
      final text = _formatDistance(meters, unit);
      final mid = LatLng(
        (a.latitude + b.latitude) / 2,
        (a.longitude + b.longitude) / 2,
      );
      final markerWidth = (text.length * 7.5 + 28).clamp(60.0, 120.0);
      out.add(
        Marker(
          width: markerWidth,
          height: 34,
          point: mid,
          child: _SegmentDistancePill(text: text, color: color),
        ),
      );
    }

    if (closeLoop && points.length >= 3) {
      final a = points.last;
      final b = points.first;
      final meters = _distanceCalculator.as(LengthUnit.Meter, a, b);
      final text = _formatDistance(meters, unit);
      final mid = LatLng(
        (a.latitude + b.latitude) / 2,
        (a.longitude + b.longitude) / 2,
      );
      final markerWidth = (text.length * 7.5 + 28).clamp(60.0, 120.0);
      out.add(
        Marker(
          width: markerWidth,
          height: 34,
          point: mid,
          child: _SegmentDistancePill(text: text, color: color),
        ),
      );
    }

    return out;
  }

  List<Marker> _buildFieldMeasurements(
    List<LatLng> points,
    DistanceUnit unit,
    Color color,
  ) {
    if (points.length < 3) {
      return _buildSegmentDistanceMarkers(points, unit: unit, color: color);
    }
    final style = (
      unit,
      color,
      _measurementZoom,
      _measurementRotation,
      MediaQuery.textScalerOf(context),
      Directionality.of(context),
      Localizations.localeOf(context),
    );
    if (_cachedMeasurementStyle == style &&
        listEquals(points, _cachedMeasurementPoints)) {
      return _cachedMeasurements;
    }
    final area = _calculateAreaSqm(points);
    if (area <= 0) {
      return _buildSegmentDistanceMarkers(
        points,
        unit: unit,
        color: color,
        closeLoop: true,
      );
    }
    final areaText =
        '${context.l10n.t('Area')} · ${MeasurementFormatter.area(area, unit)}';
    final edgeTexts = List.generate(
      points.length,
      (i) => _formatDistance(
        _distanceCalculator.as(
          LengthUnit.Meter,
          points[i],
          points[(i + 1) % points.length],
        ),
        unit,
      ),
    );
    Size labelSize(String text) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
        ),
        textDirection: Directionality.of(context),
        textScaler: MediaQuery.textScalerOf(context),
      )..layout();
      final size = Size(painter.width + 24, painter.height + 16);
      painter.dispose();
      return size;
    }

    final areaSize = labelSize(areaText);
    final edgeSizes = edgeTexts.map(labelSize).toList();
    final layout = layoutPolygonLabels(
      points: points,
      zoom: _measurementZoom,
      rotation: _measurementRotation,
      areaSize: areaSize,
      edgeSizes: edgeSizes,
    );
    Marker label(LatLng point, String text, Size size) => Marker(
      point: point,
      width: size.width,
      height: size.height,
      rotate: true,
      child: _SegmentDistancePill(text: text, color: color, centered: true),
    );
    final result = <Marker>[
      for (final edge in layout.edges)
        label(edge.point, edgeTexts[edge.edge], edgeSizes[edge.edge]),
      if (layout.area != null) label(layout.area!, areaText, areaSize),
    ];
    _cachedMeasurementStyle = style;
    _cachedMeasurementPoints = List.of(points);
    _cachedMeasurements = result;
    return result;
  }

  Future<void> _toggleFullscreen() async {
    if (_isFullscreen) {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    } else {
      await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    }
    if (!mounted) return;
    setState(() => _isFullscreen = !_isFullscreen);
  }

  double _clampZoom(double zoom) => zoom.clamp(_minZoom, _maxZoom);

  @override
  bool get wantKeepAlive => true;

  void _restorePreferences() {
    final box = Hive.box('landbox');
    final preferences = MapDisplayPreferences(box);
    final savedType = _mapTypeFromRaw(preferences.mapTypeName);
    final savedProvider = preferences.prefersGoogleMap;

    final fieldLayer = box.get(_layerFieldPrefKey);
    final distanceLayer = box.get(_layerDistancePrefKey);
    final markerLayer = box.get(_layerMarkerPrefKey);

    if (!mounted) return;
    setState(() {
      _preferredMapType = savedType ?? MapType.hybrid;
      _preferredGoogleMap = savedProvider;
      _providerPreferencesReady = !savedProvider;
      if (fieldLayer is bool) _showFieldLayer = fieldLayer;
      if (distanceLayer is bool) _showDistanceLayer = distanceLayer;
      if (markerLayer is bool) _showMarkerLayer = markerLayer;
    });
    final access = ref.read(entitlementProvider).asData?.value;
    if (access != null) _applyMapAccess(access);
  }

  void _applyMapAccess(Map<String, FeatureDecision> access) {
    if (!_providerPreferencesReady && mounted) {
      setState(() => _providerPreferencesReady = true);
    }
    if (_useGoogleMap && access['map.google_maps']?.allowed != true) {
      _providerSwitchTimer?.cancel();
      _providerSwitchGeneration++;
      _cameraController.useFlutterMap();
      if (mounted) {
        setState(() {
          _useGoogleMap = false;
          _isProviderSwitching = false;
        });
      }
    } else if (!_useGoogleMap &&
        _preferredGoogleMap &&
        !_isProviderSwitching &&
        access['map.google_maps']?.allowed == true) {
      unawaited(_startProviderSwitch(true, persist: false));
    }
    final key = _preferredMapType == MapType.normal
        ? 'map.standard_basemap'
        : 'map.satellite_and_hybrid';
    final next = access[key]?.allowed == true
        ? _preferredMapType
        : MapType.normal;
    if (mounted && next != _currentMapType) {
      setState(() => _currentMapType = next);
    }
  }

  Future<void> _saveMapTypePreference(MapType type) =>
      MapDisplayPreferences(Hive.box('landbox')).saveMapType(type.name);

  Future<void> _saveLayerPreference(String key, bool value) async {
    final box = Hive.box('landbox');
    await box.put(key, value);
  }

  Future<void> _saveMapProviderPreference(bool useGoogle) =>
      MapDisplayPreferences(Hive.box('landbox')).saveMapProvider(useGoogle);

  MapType? _mapTypeFromRaw(String raw) {
    for (final type in MapType.values) {
      if (type.name == raw) return type;
    }
    return null;
  }

  Future<void> _changeMapType(MapType type, BuildContext sheetContext) async {
    if (_currentMapType == type) {
      Navigator.pop(sheetContext);
      return;
    }
    Navigator.pop(sheetContext);
    final allowed = await checkFeatureAccess(
      context,
      ref,
      type == MapType.normal
          ? 'map.standard_basemap'
          : 'map.satellite_and_hybrid',
      openPlansOnDenied: true,
    );
    if (!mounted || !allowed) return;
    setState(() {
      _currentMapType = type;
      _preferredMapType = type;
      _isMapTypeSwitching = true;
    });
    await _saveMapTypePreference(type);

    Future.delayed(const Duration(milliseconds: 700), () {
      if (!mounted) return;
      setState(() => _isMapTypeSwitching = false);
    });
  }

  Future<void> _changeMapProvider(
    bool useGoogle,
    BuildContext sheetContext,
  ) async {
    if (_isProviderSwitching || useGoogle == _useGoogleMap) {
      Navigator.pop(sheetContext);
      return;
    }
    if (useGoogle) {
      final allowed = await checkFeatureAccess(
        context,
        ref,
        'map.google_maps',
        openPlansOnDenied: true,
      );
      if (!mounted || !allowed) return;
    }
    if (sheetContext.mounted) Navigator.pop(sheetContext);
    await _startProviderSwitch(useGoogle);
  }

  Future<void> _startProviderSwitch(
    bool useGoogle, {
    bool persist = true,
  }) async {
    if (!mounted || _isProviderSwitching || useGoogle == _useGoogleMap) return;

    final generation = ++_providerSwitchGeneration;
    _providerSwitchTimer?.cancel();
    _googleStartFailed = false;
    if (persist) {
      await _saveMapProviderPreference(useGoogle);
      if (!mounted || generation != _providerSwitchGeneration) return;
      _preferredGoogleMap = useGoogle;
    }
    if (useGoogle) {
      try {
        final camera = _mapController.camera;
        _providerCenter = camera.center;
        _providerZoom = camera.zoom;
        _providerRotation = camera.rotation;
      } catch (_) {
        _providerCenter ??= ref.read(landMapProvider).current;
        _providerZoom ??= _currentZoom;
      }
      final position = google.CameraPosition(
        target: toGoogleLatLng(
          _providerCenter ?? const LatLng(-6.7924, 39.2083),
        ),
        zoom: _providerZoom ?? _defaultMapZoom,
        bearing: googleBearingForRotation(_providerRotation),
      );
      _cameraController.beginGoogle(position);
      setState(() {
        _useGoogleMap = true;
        _isProviderSwitching = true;
      });
      _providerSwitchTimer = Timer(const Duration(seconds: 10), () {
        if (!mounted || generation != _providerSwitchGeneration) return;
        setState(() {
          _googleStartFailed = true;
          _isProviderSwitching = false;
        });
      });
      return;
    }

    _cameraController.useFlutterMap();
    setState(() {
      _useGoogleMap = false;
      _preferredGoogleMap = false;
      _isProviderSwitching = true;
    });
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted || generation != _providerSwitchGeneration) return;
    setState(() => _isProviderSwitching = false);
  }

  Future<void> _handleMapLongPress(LatLng latLng) async {
    if (_activeTool == _MapTool.marker) {
      await _addMarkerAt(latLng);
      return;
    }
    if (_activeTool == _MapTool.distance) {
      _addDistancePoint(latLng);
      return;
    }
    if (_activeTool != _MapTool.none) return;
    if (!_showFieldLayer) {
      _snack(context.l10n.t('Turn on the Field layer to add area points.'));
      return;
    }
    _skipNextFieldPointsFocus = true;
    final err = ref.read(landMapProvider.notifier).addPointAt(latLng);
    if (err != null && mounted) {
      _skipNextFieldPointsFocus = false;
      _snack(err);
    }
  }

  void _startGoogleMapInteraction() {
    _cameraController.cancelPendingMoves();
    _interactionCooldownTimer?.cancel();
    _navigationCameraThrottle.cancel();
    if (!_userIsInteracting || _followCurrentLocation) {
      setState(() {
        _userIsInteracting = true;
        _followCurrentLocation = false;
      });
    }
  }

  void _endGoogleMapInteraction() {
    _interactionCooldownTimer?.cancel();
    _interactionCooldownTimer = Timer(
      _navigationCameraActive
          ? const Duration(seconds: 5)
          : const Duration(seconds: 2),
      () {
        if (!mounted || !_useGoogleMap) return;
        setState(() => _userIsInteracting = false);
        if (_navigationCameraActive) {
          _updateNavigationCamera();
        } else if (_orientationLocked) {
          _applyOrientationRotation();
        }
      },
    );
  }

  Set<google.Marker> _buildGoogleMarkers(List<Marker> markers) {
    final result = <google.Marker>{};
    _googleMarkerIcons.beginFrame();
    for (var i = 0; i < markers.length; i++) {
      final marker = markers[i];
      final child = marker.child;
      var kind = GoogleMarkerIconKind.point;
      var color = const Color(0xFF001F3F);
      var text = '';
      var rotation = 0.0;
      var displayPoint = marker.point;
      VoidCallback? onTap;
      if (child is _PointMarker) {
        color = child.color;
        text = '${child.index}';
      } else if (child is _SegmentDistancePill) {
        kind = GoogleMarkerIconKind.label;
        color = child.color;
        text = child.text;
      } else if (child is _DistancePointMarker) {
        color = Colors.orange.shade700;
        text = child.label;
      } else if (child is _NavigationTargetVertexMarker) {
        color = Colors.teal.shade700;
        text = child.label;
      } else if (child is _NavigationArrowMarker) {
        color = Colors.teal.shade700;
        kind = GoogleMarkerIconKind.arrow;
        displayPoint = _navigationDisplayPosition ?? marker.point;
        final target = ref.read(landMapProvider).navigationTarget;
        rotation = target == null
            ? child.bearing
            : _bearingDegrees(
                displayPoint,
                _nextRouteGuidancePoint(displayPoint, target.point),
              );
      } else if (child is _NavigationDestinationMarker) {
        color = Colors.teal.shade700;
        text = 'F';
      } else if (child is _NavigationTargetMarker) {
        color = Colors.teal.shade700;
        text = 'X';
      } else if (child is _CurrentMarker) {
        color = Colors.blue.shade700;
        text = '•';
        displayPoint = _liveDisplayPosition ?? marker.point;
      } else if (child is GestureDetector && child.child is _SavedMarkerPin) {
        color = Colors.deepOrange;
        final label = (child.child! as _SavedMarkerPin).label.trim();
        text = label.substring(0, min(2, label.length)).toUpperCase();
        onTap = child.onTap;
      }
      result.add(
        google.Marker(
          markerId: google.MarkerId('overlay_$i'),
          position: toGoogleLatLng(displayPoint),
          anchor:
              kind == GoogleMarkerIconKind.label &&
                  !(child is _SegmentDistancePill && child.centered)
              ? const Offset(0.5, 1)
              : const Offset(0.5, 0.5),
          icon: _googleMarkerIcons.get(
            kind: kind,
            text: text,
            color: color,
            onReady: () => _notifyGoogleVisuals(force: true),
          ),
          flat: kind == GoogleMarkerIconKind.arrow,
          rotation: rotation,
          consumeTapEvents: onTap != null,
          onTap: onTap,
        ),
      );
    }
    _googleMarkerIcons.endFrame();
    return result;
  }

  void _focusOnPoints(List<LatLng> points) {
    if (points.isEmpty) return;
    if (points.length == 1) {
      _cameraController.move(points.first, _clampZoom(18));
      return;
    }

    double minLat = points.first.latitude;
    double maxLat = points.first.latitude;
    double minLng = points.first.longitude;
    double maxLng = points.first.longitude;

    for (final p in points) {
      if (p.latitude < minLat) minLat = p.latitude;
      if (p.latitude > maxLat) maxLat = p.latitude;
      if (p.longitude < minLng) minLng = p.longitude;
      if (p.longitude > maxLng) maxLng = p.longitude;
    }

    final center = LatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2);
    final diagonal = Geolocator.distanceBetween(minLat, minLng, maxLat, maxLng);

    double zoom;
    if (diagonal < 40) {
      zoom = 18;
    } else if (diagonal < 100) {
      zoom = 17;
    } else if (diagonal < 250) {
      zoom = 16;
    } else if (diagonal < 600) {
      zoom = 15;
    } else if (diagonal < 1200) {
      zoom = 14;
    } else {
      zoom = 13;
    }

    _cameraController.move(center, _clampZoom(zoom));
  }

  bool _isUserMapEventSource(MapEventSource source) {
    return switch (source) {
      MapEventSource.dragStart ||
      MapEventSource.onDrag ||
      MapEventSource.dragEnd ||
      MapEventSource.multiFingerGestureStart ||
      MapEventSource.onMultiFinger ||
      MapEventSource.multiFingerEnd ||
      MapEventSource.flingAnimationController ||
      MapEventSource.doubleTap ||
      MapEventSource.doubleTapHold ||
      MapEventSource.doubleTapZoomAnimationController ||
      MapEventSource.scrollWheel ||
      MapEventSource.cursorKeyboardRotation ||
      MapEventSource.keyboard => true,
      _ => false,
    };
  }

  void _followCurrentLocationIfNeeded(LatLng? current) {
    if (!_canRenderMap ||
        !_followCurrentLocation ||
        _userIsInteracting ||
        current == null) {
      return;
    }

    _cameraController.move(current, _clampZoom(max(_currentZoom, 17)));
  }

  List<LatLng> _targetPoints(LandNavigationTarget target) {
    return target.points.isEmpty ? [target.point] : target.points;
  }

  LatLng _navigationPointForCurrent(
    LatLng current,
    LandNavigationTarget target,
  ) {
    final points = _targetPoints(target);
    if (points.length == 1) return points.first;

    final kind = target.kind.toLowerCase();
    if (kind != 'polygon' && kind != 'polyline') return target.point;

    return _nearestPointOnTargetSegments(
      current,
      points,
      closeLoop: kind == 'polygon' && points.length >= 3,
    );
  }

  LatLng _nearestPointOnTargetSegments(
    LatLng current,
    List<LatLng> points, {
    required bool closeLoop,
  }) {
    if (points.length == 1) return points.first;

    LatLng bestPoint = points.first;
    double bestDistance = double.infinity;
    final segmentCount = closeLoop ? points.length : points.length - 1;

    for (int i = 0; i < segmentCount; i++) {
      final start = points[i];
      final end = points[(i + 1) % points.length];
      final candidate = _nearestPointOnSegment(current, start, end);
      final distance = _distanceCalculator.as(
        LengthUnit.Meter,
        current,
        candidate,
      );
      if (distance < bestDistance) {
        bestDistance = distance;
        bestPoint = candidate;
      }
    }

    return bestPoint;
  }

  LatLng _nearestPointOnSegment(LatLng point, LatLng start, LatLng end) {
    final latScale = 111320.0;
    final lngScale = latScale * cos(point.latitude * pi / 180.0);

    final px = point.longitude * lngScale;
    final py = point.latitude * latScale;
    final ax = start.longitude * lngScale;
    final ay = start.latitude * latScale;
    final bx = end.longitude * lngScale;
    final by = end.latitude * latScale;

    final dx = bx - ax;
    final dy = by - ay;
    final lengthSquared = dx * dx + dy * dy;
    if (lengthSquared == 0) return start;

    final t = (((px - ax) * dx + (py - ay) * dy) / lengthSquared).clamp(
      0.0,
      1.0,
    );

    final nearestX = ax + dx * t;
    final nearestY = ay + dy * t;
    return LatLng(nearestY / latScale, nearestX / lngScale);
  }

  void _clearNavigationTarget() {
    ref.read(landMapProvider.notifier).clearNavigationTarget();
    _clearRoute();
  }

  void _clearViewedRecord() {
    ref.read(landMapProvider.notifier).clearPoints();
    ref.read(landMapProvider.notifier).exitEditingMode();
  }

  double _calculatePerimeterMeters(List<LatLng> points) {
    if (points.length < 2) return 0;
    double perimeter = 0;
    for (int i = 0; i < points.length - 1; i++) {
      perimeter += _distanceCalculator.as(
        LengthUnit.Meter,
        points[i],
        points[i + 1],
      );
    }
    if (points.length >= 3) {
      perimeter += _distanceCalculator.as(
        LengthUnit.Meter,
        points.last,
        points.first,
      );
    }
    return perimeter;
  }

  double _calculateAreaSqm(List<LatLng> points) {
    if (points.length < 3) return 0;

    const radius = 6378137.0;
    final lat0 =
        points.map((e) => e.latitude).reduce((a, b) => a + b) / points.length;
    final lon0 =
        points.map((e) => e.longitude).reduce((a, b) => a + b) / points.length;

    final lat0Rad = lat0 * pi / 180.0;
    final lon0Rad = lon0 * pi / 180.0;

    final projected = points.map((p) {
      final latRad = p.latitude * pi / 180.0;
      final lonRad = p.longitude * pi / 180.0;
      final x = radius * (lonRad - lon0Rad) * cos(lat0Rad);
      final y = radius * (latRad - lat0Rad);
      return Offset(x, y);
    }).toList();

    double sum = 0;
    for (int i = 0; i < projected.length; i++) {
      final j = (i + 1) % projected.length;
      sum += projected[i].dx * projected[j].dy;
      sum -= projected[j].dx * projected[i].dy;
    }
    return sum.abs() / 2.0;
  }

  Future<void> _stopAutoFieldCapture() {
    final subscription = _fieldTrackingSubscription;
    _fieldTrackingSubscription = null;
    if (subscription != null) {
      _passiveStreamStopped = _passiveStreamStopped.then(
        (_) => subscription.cancel(),
      );
    }
    return _passiveStreamStopped;
  }

  /// Starts a lightweight, foreground-only position stream that continuously
  /// updates the current device location and accuracy. No foreground service
  /// (ForegroundNotificationConfig) is used — the app is always visible when
  /// this stream is active, so Android will not kill the location request.
  ///
  /// This stream is paused while navigation tracking is active (navigation has
  /// its own stream) and resumes automatically when navigation ends.
  Future<void> _startContinuousPositionStream() async {
    await _passiveStreamStopped;
    // Do not double-start.
    if (!_canRenderMap || _fieldTrackingSubscription != null) return;
    if (_navigationTrackingSubscription != null || _navigationCameraActive) {
      return;
    }

    _fieldTrackingSubscription =
        Geolocator.getPositionStream(
          locationSettings: _continuousLocationSettings(),
        ).listen(
          (position) {
            if (!mounted) return;
            if (_isAcceptablePositionFix(
              position,
              previous: _lastAcceptedLiveFix,
              logLabel: 'Live map',
            )) {
              _lastAcceptedLiveFix = position;
              _animateDisplayPosition(
                LatLng(position.latitude, position.longitude),
                navigation: false,
              );
            }
            ref
                .read(landMapProvider.notifier)
                .updateCurrentFromPosition(position);
            // Clear a stale error banner once GPS is working again.
            if (_locationError != null) {
              setState(() => _locationError = null);
            }
          },
          onError: (_) {
            if (!mounted) return;
            Future.microtask(_syncLocationAvailability);
          },
          cancelOnError:
              false, // keep the subscription alive despite transient errors
        );
  }

  LocationSettings _navigationLocationSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 1,
        intervalDuration: const Duration(seconds: 2),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 1,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: false,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 1,
    );
  }

  LocationSettings _continuousLocationSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
        intervalDuration: const Duration(seconds: 3),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.macOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 2,
        activityType: ActivityType.otherNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: false,
      );
    }
    return const LocationSettings(
      accuracy: LocationAccuracy.bestForNavigation,
      distanceFilter: 2,
    );
  }

  bool _isAcceptableNavigationFix(Position position) {
    return _isAcceptablePositionFix(
      position,
      previous: _lastAcceptedNavigationFix,
      logLabel: 'Navigation',
    );
  }

  bool _isAcceptablePositionFix(
    Position position, {
    required Position? previous,
    required String logLabel,
  }) {
    if (!position.latitude.isFinite ||
        !position.longitude.isFinite ||
        !position.accuracy.isFinite ||
        position.latitude < -90 ||
        position.latitude > 90 ||
        position.longitude < -180 ||
        position.longitude > 180) {
      debugPrint('$logLabel GPS fix rejected: invalid coordinate values.');
      return false;
    }
    if (position.accuracy < 0 || position.accuracy > 35) {
      debugPrint(
        '$logLabel GPS fix rejected: '
        '${position.accuracy.toStringAsFixed(1)} m accuracy.',
      );
      return false;
    }

    if (previous != null) {
      final elapsedSeconds =
          position.timestamp.difference(previous.timestamp).inMilliseconds /
          1000;
      if (elapsedSeconds > 0) {
        final distanceMeters = Geolocator.distanceBetween(
          previous.latitude,
          previous.longitude,
          position.latitude,
          position.longitude,
        );
        final reportedSpeed = position.speed.isFinite
            ? max(0.0, position.speed)
            : 0.0;
        final maximumPlausibleSpeed = max(70.0, reportedSpeed + 20.0);
        final uncertaintyAllowance = previous.accuracy + position.accuracy;
        final maximumPlausibleDistance =
            maximumPlausibleSpeed * elapsedSeconds + uncertaintyAllowance;
        if (distanceMeters > maximumPlausibleDistance) {
          debugPrint(
            '$logLabel GPS fix rejected: implausible jump of '
            '${distanceMeters.toStringAsFixed(1)} m in '
            '${elapsedSeconds.toStringAsFixed(1)} s.',
          );
          return false;
        }
      }
    }
    return true;
  }

  void _animateDisplayPosition(LatLng target, {required bool navigation}) {
    if (!_canRenderMap) {
      if (navigation) {
        _navigationDisplayPosition = target;
      } else {
        _liveDisplayPosition = target;
      }
      return;
    }
    final current = navigation
        ? _navigationDisplayPosition
        : _liveDisplayPosition;
    if (current == null) {
      setState(() {
        if (navigation) {
          _navigationDisplayPosition = target;
        } else {
          _liveDisplayPosition = target;
        }
      });
      if (navigation) _moveNavigationCameraTo(target);
      return;
    }

    if (current == target) return;
    _positionAnimationController.stop();
    _positionAnimationStart = current;
    _positionAnimationEnd = target;
    _positionAnimationIsNavigation = navigation;
    _positionAnimationController.duration = navigation
        ? const Duration(milliseconds: 1600)
        : const Duration(milliseconds: 2200);
    _positionAnimationController.forward(from: 0);
  }

  void _onPositionAnimationTick() {
    if (!mounted ||
        !_canRenderMap ||
        _positionAnimationStart == null ||
        _positionAnimationEnd == null) {
      return;
    }
    final point = _interpolateLatLng(
      _positionAnimationStart!,
      _positionAnimationEnd!,
      _positionAnimationController.value,
    );
    void update() {
      if (_positionAnimationIsNavigation) {
        _navigationDisplayPosition = point;
      } else {
        _liveDisplayPosition = point;
      }
    }

    if (_useGoogleMap) {
      update();
      _notifyGoogleVisuals(force: _positionAnimationController.value >= 1);
    } else {
      setState(update);
    }

    if (_positionAnimationIsNavigation) {
      _moveNavigationCameraTo(point);
    } else if (_followCurrentLocation && !_userIsInteracting) {
      _cameraController.move(point, _clampZoom(max(_currentZoom, 17)));
    }
  }

  LatLng _interpolateLatLng(LatLng start, LatLng end, double progress) {
    var longitudeDelta = end.longitude - start.longitude;
    if (longitudeDelta > 180) longitudeDelta -= 360;
    if (longitudeDelta < -180) longitudeDelta += 360;
    var longitude = start.longitude + longitudeDelta * progress;
    if (longitude > 180) longitude -= 360;
    if (longitude <= -180) longitude += 360;
    return LatLng(
      start.latitude + (end.latitude - start.latitude) * progress,
      longitude,
    );
  }

  double _shortestHeadingDelta(double from, double to) {
    return ((to - from + 540) % 360) - 180;
  }

  void _animateHeadingTo(double target, {required bool navigation}) {
    if (!_canRenderMap) return;
    final now = DateTime.now();
    if (_lastHeadingTargetAt != null &&
        now.difference(_lastHeadingTargetAt!) <
            const Duration(milliseconds: 50)) {
      return;
    }
    final current = navigation ? _navigationHeading : _orientationHeading;
    final delta = _shortestHeadingDelta(current, target);
    if (delta.abs() < 0.8) return;

    _lastHeadingTargetAt = now;
    _headingAnimationController.stop();
    _headingAnimationStart = current;
    _headingAnimationDelta = delta;
    _headingAnimationIsNavigation = navigation;
    _headingAnimationController.forward(from: 0);
  }

  void _onHeadingAnimationTick() {
    if (!mounted || !_canRenderMap) return;
    final progress = Curves.easeOut.transform(
      _headingAnimationController.value,
    );
    final heading =
        (_headingAnimationStart + _headingAnimationDelta * progress + 360) %
        360;
    if (_headingAnimationIsNavigation) {
      _navigationHeading = heading;
      final position = _navigationDisplayPosition;
      if (position != null) _moveNavigationCameraTo(position);
    } else {
      _orientationHeading = heading;
      _applyOrientationRotation();
    }
  }

  void _moveNavigationCameraTo(LatLng point) {
    if (!_navigationCameraActive || _userIsInteracting) return;
    _navigationCameraThrottle.submit(point);
  }

  void _applyNavigationCameraUpdate(LatLng point) {
    if (!mounted || !_navigationCameraActive || _userIsInteracting) return;
    _cameraController.moveAndRotate(
      point,
      _clampZoom(max(_currentZoom, 17)),
      -_navigationHeading,
    );
  }

  void _applyAcceptedNavigationFix(Position position) {
    final point = LatLng(position.latitude, position.longitude);
    _lastAcceptedNavigationFix = position;
    final trimmed = _fullRoutePoints.length >= 2
        ? _trimRouteToCurrentPosition(_fullRoutePoints, point)
        : _routePoints;
    if (mounted) setState(() => _routePoints = trimmed);
    _animateDisplayPosition(point, navigation: true);
    if (_fullRoutePoints.length >= 2) {
      _evaluateOffRoute(point, accuracyMeters: position.accuracy);
    }
  }

  Future<void> _startNavigationTracking() async {
    if (_navigationTrackingSubscription != null) return;

    _positionAnimationController.stop();

    // Cancel the continuous stream FIRST — synchronously, before any await —
    // so that no position emission from _fieldTrackingSubscription can race
    // with _updateNavigationCamera while _navigationCameraActive is still false.
    await _stopAutoFieldCapture();

    // Suspend orientation compass during navigation — navigation controls map
    // rotation via its own compass stream.
    // Record whether the user had orientation lock ON so we can restore it
    // when navigation ends. Then fully disable orientation mode so the button
    // UI and the _orientationLocked flag are both in sync (not a zombie state
    // where the subscription is dead but the flag still reads true).
    _wasOrientationLockedBeforeNav = _orientationLocked;
    if (_orientationLocked) {
      // Tear down orientation cleanly without resetting map to north (navigation
      // will immediately take over rotation anyway).
      _orientationCompassSubscription?.cancel();
      _orientationCompassSubscription = null;
      // Update the flag so the UI reflects the suspension.
      if (mounted) setState(() => _orientationLocked = false);
    }

    // Seed _navigationHeading with the current compass reading BEFORE activating
    // the camera, so the first moveAndRotate uses the real heading (not 0°).
    // Ignore timeout \u2014 it just means the compass isn't ready yet, which is fine.
    try {
      final seedEvent = await FlutterCompass.events!.first.timeout(
        const Duration(milliseconds: 400),
      );
      if (mounted && seedEvent.heading != null) {
        _navigationHeading = _correctedHeading(seedEvent.heading!);
      }
    } on TimeoutException {
      // Compass didn't respond in time \u2014 use the current _navigationHeading (0\u00b0)
      // and let the first real compass event correct it once the stream starts.
    } catch (_) {
      // Compass not available on this device; skip seed.
    }
    if (!mounted) return;

    // Only verify permissions — don't re-run the full initLocation() which
    // would redundantly fetch position and potentially re-show the spinner.
    final err = await ref.read(landMapProvider.notifier).ensureLocationAccess();
    if (!mounted) return;
    if (err != null) {
      setState(() => _locationError = err);
      // Resume the continuous stream even when navigation fails.
      _startContinuousPositionStream();
      return;
    }

    // Lock camera to navigation mode
    setState(() {
      _navigationCameraActive = true;
      _followCurrentLocation = false;
      _navigationDisplayPosition =
          _liveDisplayPosition ?? ref.read(landMapProvider).current;
      _lastAcceptedNavigationFix = null;
    });
    _lastHeadingTargetAt = null;

    // Compass is only needed while the map is visible.
    _startNavigationCompass();

    // Use a plain foreground stream — no ForegroundNotificationConfig.
    // The app is always visible during navigation so Android will not kill
    // the GPS request. ForegroundNotificationConfig requires Android to bind
    // a foreground service which can hang if the notification channel is not
    // pre-registered, reproducing the same frozen-stream bug we fixed in
    // initLocation().
    _navigationTrackingSubscription =
        Geolocator.getPositionStream(
          locationSettings: _navigationLocationSettings(),
        ).listen(
          (position) {
            if (_isAcceptableNavigationFix(position)) {
              _applyAcceptedNavigationFix(position);
            }
            // Preserve the latest raw device fix independently of whether it
            // was accepted for navigation rendering.
            ref
                .read(landMapProvider.notifier)
                .updateCurrentFromPosition(position);
            if (!mounted || _locationError == null) return;
            setState(() => _locationError = null);
          },
          onError: (_) {
            if (!mounted) return;
            setState(() => _locationError = 'Live navigation updates failed.');
          },
          cancelOnError: false,
        );
  }

  Future<void> _stopNavigationTracking() async {
    await _navigationTrackingSubscription?.cancel();
    _navigationTrackingSubscription = null;
    await _navigationCompassSubscription?.cancel();
    _navigationCompassSubscription = null;
    _navigationCameraThrottle.cancel();
    _positionAnimationController.stop();
    _headingAnimationController.stop();
    if (mounted) {
      setState(() {
        _navigationCameraActive = false;
        _navigationHeading = 0.0;
        _lastHeadingTargetAt = null;
        _liveDisplayPosition = _navigationDisplayPosition;
        _lastAcceptedLiveFix = null;
        _navigationDisplayPosition = null;
        _lastAcceptedNavigationFix = null;
        _followCurrentLocation = true;
      });
      // Restore the orientation compass lock if the user had it active before
      // navigation started.
      if (_wasOrientationLockedBeforeNav) {
        _wasOrientationLockedBeforeNav = false;
        setState(() => _orientationLocked = true);
        _startOrientationCompass();
      }
    }
    // Resume the continuous position stream that was paused when navigation started.
    _startContinuousPositionStream();
  }

  void _updateNavigationCamera() {
    if (!_navigationCameraActive || _userIsInteracting) return;
    final position = _navigationDisplayPosition;
    if (position != null) _navigationCameraThrottle.submit(position);
  }

  Future<void> _fetchRoute(LatLng destination) async {
    final current =
        _navigationDisplayPosition ?? ref.read(landMapProvider).current;
    if (current == null) return;

    setState(() {
      _isFetchingRoute = true;
      _routePoints = const [];
      _fullRoutePoints = const [];
      _currentRoute = null;
      _routeDestination = destination;
      _consecutiveOffRouteFixes = 0;
      _hasJoinedCurrentRoute = false;
    });

    final result = await RoutingService.getRoute(
      from: current,
      to: destination,
    );

    if (!mounted) return;

    setState(() {
      _isFetchingRoute = false;
      if (result != null) {
        _fullRoutePoints = List.unmodifiable(result.points);
        _routePoints = _trimRouteToCurrentPosition(
          _fullRoutePoints,
          ref.read(landMapProvider).current ?? current,
        );
        _currentRoute = result;
      } else {
        // Fallback to straight line if routing fails
        _fullRoutePoints = [current, destination];
        _routePoints = _fullRoutePoints;
        _snack(
          context.l10n.t('Road routing unavailable. Showing straight line.'),
        );
      }
    });
  }

  List<LatLng> _trimRouteToCurrentPosition(List<LatLng> route, LatLng current) {
    if (route.length < 2) return route;

    int closestIndex = 0;
    double closestDistance = double.infinity;

    for (int i = 0; i < route.length - 1; i++) {
      final candidate = _nearestPointOnSegment(current, route[i], route[i + 1]);
      final dist = _distanceCalculator.as(LengthUnit.Meter, current, candidate);
      if (dist < closestDistance) {
        closestDistance = dist;
        closestIndex = i;
      }
    }

    final snappedStart = _nearestPointOnSegment(
      current,
      route[closestIndex],
      route[closestIndex + 1],
    );
    return [snappedStart, ...route.sublist(closestIndex + 1)];
  }

  double _distanceToRouteMeters(LatLng current, List<LatLng> route) {
    if (route.length < 2) return double.infinity;
    var nearestDistance = double.infinity;
    for (var index = 0; index < route.length - 1; index++) {
      final nearest = _nearestPointOnSegment(
        current,
        route[index],
        route[index + 1],
      );
      final distance = _distanceCalculator.as(
        LengthUnit.Meter,
        current,
        nearest,
      );
      nearestDistance = min(nearestDistance, distance);
    }
    return nearestDistance;
  }

  void _evaluateOffRoute(LatLng current, {required double? accuracyMeters}) {
    if (_routeDestination == null ||
        _fullRoutePoints.length < 2 ||
        _currentRoute == null ||
        _isFetchingRoute) {
      _consecutiveOffRouteFixes = 0;
      return;
    }

    // Do not reroute from an unreliable fix. The threshold also expands with
    // the reported GPS uncertainty to avoid treating normal jitter as travel.
    if (accuracyMeters == null || accuracyMeters > 30) {
      _consecutiveOffRouteFixes = 0;
      return;
    }
    final thresholdMeters = max(35.0, accuracyMeters * 2);
    final distanceMeters = _distanceToRouteMeters(current, _fullRoutePoints);

    if (distanceMeters <= thresholdMeters) {
      _hasJoinedCurrentRoute = true;
      _consecutiveOffRouteFixes = 0;
      return;
    }

    // A user may legitimately begin away from the road. Keep showing the
    // approach connector until they first join the route; only departures
    // after that point are considered off-route events.
    if (!_hasJoinedCurrentRoute) return;

    _consecutiveOffRouteFixes++;
    if (_consecutiveOffRouteFixes < 3) return;

    final now = DateTime.now();
    if (_lastRerouteAttempt != null &&
        now.difference(_lastRerouteAttempt!) < const Duration(seconds: 30)) {
      return;
    }
    _lastRerouteAttempt = now;
    _consecutiveOffRouteFixes = 0;
    unawaited(_rerouteFrom(current, _routeDestination!));
  }

  Future<void> _rerouteFrom(LatLng current, LatLng destination) async {
    if (_isFetchingRoute) return;
    setState(() => _isFetchingRoute = true);

    final result = await RoutingService.getRoute(
      from: current,
      to: destination,
    );
    if (!mounted || _routeDestination != destination) return;

    setState(() {
      _isFetchingRoute = false;
      if (result == null || result.points.length < 2) return;
      _fullRoutePoints = List.unmodifiable(result.points);
      _routePoints = _trimRouteToCurrentPosition(_fullRoutePoints, current);
      _currentRoute = result;
      _hasJoinedCurrentRoute = false;
    });
    if (result != null && result.points.length >= 2) {
      _snack(context.l10n.t('Route updated from your current position.'));
    }
  }

  /// Computes remaining route distance along the current (trimmed) route points.
  double _remainingRouteDistanceMeters() {
    if (_routePoints.length < 2) return 0;
    double total = 0;
    final current =
        _navigationDisplayPosition ?? ref.read(landMapProvider).current;
    if (current != null) {
      total += _distanceCalculator.as(
        LengthUnit.Meter,
        current,
        _routePoints.first,
      );
    }
    for (int i = 0; i < _routePoints.length - 1; i++) {
      total += _distanceCalculator.as(
        LengthUnit.Meter,
        _routePoints[i],
        _routePoints[i + 1],
      );
    }
    // Add last-mile distance from route end to actual destination
    if (_routeDestination != null) {
      total += _distanceCalculator.as(
        LengthUnit.Meter,
        _routePoints.last,
        _routeDestination!,
      );
    }
    return total;
  }

  LatLng _nextRouteGuidancePoint(LatLng current, LatLng destination) {
    if (_routePoints.isEmpty) return destination;
    final approachDistance = _distanceCalculator.as(
      LengthUnit.Meter,
      current,
      _routePoints.first,
    );
    if (approachDistance > 2 || _routePoints.length == 1) {
      return _routePoints.first;
    }
    return _routePoints[1];
  }

  void _clearRoute() {
    setState(() {
      _routePoints = const [];
      _fullRoutePoints = const [];
      _currentRoute = null;
      _isFetchingRoute = false;
      _routeDestination = null;
      _consecutiveOffRouteFixes = 0;
      _lastRerouteAttempt = null;
      _hasJoinedCurrentRoute = false;
    });
  }

  String? _optionalTrim(String? value) {
    final text = value?.trim() ?? '';
    return text.isEmpty ? null : text;
  }

  void _prepareFieldFormControllers(LandMapState currentState) {
    _claimantNameController.clear();
    _claimantPhoneController.clear();
    _plotNumberController.clear();
    _landUseController.clear();
    final box = Hive.box('landbox');
    final activeId = currentState.activeFieldId;
    if (activeId != null) {
      final raw = box.get(activeId);
      if (raw is Map) {
        final existing = Map<String, dynamic>.from(raw);
        _claimantNameController.text =
            existing['claimant_name']?.toString() ?? '';
        _claimantPhoneController.text =
            existing['claimant_phone']?.toString() ?? '';
        _plotNumberController.text = existing['plot_number']?.toString() ?? '';
        _landUseController.text = existing['land_use']?.toString() ?? '';
        _placeController.text = (existing['place']?.toString() ?? '').trim();
        _nameController.text = (existing['name']?.toString() ?? '').trim();
        _phoneController.text = (existing['phone']?.toString() ?? '').trim();
        _descriptionController.text =
            (existing['description']?.toString() ?? '').trim();
        return;
      }
    }

    if (_placeController.text.trim().isEmpty &&
        currentState.activeFieldName != null) {
      _nameController.text = currentState.activeFieldName!.trim();
    }
    if (_phoneController.text.trim().isEmpty) {
      _phoneController.text =
          _optionalTrim(box.get('submit_phone')?.toString()) ?? '';
    }
  }

  List<String> _loadFieldPointLabels(String? fieldId, int fallbackCount) {
    if (fieldId == null) {
      return List<String>.generate(fallbackCount, (index) => '${index + 1}');
    }
    final box = Hive.box('landbox');
    final raw = box.get(fieldId);
    if (raw is Map) {
      final data = Map<String, dynamic>.from(raw);
      final labelsRaw = data['labels'];
      if (labelsRaw is List) {
        final labels = labelsRaw
            .map((value) => value?.toString().trim() ?? '')
            .toList();
        if (labels.isNotEmpty) {
          return _normalizeStringLabels(labels, fallbackCount);
        }
      }
    }
    return List<String>.generate(fallbackCount, (index) => '${index + 1}');
  }

  List<String> _normalizePointLabels(
    List<TextEditingController> controllers,
    int count,
  ) {
    final labels = List<String>.generate(count, (index) {
      if (index >= controllers.length) return '';
      return controllers[index].text.trim();
    });
    return _normalizeStringLabels(labels, count);
  }

  List<String> _normalizeStringLabels(List<String> labels, int count) {
    return List<String>.generate(count, (index) {
      if (index >= labels.length) return '${index + 1}';
      final value = labels[index].trim();
      return value.isEmpty ? '${index + 1}' : value;
    });
  }

  TextStyle _sheetLabelStyle() {
    return GoogleFonts.inter(
      fontSize: 13,
      fontWeight: FontWeight.w500,
      color: Theme.of(context).colorScheme.onSurface,
    );
  }

  Widget _requiredSheetLabel(BuildContext context, String label) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: context.l10n.t(label)),
          TextSpan(
            text: ' *',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ),
      style: _sheetLabelStyle(),
    );
  }

  Color get _workspaceAccent => Theme.of(context).colorScheme.primary;

  InputDecoration _sheetInputDecoration({
    required String hint,
    required dynamic icon,
  }) {
    final colors = Theme.of(context).colorScheme;
    OutlineInputBorder border([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: side,
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(
        color: colors.onSurfaceVariant,
        fontSize: 14,
      ),
      prefixIcon: SizedBox(
        width: 48,
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: HugeIcon(icon: icon, color: colors.onSurfaceVariant, size: 20),
        ),
      ),
      filled: true,
      fillColor: colors.onSurface.withValues(alpha: 0.06),
      border: border(),
      enabledBorder: border(),
      disabledBorder: border(),
      focusedBorder: border(BorderSide(color: colors.primary, width: 1.5)),
      errorBorder: border(BorderSide(color: colors.error)),
      focusedErrorBorder: border(BorderSide(color: colors.error, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }

  InputDecoration _pointLabelDecoration({required String hint}) {
    final colors = Theme.of(context).colorScheme;
    OutlineInputBorder border([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: side,
        );
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.inter(
        color: colors.onSurfaceVariant,
        fontSize: 13,
      ),
      filled: true,
      fillColor: colors.onSurface.withValues(alpha: 0.06),
      border: border(),
      enabledBorder: border(),
      disabledBorder: border(),
      focusedBorder: border(BorderSide(color: colors.primary, width: 1.5)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      isDense: true,
    );
  }

  void _showMarkerActions(_PlacedMarker marker) {
    final colors = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: colors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const HugeIcon(
                  size: 20,
                  icon: HugeIcons.strokeRoundedPinLocation02,
                ),
                title: Text(sheetContext.l10n.t('Center here')),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _cameraController.move(marker.point, 17);
                },
              ),
              ListTile(
                leading: HugeIcon(
                  size: 20,
                  icon: HugeIcons.strokeRoundedDelete02,
                  color: colors.error,
                ),
                title: Text(sheetContext.l10n.t('Delete marker')),
                textColor: colors.error,
                onTap: () async {
                  Navigator.pop(sheetContext);
                  await _deleteMarker(marker.id);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    ref.listen(entitlementProvider, (previous, next) {
      final decisions = next.asData?.value;
      if (decisions != null) _applyMapAccess(decisions);
    });
    final baseTheme = Theme.of(context);
    final providerAccess = ref.watch(entitlementProvider);
    final providerGeneration = _providerSwitchGeneration;
    final accent = baseTheme.colorScheme.primary;
    final st = ref.watch(landMapProvider);
    final hasLiveLocationAccess = !_isLocationAccessError(_locationError);
    final coordinateFormat = ref.watch(coordinateFormatProvider);
    final distanceUnit = ref.watch(distanceUnitProvider);
    final referenceEllipsoid = ref.watch(referenceEllipsoidProvider);
    final selectedDatum = ref.watch(selectedDatumProvider);
    final derivedCurrent = st.current == null
        ? null
        : CoordinateConverter.deriveDisplayCoordinate(
            st.current!,
            referenceEllipsoid,
            selectedDatum,
          );
    final utmText = st.current == null
        ? null
        : derivedCurrent?.utm?.toDisplayString() ?? 'UTM unavailable';
    final screenSize = MediaQuery.sizeOf(context);
    final isCompactHeight = screenSize.height < 700;
    final navigationTarget = st.navigationTarget;
    final navigationCurrent = navigationTarget == null
        ? (_liveDisplayPosition ?? st.current)
        : (_navigationDisplayPosition ?? st.current);
    final center = navigationCurrent ?? const LatLng(-6.7924, 39.2083);
    final navigationTargetPoints = navigationTarget == null
        ? const <LatLng>[]
        : _targetPoints(navigationTarget);
    final navigationTargetKind =
        navigationTarget?.kind.toLowerCase().trim() ?? '';
    final navigationGuidancePoint = navigationTarget == null
        ? null
        : navigationCurrent == null
        ? navigationTarget.point
        : _navigationPointForCurrent(navigationCurrent, navigationTarget);
    final navigationDistanceMeters =
        navigationTarget == null || navigationCurrent == null
        ? null
        : _routePoints.length >= 2
        ? _remainingRouteDistanceMeters()
        : _distanceCalculator.as(
            LengthUnit.Meter,
            navigationCurrent,
            navigationTarget.point,
          );
    final guidanceBearing =
        navigationCurrent != null && navigationGuidancePoint != null
        ? _bearingDegrees(navigationCurrent, navigationGuidancePoint)
        : null;
    final routeMinutesRemaining =
        _currentRoute != null &&
            navigationDistanceMeters != null &&
            _currentRoute!.distanceMeters > 0
        ? (_currentRoute!.durationSeconds *
                  (navigationDistanceMeters / _currentRoute!.distanceMeters)
                      .clamp(0.0, 2.0) /
                  60)
              .round()
        : null;
    final navigationArrival = routeMinutesRemaining == null
        ? '--'
        : TimeOfDay.fromDateTime(
            DateTime.now().add(Duration(minutes: routeMinutesRemaining)),
          ).format(context);
    final speedMps = _lastAcceptedNavigationFix?.speed ?? st.speedMps;
    final speedText = speedMps == null || !speedMps.isFinite || speedMps < 0
        ? '--'
        : distanceUnit == DistanceUnit.feet
        ? '${(speedMps * 2.23694).toStringAsFixed(1)} mph'
        : '${(speedMps * 3.6).toStringAsFixed(1)} km/h';
    final accuracyMeters =
        _lastAcceptedNavigationFix?.accuracy ?? st.accuracyMeters;
    final accuracyText =
        accuracyMeters == null || !accuracyMeters.isFinite || accuracyMeters < 0
        ? '--'
        : '±${_formatDistance(accuracyMeters, distanceUnit)}';

    final fieldSegmentLabels = _showFieldLayer
        ? _buildFieldMeasurements(st.points, distanceUnit, accent)
        : const <Marker>[];

    final distanceSegmentLabels = _showDistanceLayer
        ? _buildSegmentDistanceMarkers(
            _distancePoints,
            unit: distanceUnit,
            color: Colors.orange.shade700,
            closeLoop: false,
          )
        : const <Marker>[];

    final markers = <Marker>[
      if (_showFieldLayer)
        for (int i = 0; i < st.points.length; i++)
          Marker(
            width: 40,
            height: 40,
            point: st.points[i],
            child: _PointMarker(index: i + 1, color: accent),
          ),
      ...fieldSegmentLabels,

      if (navigationTarget == null &&
          st.current != null &&
          hasLiveLocationAccess)
        Marker(
          width: 36,
          height: 36,
          point: navigationCurrent!,
          child: const _CurrentMarker(),
        ),
      if (_showMarkerLayer)
        for (final marker in _savedMarkers)
          Marker(
            width: 44,
            height: 44,
            point: marker.point,
            child: GestureDetector(
              onTap: () => _showMarkerActions(marker),
              child: _SavedMarkerPin(label: marker.label),
            ),
          ),
      // Destination marker — always at destination
      if (navigationTarget != null && navigationTargetKind == 'point')
        Marker(
          width: 36,
          height: 36,
          point: navigationTarget.point,
          child: const _NavigationDestinationMarker(),
        ),
      // Direction arrow — sits on user, points toward destination
      if (navigationTarget != null && navigationCurrent != null)
        Marker(
          width: 48,
          height: 48,
          point: navigationCurrent,
          child: _NavigationArrowMarker(
            bearing: _bearingDegrees(
              navigationCurrent,
              _nextRouteGuidancePoint(
                navigationCurrent,
                navigationTarget.point,
              ),
            ),
          ),
        ),
      if (navigationTarget != null && navigationTargetKind != 'point')
        for (int i = 0; i < navigationTargetPoints.length; i++)
          Marker(
            width: 28,
            height: 28,
            point: navigationTargetPoints[i],
            child: _NavigationTargetVertexMarker(
              label: i < navigationTarget.pointLabels.length
                  ? navigationTarget.pointLabels[i]
                  : '${i + 1}',
            ),
          ),
      if (navigationTarget != null &&
          navigationTargetKind != 'point' &&
          navigationGuidancePoint != null)
        Marker(
          width: 42,
          height: 42,
          point: navigationGuidancePoint,
          child: const _NavigationTargetMarker(),
        ),
      if (_showDistanceLayer)
        for (int i = 0; i < _distancePoints.length; i++)
          Marker(
            width: 34,
            height: 34,
            point: _distancePoints[i],
            child: _DistancePointMarker(
              label: i < _distanceLabels.length
                  ? _distanceLabels[i]
                  : '${i + 1}',
            ),
          ),
      ...distanceSegmentLabels,
    ];

    final polygons = <Polygon>[
      if (_showFieldLayer && st.points.length >= 3)
        Polygon(
          points: st.points,
          borderStrokeWidth: 3,
          color: accent.withValues(alpha: 0.3),
          borderColor: accent,
        ),
      if (navigationTargetKind == 'polygon' &&
          navigationTargetPoints.length >= 3)
        Polygon(
          points: navigationTargetPoints,
          borderStrokeWidth: 3,
          color: Colors.teal.shade700.withValues(alpha: 0.20),
          borderColor: Colors.teal.shade700,
        ),
    ];

    final polylines = <Polyline>[
      if (_showFieldLayer && st.points.length >= 2)
        Polyline(points: st.points, strokeWidth: 3, color: accent),
      if (_showDistanceLayer && _distancePoints.length >= 2)
        Polyline(
          points: _distancePoints,
          strokeWidth: 4,
          color: Colors.orange.shade700,
        ),
      if (navigationTargetKind == 'polyline' &&
          navigationTargetPoints.length >= 2)
        Polyline(
          points: navigationTargetPoints,
          strokeWidth: 5,
          color: Colors.teal.shade700,
        ),
      // Approach connector from the real GPS position to the road-snapped
      // route. This remains separate so the road route itself is not bent.
      if (navigationTarget != null &&
          navigationCurrent != null &&
          _routePoints.length >= 2)
        Polyline(
          points: [navigationCurrent, _routePoints.first],
          strokeWidth: 3,
          color: Colors.teal.shade700,
          pattern: const StrokePattern.dotted(),
        ),
      // Main road route, beginning at the nearest point on the route.
      if (navigationTarget != null &&
          navigationCurrent != null &&
          _routePoints.length >= 2)
        Polyline(
          points: _routePoints,
          strokeWidth: 4,
          color: Colors.teal.shade700,
        ),
      // Dotted last-mile line from route end to exact destination
      if (navigationTarget != null &&
          _routeDestination != null &&
          _routePoints.length >= 2)
        Polyline(
          points: [_routePoints.last, _routeDestination!],
          strokeWidth: 2.5,
          color: Colors.teal.shade700,
          pattern: const StrokePattern.dotted(),
        ),
      // Straight line fallback when no road route
      if (navigationTarget != null &&
          navigationCurrent != null &&
          _routePoints.length < 2 &&
          navigationGuidancePoint != null)
        Polyline(
          points: [navigationCurrent, navigationGuidancePoint],
          strokeWidth: 3,
          color: Colors.teal.shade700,
          pattern: const StrokePattern.dotted(),
        ),
    ];

    final googleMarkers = _useGoogleMap
        ? _buildGoogleMarkers(markers)
        : const <google.Marker>{};
    final googlePolygonSet = _useGoogleMap
        ? _googleGeometry.polygons(polygons)
        : const <google.Polygon>{};
    final googlePolylineSet = _useGoogleMap
        ? _googleGeometry.polylines(polylines)
        : const <google.Polyline>{};

    return Theme(
      data: baseTheme.copyWith(
        colorScheme: baseTheme.colorScheme.copyWith(primary: accent),
      ),
      child: Stack(
        children: [
          // Map
          if (!_providerPreferencesReady || _googleStartFailed)
            Positioned.fill(
              child: ColoredBox(
                color: baseTheme.scaffoldBackgroundColor,
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!_googleStartFailed && !providerAccess.hasError)
                        const CircularProgressIndicator()
                      else ...[
                        Text(
                          context.l10n.t(
                            _googleStartFailed
                                ? 'Google Maps could not start.'
                                : 'Unable to load map access.',
                          ),
                        ),
                        const SizedBox(height: 12),
                        FilledButton.icon(
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedRefresh,
                            size: 18,
                          ),
                          label: Text(context.l10n.t('Retry')),
                          onPressed: () {
                            if (_googleStartFailed) {
                              setState(() => _useGoogleMap = false);
                              unawaited(
                                _startProviderSwitch(true, persist: false),
                              );
                            } else {
                              ref.invalidate(workspaceAccessSnapshotProvider);
                              ref.invalidate(entitlementProvider);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            )
          else if (_useGoogleMap)
            Listener(
              onPointerDown: (_) => _startGoogleMapInteraction(),
              onPointerUp: (_) => _endGoogleMapInteraction(),
              onPointerCancel: (_) => _endGoogleMapInteraction(),
              child: GoogleMapSurface(
                initialCenter: _providerCenter ?? center,
                initialZoom: _providerZoom ?? _defaultMapZoom,
                initialBearing: googleBearingForRotation(_providerRotation),
                mapType: switch (_currentMapType) {
                  MapType.normal => google.MapType.normal,
                  MapType.satellite => google.MapType.satellite,
                  MapType.terrain => google.MapType.terrain,
                  MapType.hybrid => google.MapType.hybrid,
                },
                markers: googleMarkers,
                polygons: googlePolygonSet,
                polylines: googlePolylineSet,
                onMapCreated: (controller) {
                  if (!mounted ||
                      !_useGoogleMap ||
                      providerGeneration != _providerSwitchGeneration) {
                    return;
                  }
                  final position = google.CameraPosition(
                    target: toGoogleLatLng(_providerCenter ?? center),
                    zoom: _providerZoom ?? _defaultMapZoom,
                    bearing: googleBearingForRotation(_providerRotation),
                  );
                  _cameraController.useGoogle(controller, position);
                  _providerSwitchTimer?.cancel();
                  _preferredGoogleMap = true;
                  if (_isProviderSwitching) {
                    setState(() => _isProviderSwitching = false);
                  }
                  unawaited(_saveMapProviderPreference(true));
                },
                onCameraMove: (position) {
                  if (!_useGoogleMap) return;
                  _cameraController.updateGooglePosition(position);
                  _providerCenter = fromGoogleLatLng(position.target);
                  _providerZoom = position.zoom;
                  // Camera bookkeeping does not affect the Flutter UI. Rebuilding
                  // here regenerates all survey overlays on every zoom frame.
                  _currentZoom = position.zoom;
                  _measurementRotation = -position.bearing;
                  _providerRotation = _measurementRotation;
                },
                onCameraIdle: () {
                  if (mounted && _showFieldLayer) setState(() {});
                },
                onLongPress: _handleMapLongPress,
              ),
            )
          else
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _providerCenter ?? center,
                initialZoom: _providerZoom ?? _defaultMapZoom,
                initialRotation: _providerRotation,
                onMapEvent: (event) {
                  final isUserEvent = _isUserMapEventSource(event.source);
                  if (event is MapEventMoveStart ||
                      event is MapEventFlingAnimationStart) {
                    if (isUserEvent) {
                      _interactionCooldownTimer?.cancel();
                      setState(() {
                        _userIsInteracting = true;
                        _followCurrentLocation = false;
                      });
                    }
                  }
                  if (event is MapEventMoveEnd ||
                      event is MapEventFlingAnimationEnd) {
                    _scheduleMeasurementLayout();
                    if (isUserEvent) {
                      _interactionCooldownTimer?.cancel();
                      _interactionCooldownTimer = Timer(
                        // Longer cooldown during navigation so user can look around
                        // then camera snaps back after 5 seconds
                        _navigationCameraActive
                            ? const Duration(seconds: 5)
                            : const Duration(seconds: 2),
                        () {
                          if (mounted) {
                            setState(() => _userIsInteracting = false);
                            // Re-engage navigation camera after user stops
                            if (_navigationCameraActive) {
                              _updateNavigationCamera();
                            } else if (_orientationLocked) {
                              _applyOrientationRotation();
                            }
                          }
                        },
                      );
                    }
                  }
                },
                onPositionChanged: (position, _) {
                  _providerCenter = position.center;
                  _providerZoom = position.zoom;
                  _providerRotation = position.rotation;
                  _currentZoom = position.zoom;
                  _measurementRotation = position.rotation;
                },
                onLongPress: (_, latLng) => _handleMapLongPress(latLng),
              ),
              children: [
                ..._buildMapTileLayers(),
                if (polygons.isNotEmpty) PolygonLayer(polygons: polygons),
                if (polylines.isNotEmpty) PolylineLayer(polylines: polylines),
                MarkerLayer(markers: markers),

                // Compass — left side, aligned with first tool button
                Positioned(
                  left: 16,
                  top: _isFullscreen
                      ? 90
                      : 160 + MediaQuery.of(context).padding.top,
                  child: MapCompass.cupertino(hideIfRotatedNorth: true),
                ),

                RichAttributionWidget(
                  showFlutterMapAttribution: false,
                  attributions: [
                    TextSourceAttribution(
                      _currentMapType == MapType.normal &&
                              baseTheme.brightness == Brightness.dark
                          ? 'Esri, HERE, Garmin, (c) OpenStreetMap contributors, and the GIS user community'
                          : 'OSM contributors',
                    ),
                  ],
                ),
              ],
            ),
          if (_isFetchingRoute)
            Positioned(
              top: 110 + MediaQuery.of(context).padding.top,
              left: 16,
              right: 16,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Colors.teal.shade700,
                  borderRadius: BorderRadius.circular(999),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      context.l10n.t('Finding best route...'),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ),

          if (_isMapTypeSwitching || _isProviderSwitching)
            Positioned.fill(
              child: Container(
                color: Colors.black.withValues(alpha: 0.18),
                alignment: Alignment.center,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: baseTheme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        context.l10n.t(
                          _isProviderSwitching
                              ? 'Switching map provider...'
                              : 'Switching map type...',
                        ),
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
              ),
            ),

          if (navigationTarget != null)
            Positioned(
              top: 12 + MediaQuery.paddingOf(context).top,
              left: 14,
              right: 14,
              child: NavigationGuidanceCard(
                destination:
                    'To ${navigationTarget.label} (${navigationTarget.kind.toLowerCase()})',
                distance: navigationDistanceMeters == null
                    ? '--'
                    : _formatDistance(navigationDistanceMeters, distanceUnit),
                bearing: guidanceBearing == null
                    ? '--'
                    : '${guidanceBearing.round()}° ${_compassDirection(guidanceBearing)}',
                detail: _isFetchingRoute
                    ? 'Calculating route...'
                    : _currentRoute == null
                    ? 'Straight-line guidance'
                    : 'Road route · ${routeMinutesRemaining ?? 0} min remaining',
                onStop: _clearNavigationTarget,
              ),
            ),

          // GPS Info Card
          if (!_isFullscreen && navigationTarget == null)
            Positioned(
              top: 16 + MediaQuery.of(context).padding.top,
              left: 16,
              right: 16,
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: baseTheme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: baseTheme.colorScheme.primary.withValues(
                              alpha: 0.1,
                            ),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Center(
                            child: HugeIcon(
                              icon: hasLiveLocationAccess
                                  ? HugeIcons.strokeRoundedLocation01
                                  : HugeIcons.strokeRoundedLocationOffline01,
                              color: baseTheme.colorScheme.primary,
                              size: 16,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (st.current != null && hasLiveLocationAccess)
                                Text(
                                  utmText ?? context.l10n.t('UTM unavailable'),
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: baseTheme.colorScheme.onSurface,
                                  ),
                                ),
                              if (st.current != null && hasLiveLocationAccess)
                                Text(
                                  context.l10n.t(
                                    '{reference} • Accuracy: {accuracy}',
                                    params: {
                                      'reference': ref.watch(
                                        selectedReferenceNameProvider,
                                      ),
                                      'accuracy': st.accuracyMeters == null
                                          ? '—'
                                          : _formatDistance(
                                              st.accuracyMeters!,
                                              distanceUnit,
                                            ),
                                    },
                                  ),
                                  style: TextStyle(
                                    fontSize: 10,
                                    color:
                                        baseTheme.colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              Text(
                                !hasLiveLocationAccess
                                    ? _locationStatusMessage(_locationError)
                                    : st.current == null
                                    ? (_isLocating
                                          ? context.l10n.t('Locating...')
                                          : context.l10n.t(
                                              'Waiting for GPS...',
                                            ))
                                    : CoordinateFormatter.format(
                                        st.current!.latitude,
                                        st.current!.longitude,
                                        coordinateFormat,
                                      ),
                                style: TextStyle(
                                  fontSize: 10,
                                  color: baseTheme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (st.points.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: baseTheme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              context.l10n.t(
                                '{count} pts',
                                params: {'count': '${st.points.length}'},
                              ),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: baseTheme.colorScheme.onPrimary,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  // Viewing pill — shows when viewing a saved record (not navigating)
                  if (navigationTarget == null &&
                      st.activeFieldId != null &&
                      st.points.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: baseTheme.colorScheme.primary,
                        borderRadius: BorderRadius.circular(999),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.15),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          HugeIcon(
                            icon: HugeIcons.strokeRoundedView,
                            color: baseTheme.colorScheme.onPrimary,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              context.l10n.t(
                                'Viewing: {name} · {count} pts',
                                params: {
                                  'name':
                                      st.activeFieldName ??
                                      context.l10n.t('Saved location'),
                                  'count': '${st.points.length}',
                                },
                              ),
                              style: TextStyle(
                                color: baseTheme.colorScheme.onPrimary,
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: _clearViewedRecord,
                            child: Center(
                              child: HugeIcon(
                                icon: HugeIcons.strokeRoundedCancel01,
                                color: baseTheme.colorScheme.onPrimary
                                    .withValues(alpha: 0.75),
                                size: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),

          if (navigationTarget == null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 260),
                curve: Curves.easeOutCubic,
                offset: _showBottomActionBar ? Offset.zero : const Offset(0, 1),
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 180),
                  opacity: _showBottomActionBar ? 1 : 0,
                  child: IgnorePointer(
                    ignoring: !_showBottomActionBar,
                    child: _BottomActionBar(
                      activeTool: _activeTool,
                      distancePoints: _distancePoints,
                      totalDistanceMeters: _totalDistanceMeters(),
                      fieldPoints: st.points,
                      perimeterMeters: _calculatePerimeterMeters(st.points),
                      areaSqm: _calculateAreaSqm(st.points),
                      isLocating: _isLocating,
                      isMarkerSaving: _isMarkerSaving,
                      navigationTarget: navigationTarget,
                      navigationDistanceText: _isFetchingRoute
                          ? 'Calculating...'
                          : _routePoints.length >= 2
                          ? _formatDistance(
                              _remainingRouteDistanceMeters(),
                              distanceUnit,
                            )
                          : st.current != null &&
                                navigationGuidancePoint != null
                          ? _formatDistance(
                              _distanceCalculator.as(
                                LengthUnit.Meter,
                                st.current!,
                                navigationGuidancePoint,
                              ),
                              distanceUnit,
                            )
                          : null,
                      navigationDurationText: _currentRoute?.formattedDuration,
                      distanceUnit: distanceUnit,
                      onClearNavigation: _clearNavigationTarget,
                      onToolChanged: (tool) =>
                          setState(() => _activeTool = tool),
                      onAddGpsPoint: _addCurrentPointToDistance,
                      onUndoDistance: _undoDistancePoint,
                      onClearDistance: _clearDistancePoints,
                      onSaveDistance: _showDistanceDialog,
                      onAddFieldPoint: () async {
                        if (!_showFieldLayer) {
                          _snack(
                            context.l10n.t(
                              'Turn on the Field layer to add area points.',
                            ),
                          );
                          return;
                        }
                        final err = await ref
                            .read(landMapProvider.notifier)
                            .addPointFromCurrent();
                        if (err != null && mounted) _snack(err);
                      },
                      onUndoField: ref
                          .read(landMapProvider.notifier)
                          .undoLastPoint,
                      onClearField: ref
                          .read(landMapProvider.notifier)
                          .clearPoints,
                      onSaveField: _showFieldDialog,
                      onAddMarkerAtGps: _addMarkerAtCurrentLocation,
                      onExpandedChanged: (expanded) {
                        setState(() => _bottomBarExpanded = expanded);
                      },
                      onClose: () {
                        setState(() {
                          _showBottomActionBar = false;
                        });
                      },
                    ),
                  ),
                ),
              ),
            ),

          if (navigationTarget != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: NavigationTripPanel(
                speed: speedText,
                accuracy: accuracyText,
                arrival: navigationArrival,
                onStop: _clearNavigationTarget,
              ),
            ),

          // Map Controls (right side)
          Positioned(
            right: 16,
            top: navigationTarget != null
                ? 120 + MediaQuery.paddingOf(context).top
                : _isFullscreen
                ? 90
                : (isCompactHeight ? 130 : 160) +
                      MediaQuery.of(context).padding.top,
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 200),
              opacity:
                  navigationTarget == null &&
                      _showBottomActionBar &&
                      _bottomBarExpanded
                  ? 0.0
                  : 1.0,
              child: IgnorePointer(
                ignoring:
                    navigationTarget == null &&
                    _showBottomActionBar &&
                    _bottomBarExpanded,
                child: Column(
                  children: [
                    if (navigationTarget == null) ...[
                      _MapControlButton(
                        tooltip: _isFullscreen
                            ? 'Exit full screen'
                            : 'Full screen',
                        icon: _isFullscreen
                            ? HugeIcons.strokeRoundedMinimizeScreen
                            : HugeIcons.strokeRoundedFullScreen,
                        isActive: _isFullscreen,
                        onPressed: _toggleFullscreen,
                      ),
                      const SizedBox(height: 8),
                      _MapControlButton(
                        icon: HugeIcons.strokeRoundedGps01,
                        tooltip: _isLocating
                            ? 'Finding your location'
                            : 'Center on my location',
                        isLoading: _isLocating,
                        enabled: !_isLocating,
                        isActive: _followCurrentLocation,
                        onPressed: _recenterToCurrentLocation,
                      ),
                      const SizedBox(height: 8),
                      _MapControlButton(
                        icon: Icons.explore_outlined,
                        tooltip: _orientationLocked
                            ? 'Unlock orientation'
                            : 'Lock orientation',
                        isActive: _orientationLocked,
                        onPressed: _toggleOrientation,
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (navigationTarget != null) ...[
                      _NavigationMapAction(
                        icon: HugeIcons.strokeRoundedGps01,
                        label: 'Follow',
                        isActive: _followCurrentLocation,
                        onPressed: _recenterToCurrentLocation,
                      ),
                      const SizedBox(height: 8),
                    ],
                    if (navigationTarget == null)
                      _MapControlButton(
                        icon: HugeIcons.strokeRoundedLayers01,
                        tooltip: 'Map provider, type & layers',
                        onPressed: () => _showMapTypeSelector(),
                      ),
                    if (navigationTarget != null)
                      _NavigationMapAction(
                        icon: HugeIcons.strokeRoundedLayers01,
                        label: 'Layers',
                        onPressed: _showMapTypeSelector,
                      ),
                  ],
                ),
              ),
            ),
          ),

          if (!_showBottomActionBar && navigationTarget == null)
            Positioned(
              right: 16,
              bottom: widget.bottomInset + 16,
              child: GestureDetector(
                onTap: _toggleBottomActionBar,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: baseTheme.colorScheme.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: [
                      BoxShadow(
                        color: baseTheme.colorScheme.shadow.withValues(
                          alpha: baseTheme.brightness == Brightness.dark
                              ? 0.3
                              : 0.12,
                        ),
                        blurRadius: 12,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedFilterHorizontal,
                        size: 16,
                        color: baseTheme.colorScheme.onSurface,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        context.l10n.t('Tools'),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: baseTheme.colorScheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  String _locationStatusMessage(String? error) {
    if (error?.contains('enable location services') == true) {
      return context.l10n.t('Location Services are off');
    }
    if (error?.contains('permanently denied') == true ||
        error?.contains('Permission denied') == true) {
      return context.l10n.t('Location access is off');
    }
    return context.l10n.t('Location unavailable');
  }

  List<Widget> _buildMapTileLayers() {
    final cacheStore = MapTileCache.store;

    TileLayer cachedTile(
      String urlTemplate, {
      List<String> subdomains = const [],
      double maxZoom = 20,
    }) {
      return TileLayer(
        key: ValueKey(urlTemplate),
        urlTemplate: urlTemplate,
        userAgentPackageName: 'com.databenki.taref_gps',
        subdomains: subdomains,
        maxZoom: maxZoom,
        tileProvider: CachedTileProvider(
          maxStale: const Duration(days: 30),
          store: cacheStore,
        ),
      );
    }

    switch (_currentMapType) {
      case MapType.normal:
        if (Theme.of(context).brightness == Brightness.dark) {
          return [
            cachedTile(
              'https://services.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Base/MapServer/tile/{z}/{y}/{x}',
            ),
            cachedTile(
              'https://services.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Dark_Gray_Reference/MapServer/tile/{z}/{y}/{x}',
            ),
          ];
        }
        return [cachedTile('https://tile.openstreetmap.org/{z}/{x}/{y}.png')];
      case MapType.satellite:
        return [
          cachedTile(
            'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          ),
        ];
      case MapType.terrain:
        return [
          cachedTile(
            'https://{s}.tile.opentopomap.org/{z}/{x}/{y}.png',
            subdomains: ['a', 'b', 'c'],
            maxZoom: 17,
          ),
        ];
      case MapType.hybrid:
        return [
          cachedTile(
            'https://services.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          ),
          cachedTile(
            'https://services.arcgisonline.com/ArcGIS/rest/services/Reference/World_Boundaries_and_Places/MapServer/tile/{z}/{y}/{x}',
          ),
        ];
    }
  }

  void _showMapTypeSelector() {
    final l10n = context.l10n;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Consumer(
        builder: (context, accessRef, _) {
          final access = accessRef.watch(entitlementProvider);
          final features = access.asData?.value;
          bool locked(String key) =>
              features != null && features[key]?.allowed != true;
          void openPlans() {
            Navigator.pop(context);
            openPlansAccess(this.context);
          }

          void selectType(MapType type) {
            final key = type == MapType.normal
                ? 'map.standard_basemap'
                : 'map.satellite_and_hybrid';
            if (locked(key)) {
              openPlans();
              return;
            }
            _changeMapType(type, context);
          }

          return StatefulBuilder(
            builder: (context, modalSetState) => ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.sizeOf(context).height * 0.85,
              ),
              child: SingleChildScrollView(
                child: Container(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l10n.t('Map Type'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      if (access.isLoading)
                        const Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: LinearProgressIndicator(),
                        ),
                      if (access.hasError)
                        TextButton.icon(
                          onPressed: () => accessRef.invalidate(
                            workspaceAccessSnapshotProvider,
                          ),
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedRefresh,
                            size: 18,
                          ),
                          label: const Text('Unable to verify access. Retry'),
                        ),
                      if (!kIsWeb &&
                          (defaultTargetPlatform == TargetPlatform.android ||
                              defaultTargetPlatform == TargetPlatform.iOS))
                        SegmentedButton<bool>(
                          direction:
                              MediaQuery.sizeOf(context).width < 360 ||
                                  MediaQuery.textScalerOf(context).scale(14) >
                                      19
                              ? Axis.vertical
                              : Axis.horizontal,
                          segments: [
                            ButtonSegment(
                              value: false,
                              icon: HugeIcon(
                                size: 20,
                                icon: locked('map.standard_basemap')
                                    ? HugeIcons.strokeRoundedLockKey
                                    : HugeIcons.strokeRoundedMaps,
                              ),
                              label: Text('Standard'),
                            ),
                            ButtonSegment(
                              value: true,
                              icon: HugeIcon(
                                size: 20,
                                icon: locked('map.google_maps')
                                    ? HugeIcons.strokeRoundedLockKey
                                    : HugeIcons.strokeRoundedGlobe02,
                              ),
                              label: Text('Google Maps'),
                            ),
                          ],
                          selected: {_useGoogleMap},
                          onSelectionChanged: _isProviderSwitching
                              ? null
                              : (selection) {
                                  final key = selection.first
                                      ? 'map.google_maps'
                                      : 'map.standard_basemap';
                                  if (locked(key)) {
                                    openPlans();
                                    return;
                                  }
                                  _changeMapProvider(selection.first, context);
                                },
                        ),
                      const SizedBox(height: 20),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _MapTypeOption(
                              label: l10n.t('Normal'),
                              preview: Image.asset(
                                'lib/assets/mapsImages/Normal.jpg',
                                fit: BoxFit.cover,
                              ),
                              isSelected: _currentMapType == MapType.normal,
                              isLocked: locked('map.standard_basemap'),
                              onTap: () {
                                selectType(MapType.normal);
                              },
                            ),
                            const SizedBox(width: 18),
                            _MapTypeOption(
                              label: l10n.t('Satellite'),
                              preview: Image.asset(
                                'lib/assets/mapsImages/satellite.png',
                                fit: BoxFit.cover,
                              ),
                              isSelected: _currentMapType == MapType.satellite,
                              isLocked: locked('map.satellite_and_hybrid'),
                              onTap: () {
                                selectType(MapType.satellite);
                              },
                            ),
                            const SizedBox(width: 18),
                            _MapTypeOption(
                              label: l10n.t('Terrain'),
                              preview: Image.asset(
                                'lib/assets/mapsImages/terrain.jpg',
                                fit: BoxFit.cover,
                              ),
                              isSelected: _currentMapType == MapType.terrain,
                              isLocked: locked('map.satellite_and_hybrid'),
                              onTap: () {
                                selectType(MapType.terrain);
                              },
                            ),
                            const SizedBox(width: 18),
                            _MapTypeOption(
                              label: l10n.t('Hybrid'),
                              preview: Image.asset(
                                'lib/assets/mapsImages/satellite.png',
                                fit: BoxFit.cover,
                              ),
                              isSelected: _currentMapType == MapType.hybrid,
                              isLocked: locked('map.satellite_and_hybrid'),
                              onTap: () {
                                selectType(MapType.hybrid);
                              },
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      const SizedBox(height: 8),
                      const SizedBox(height: 16),
                      Text(
                        l10n.t('Layers'),
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 24,
                        runSpacing: 16,
                        children: [
                          _LayerOption(
                            label: l10n.t('Field'),
                            icon: const HugeIcon(
                              icon: HugeIcons.strokeRoundedSquare,
                              color: Colors.white,
                              size: 24,
                            ),
                            color: Colors.blue,
                            isSelected: _showFieldLayer,
                            count: ref.read(landMapProvider).points.length,
                            onClear: ref.read(landMapProvider).points.isNotEmpty
                                ? () {
                                    ref
                                        .read(landMapProvider.notifier)
                                        .clearPoints();
                                    ref
                                        .read(landMapProvider.notifier)
                                        .exitEditingMode();
                                    setState(() {});
                                    modalSetState(() {});
                                  }
                                : null,
                            onTap: () {
                              setState(() {
                                _showFieldLayer = !_showFieldLayer;
                              });
                              _saveLayerPreference(
                                _layerFieldPrefKey,
                                _showFieldLayer,
                              );
                              modalSetState(() {});
                            },
                          ),
                          _LayerOption(
                            label: l10n.t('Distance'),
                            icon: const HugeIcon(
                              icon: HugeIcons.strokeRoundedRoute01,
                              color: Colors.white,
                              size: 24,
                            ),
                            color: Colors.orange,
                            isSelected: _showDistanceLayer,
                            count: _distancePoints.length,
                            onClear: _distancePoints.isNotEmpty
                                ? () {
                                    setState(() {
                                      _distancePoints = const [];
                                      _distanceLabels = const [];
                                      if (_activeTool == _MapTool.distance) {
                                        _activeTool = _MapTool.none;
                                      }
                                    });
                                    modalSetState(() {});
                                  }
                                : null,
                            onTap: () {
                              setState(() {
                                _showDistanceLayer = !_showDistanceLayer;
                                if (!_showDistanceLayer &&
                                    _activeTool == _MapTool.distance) {
                                  _activeTool = _MapTool.none;
                                }
                              });
                              _saveLayerPreference(
                                _layerDistancePrefKey,
                                _showDistanceLayer,
                              );
                              modalSetState(() {});
                            },
                          ),
                          _LayerOption(
                            label: l10n.t('Marker'),
                            icon: const HugeIcon(
                              icon: HugeIcons.strokeRoundedPinLocation02,
                              color: Colors.white,
                              size: 24,
                            ),
                            color: Colors.red,
                            isSelected: _showMarkerLayer,
                            count: _savedMarkers.length,
                            onTap: () {
                              setState(() {
                                _showMarkerLayer = !_showMarkerLayer;
                                if (!_showMarkerLayer &&
                                    _activeTool == _MapTool.marker) {
                                  _activeTool = _MapTool.none;
                                }
                              });
                              _saveLayerPreference(
                                _layerMarkerPrefKey,
                                _showMarkerLayer,
                              );
                              modalSetState(() {});
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _showFieldDialog() async {
    final current = ref.read(landMapProvider);
    _prepareFieldFormControllers(current);
    if (_placeController.text.trim().isEmpty) {
      _placeController.text =
          await ref.read(recordPlaceResolverProvider).resolve(current.points) ??
          '';
    }
    if (!mounted) return;
    final initialLabels = _loadFieldPointLabels(
      current.activeFieldId,
      current.points.length,
    );
    final labelControllers = <TextEditingController>[];
    final photoDraft = RecordPhotoDraft();
    var photoLimit = 10;
    if (current.activeFieldId != null) {
      for (final entry in Hive.box('landbox').values.whereType<Map>()) {
        if (entry['id']?.toString() == current.activeFieldId ||
            entry['cloudId']?.toString() == current.activeFieldId) {
          photoLimit = remainingRecordPhotoSlots(entry);
          break;
        }
      }
    }
    var labelsInitialized = false;

    void syncLabelControllers(int count) {
      if (!labelsInitialized) {
        for (int i = 0; i < count; i++) {
          labelControllers.add(
            TextEditingController(
              text: i < initialLabels.length ? initialLabels[i] : '${i + 1}',
            ),
          );
        }
        labelsInitialized = true;
        return;
      }

      if (count > labelControllers.length) {
        for (int i = labelControllers.length; i < count; i++) {
          labelControllers.add(TextEditingController(text: '${i + 1}'));
        }
      }
    }

    try {
      final savedMessage = await showModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetContext) {
          String? fieldSheetMessage;
          bool fieldSheetIsError = false;
          var areaDisplayUnit = AreaDisplayUnit.automatic;
          var showCompanyFields = false;

          return StatefulBuilder(
            builder: (sheetStateContext, setSheetState) {
              return Consumer(
                builder: (context, ref, child) {
                  ref.watch(workspaceProvider);
                  final l10n = context.l10n;
                  final mapState = ref.watch(landMapProvider);
                  final distanceUnit = ref.watch(distanceUnitProvider);
                  final pointsCount = mapState.points.length;
                  final perimeter = _calculatePerimeterMeters(mapState.points);
                  final area = _calculateAreaSqm(mapState.points);
                  final notifier = ref.read(landMapProvider.notifier);
                  final sheetColors = Theme.of(context).colorScheme;
                  final bottomInset = MediaQuery.of(
                    sheetStateContext,
                  ).viewInsets.bottom;
                  syncLabelControllers(pointsCount);
                  final filledCompanyFields =
                      [
                            _claimantNameController,
                            _claimantPhoneController,
                            _plotNumberController,
                            _landUseController,
                          ]
                          .where(
                            (controller) => controller.text.trim().isNotEmpty,
                          )
                          .length;

                  Widget? feedbackBanner;
                  if (fieldSheetMessage != null) {
                    feedbackBanner = Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: fieldSheetIsError
                            ? sheetColors.errorContainer
                            : sheetColors.tertiaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          HugeIcon(
                            icon: fieldSheetIsError
                                ? HugeIcons.strokeRoundedAlertCircle
                                : HugeIcons.strokeRoundedCheckmarkCircle02,
                            color: fieldSheetIsError
                                ? sheetColors.onErrorContainer
                                : sheetColors.onTertiaryContainer,
                            size: 18,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              fieldSheetMessage!,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: fieldSheetIsError
                                    ? sheetColors.onErrorContainer
                                    : sheetColors.onTertiaryContainer,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () {
                              setSheetState(() {
                                fieldSheetMessage = null;
                              });
                            },
                            child: Text(l10n.t('Dismiss')),
                          ),
                        ],
                      ),
                    );
                  }

                  return Theme(
                    data: Theme.of(context).copyWith(
                      colorScheme: Theme.of(
                        context,
                      ).colorScheme.copyWith(primary: _workspaceAccent),
                    ),
                    child: PopScope(
                      canPop: true,
                      onPopInvokedWithResult: (_, result) async {
                        await _stopAutoFieldCapture();
                      },
                      child: SafeArea(
                        top: false,
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(
                            20,
                            14,
                            20,
                            bottomInset + 20,
                          ),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(
                                  child: Container(
                                    width: 46,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.outlineVariant,
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 14),
                                Text(
                                  mapState.activeFieldId != null
                                      ? l10n.t('Update Area')
                                      : l10n.t('Create Area'),
                                  style: GoogleFonts.inter(
                                    fontSize: 22,
                                    fontWeight: FontWeight.w500,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurface,
                                  ),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  l10n.t(
                                    'Capture boundary points and save your land details.',
                                  ),
                                  style: GoogleFonts.inter(
                                    fontSize: 13,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                                const SizedBox(height: 20),
                                _requiredSheetLabel(context, 'Name'),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _nameController,
                                  textInputAction: TextInputAction.next,
                                  decoration: _sheetInputDecoration(
                                    hint: l10n.t('Enter record name'),
                                    icon: HugeIcons.strokeRoundedTag01,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                Text(
                                  l10n.t('Place'),
                                  style: _sheetLabelStyle(),
                                ),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _placeController,
                                  textInputAction: TextInputAction.next,
                                  decoration: _sheetInputDecoration(
                                    hint: l10n.t('Enter place name'),
                                    icon: HugeIcons.strokeRoundedLocation01,
                                  ),
                                ),
                                const SizedBox(height: 16),
                                _requiredSheetLabel(context, 'Description'),
                                const SizedBox(height: 8),
                                TextField(
                                  controller: _descriptionController,
                                  minLines: 2,
                                  maxLines: 3,
                                  textInputAction: TextInputAction.done,
                                  decoration: _sheetInputDecoration(
                                    hint: l10n.t('Add notes about this land'),
                                    icon: HugeIcons.strokeRoundedNote01,
                                  ),
                                ),
                                if (WorkspaceContext.activeCompanyId !=
                                    null) ...[
                                  const SizedBox(height: 16),
                                  Container(
                                    decoration: BoxDecoration(
                                      color: sheetColors.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: sheetColors.outlineVariant,
                                      ),
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        InkWell(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          onTap: () {
                                            if (showCompanyFields) {
                                              FocusScope.of(context).unfocus();
                                            }
                                            setSheetState(
                                              () => showCompanyFields =
                                                  !showCompanyFields,
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 12,
                                            ),
                                            child: Row(
                                              children: [
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        l10n.t('More fields'),
                                                        style:
                                                            _sheetLabelStyle(),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        l10n.t(
                                                          'Owner, phone, plot number and land use',
                                                        ),
                                                        style: TextStyle(
                                                          fontSize: 12,
                                                          color: sheetColors
                                                              .onSurfaceVariant,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                if (filledCompanyFields >
                                                    0) ...[
                                                  Text(
                                                    '$filledCompanyFields/4',
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color:
                                                          sheetColors.primary,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                ],
                                                AnimatedRotation(
                                                  turns: showCompanyFields
                                                      ? 0.5
                                                      : 0,
                                                  duration: const Duration(
                                                    milliseconds: 180,
                                                  ),
                                                  child: HugeIcon(
                                                    icon: HugeIcons
                                                        .strokeRoundedArrowDown01,
                                                    size: 18,
                                                    color: sheetColors
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (showCompanyFields)
                                          Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              14,
                                              4,
                                              14,
                                              14,
                                            ),
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: [
                                                Text(
                                                  'Owner / claimant',
                                                  style: _sheetLabelStyle(),
                                                ),
                                                const SizedBox(height: 8),
                                                TextField(
                                                  controller:
                                                      _claimantNameController,
                                                  decoration:
                                                      _sheetInputDecoration(
                                                        hint: 'Name (optional)',
                                                        icon: HugeIcons
                                                            .strokeRoundedUser,
                                                      ),
                                                ),
                                                const SizedBox(height: 16),
                                                Text(
                                                  'Owner phone',
                                                  style: _sheetLabelStyle(),
                                                ),
                                                const SizedBox(height: 8),
                                                TextField(
                                                  controller:
                                                      _claimantPhoneController,
                                                  keyboardType:
                                                      TextInputType.phone,
                                                  decoration:
                                                      _sheetInputDecoration(
                                                        hint:
                                                            'Phone (optional)',
                                                        icon: HugeIcons
                                                            .strokeRoundedCall,
                                                      ),
                                                ),
                                                const SizedBox(height: 16),
                                                Text(
                                                  'Plot number',
                                                  style: _sheetLabelStyle(),
                                                ),
                                                const SizedBox(height: 8),
                                                TextField(
                                                  controller:
                                                      _plotNumberController,
                                                  decoration: _sheetInputDecoration(
                                                    hint:
                                                        'Plot number (optional)',
                                                    icon: HugeIcons
                                                        .strokeRoundedTag01,
                                                  ),
                                                ),
                                                const SizedBox(height: 16),
                                                Text(
                                                  'Land use',
                                                  style: _sheetLabelStyle(),
                                                ),
                                                const SizedBox(height: 8),
                                                TextField(
                                                  controller:
                                                      _landUseController,
                                                  decoration: _sheetInputDecoration(
                                                    hint: 'Land use (optional)',
                                                    icon: HugeIcons
                                                        .strokeRoundedMountain,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 18),
                                RecordPhotoPicker(
                                  draft: photoDraft,
                                  enabled: !mapState.isSaving,
                                  limit: photoLimit,
                                ),
                                const SizedBox(height: 12),
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    color: sheetColors.surfaceContainerLow,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: sheetColors.outlineVariant,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedPinLocation02,
                                            size: 17,
                                            color: _workspaceAccent,
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(
                                              l10n.t(
                                                '{count} points captured',
                                                params: {
                                                  'count': '$pointsCount',
                                                },
                                              ),
                                              style: TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w500,
                                                color: sheetColors.onSurface,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 12),
                                      Divider(
                                        height: 1,
                                        color: sheetColors.outlineVariant,
                                      ),
                                      const SizedBox(height: 12),
                                      Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  l10n.t('Perimeter'),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: sheetColors
                                                        .onSurfaceVariant,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Text(
                                                  _formatDistance(
                                                    perimeter,
                                                    distanceUnit,
                                                  ),
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        sheetColors.onSurface,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Container(
                                            width: 1,
                                            height: 44,
                                            color: sheetColors.outlineVariant,
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: PopupMenuButton<AreaDisplayUnit>(
                                              tooltip: l10n.t(
                                                'Choose area display unit',
                                              ),
                                              initialValue: areaDisplayUnit,
                                              onSelected: (unit) =>
                                                  setSheetState(
                                                    () =>
                                                        areaDisplayUnit = unit,
                                                  ),
                                              itemBuilder: (_) => [
                                                for (final unit
                                                    in AreaDisplayUnit.values)
                                                  PopupMenuItem(
                                                    value: unit,
                                                    child: Text(
                                                      l10n.t(unit.label),
                                                    ),
                                                  ),
                                              ],
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    l10n.t('Area'),
                                                    style: TextStyle(
                                                      fontSize: 12,
                                                      color: sheetColors
                                                          .onSurfaceVariant,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Row(
                                                    children: [
                                                      Expanded(
                                                        child: Text(
                                                          MeasurementFormatter.areaIn(
                                                            area,
                                                            areaDisplayUnit,
                                                            distanceUnit,
                                                          ),
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 16,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                            color:
                                                                _workspaceAccent,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(width: 2),
                                                      HugeIcon(
                                                        icon: HugeIcons
                                                            .strokeRoundedArrowDown01,
                                                        size: 16,
                                                        color: _workspaceAccent,
                                                      ),
                                                    ],
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                if (pointsCount > 0) ...[
                                  const SizedBox(height: 16),
                                  Text(
                                    l10n.t('Point labels'),
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    l10n.t(
                                      'Optional. Rename boundary points for reference.',
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Column(
                                      children: List.generate(pointsCount, (
                                        index,
                                      ) {
                                        return Padding(
                                          padding: EdgeInsets.only(
                                            bottom: index == pointsCount - 1
                                                ? 0
                                                : 10,
                                          ),
                                          child: Row(
                                            children: [
                                              SizedBox(
                                                width: 72,
                                                child: Text(
                                                  l10n.t(
                                                    'Point {number}',
                                                    params: {
                                                      'number': '${index + 1}',
                                                    },
                                                  ),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    color: Theme.of(
                                                      context,
                                                    ).colorScheme.onSurface,
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: TextField(
                                                  controller:
                                                      labelControllers[index],
                                                  textInputAction:
                                                      index == pointsCount - 1
                                                      ? TextInputAction.done
                                                      : TextInputAction.next,
                                                  decoration:
                                                      _pointLabelDecoration(
                                                        hint: l10n.t('Label'),
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ),
                                  ),
                                ],
                                if (feedbackBanner != null) ...[
                                  const SizedBox(height: 12),
                                  feedbackBanner,
                                ],
                                const SizedBox(height: 18),
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextButton(
                                        onPressed: mapState.isSaving
                                            ? null
                                            : () async {
                                                await _stopAutoFieldCapture();
                                                if (mapState.activeFieldId ==
                                                    null) {
                                                  notifier.clearPoints();
                                                }
                                                if (sheetContext.mounted) {
                                                  Navigator.pop(sheetContext);
                                                }
                                              },
                                        child: Text(context.l10n.t('Cancel')),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: SizedBox(
                                        height: 52,
                                        child: FeatureAccessLock(
                                          features: const [
                                            'land.create_and_save',
                                          ],
                                          child: ElevatedButton(
                                            onPressed: mapState.isSaving
                                                ? null
                                                : () async {
                                                    final enteredPlace =
                                                        _placeController.text
                                                            .trim();
                                                    final enteredName =
                                                        _nameController.text
                                                            .trim();
                                                    final enteredPhone =
                                                        _phoneController.text
                                                            .trim();
                                                    final enteredDescription =
                                                        _descriptionController
                                                            .text
                                                            .trim();
                                                    final pointLabels =
                                                        _normalizePointLabels(
                                                          labelControllers,
                                                          pointsCount,
                                                        );

                                                    if (enteredName.isEmpty ||
                                                        enteredDescription
                                                            .isEmpty) {
                                                      if (!sheetStateContext
                                                          .mounted) {
                                                        return;
                                                      }
                                                      setSheetState(() {
                                                        fieldSheetMessage = l10n.t(
                                                          'Name and description are required.',
                                                        );
                                                        fieldSheetIsError =
                                                            true;
                                                      });
                                                      return;
                                                    }

                                                    if (photoDraft.busy) return;
                                                    final err = await photoDraft.persist(
                                                      (
                                                        photos,
                                                      ) => notifier.saveOffline(
                                                        name: enteredName,
                                                        place: enteredPlace,
                                                        phone:
                                                            mapState.activeFieldId ==
                                                                null
                                                            ? ''
                                                            : enteredPhone,
                                                        description:
                                                            enteredDescription,
                                                        claimantName:
                                                            _claimantNameController
                                                                .text,
                                                        claimantPhone:
                                                            _claimantPhoneController
                                                                .text,
                                                        plotNumber:
                                                            _plotNumberController
                                                                .text,
                                                        landUse:
                                                            _landUseController
                                                                .text,
                                                        pointLabels:
                                                            pointLabels,
                                                        photos: photos,
                                                      ),
                                                      accepted: (error) =>
                                                          error == null,
                                                    );
                                                    if (!sheetStateContext
                                                        .mounted) {
                                                      return;
                                                    }

                                                    if (err != null) {
                                                      setSheetState(() {
                                                        fieldSheetMessage = err;
                                                        fieldSheetIsError =
                                                            true;
                                                      });
                                                    } else {
                                                      if (sheetContext
                                                          .mounted) {
                                                        Navigator.of(
                                                          sheetContext,
                                                        ).pop(
                                                          mapState.activeFieldId !=
                                                                  null
                                                              ? l10n.t(
                                                                  'Field updated offline successfully. Sync queued.',
                                                                )
                                                              : l10n.t(
                                                                  'Field saved offline successfully. Sync queued.',
                                                                ),
                                                        );
                                                      }
                                                    }
                                                  },
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: _workspaceAccent,
                                              foregroundColor: Theme.of(
                                                sheetContext,
                                              ).colorScheme.onPrimary,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              elevation: mapState.isSaving
                                                  ? 0
                                                  : 2,
                                            ),
                                            child: mapState.isSaving
                                                ? SizedBox(
                                                    width: 22,
                                                    height: 22,
                                                    child:
                                                        CircularProgressIndicator(
                                                          strokeWidth: 2.5,
                                                          color:
                                                              Theme.of(
                                                                    sheetContext,
                                                                  )
                                                                  .colorScheme
                                                                  .onPrimary,
                                                        ),
                                                  )
                                                : Text(
                                                    mapState.activeFieldId !=
                                                            null
                                                        ? l10n.t('Update Area')
                                                        : l10n.t('Save Area'),
                                                    style: GoogleFonts.inter(
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w500,
                                                      letterSpacing: 0.3,
                                                    ),
                                                  ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          );
        },
      );
      if (savedMessage != null && mounted) {
        _nameController.clear();
        _placeController.clear();
        _phoneController.clear();
        _descriptionController.clear();
        _snack(savedMessage);
      }
    } finally {
      photoDraft.dispose();
      for (final controller in labelControllers) {
        controller.dispose();
      }
    }
  }

  Future<void> _showDistanceDialog() async {
    _nameController.clear();
    _placeController.clear();
    _placeController.text =
        await ref.read(recordPlaceResolverProvider).resolve(_distancePoints) ??
        '';
    if (!mounted) return;
    _phoneController.text =
        _optionalTrim(Hive.box('landbox').get('submit_phone')?.toString()) ??
        '';
    _descriptionController.clear();
    final distanceUnit = ref.read(distanceUnitProvider);
    final photoDraft = RecordPhotoDraft();
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Theme.of(context).colorScheme.surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (sheetContext) {
          final l10n = sheetContext.l10n;
          final bottomInset = MediaQuery.of(sheetContext).viewInsets.bottom;
          final totalDistance = _totalDistanceMeters();
          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Container(
                        width: 46,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Theme.of(
                            sheetContext,
                          ).colorScheme.outlineVariant,
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(
                      l10n.t('Save Distance'),
                      style: GoogleFonts.inter(
                        fontSize: 22,
                        fontWeight: FontWeight.w500,
                        color: Theme.of(sheetContext).colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      l10n.t(
                        'Store this measured line locally and send it to the server as a distance record.',
                      ),
                      style: GoogleFonts.inter(
                        fontSize: 13,
                        color: Theme.of(
                          sheetContext,
                        ).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _requiredSheetLabel(context, 'Name'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _nameController,
                      decoration: _sheetInputDecoration(
                        hint: l10n.t('Enter record name'),
                        icon: HugeIcons.strokeRoundedTag01,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(l10n.t('Place'), style: _sheetLabelStyle()),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _placeController,
                      decoration: _sheetInputDecoration(
                        hint: l10n.t('Distance name or place'),
                        icon: HugeIcons.strokeRoundedLocation01,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Text(l10n.t('Phone'), style: _sheetLabelStyle()),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: _sheetInputDecoration(
                        hint: l10n.t('Contact phone'),
                        icon: HugeIcons.strokeRoundedCall,
                      ),
                    ),
                    const SizedBox(height: 14),
                    _requiredSheetLabel(context, 'Description'),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _descriptionController,
                      maxLines: 3,
                      decoration: _sheetInputDecoration(
                        hint: l10n.t('Notes about this distance'),
                        icon: HugeIcons.strokeRoundedNote01,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(
                          sheetContext,
                        ).colorScheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            l10n.t(
                              '{count} points • {distance}',
                              params: {
                                'count': '${_distancePoints.length}',
                                'distance': _formatDistance(
                                  totalDistance,
                                  distanceUnit,
                                ),
                              },
                            ),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (_distancePoints.isNotEmpty) ...[
                            const SizedBox(height: 10),
                            Text(
                              l10n.t('Point labels'),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(
                                  sheetContext,
                                ).colorScheme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 8),
                            StatefulBuilder(
                              builder: (context, setModalState) {
                                return Column(
                                  children: List.generate(
                                    _distancePoints.length,
                                    (index) => Padding(
                                      padding: const EdgeInsets.only(bottom: 8),
                                      child: Row(
                                        children: [
                                          SizedBox(
                                            width: 24,
                                            child: Text(
                                              '${index + 1}.',
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: Theme.of(
                                                  context,
                                                ).colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            child: TextFormField(
                                              initialValue:
                                                  index < _distanceLabels.length
                                                  ? _distanceLabels[index]
                                                  : '${index + 1}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                              ),
                                              decoration: _pointLabelDecoration(
                                                hint:
                                                    '${l10n.t('Point')} ${index + 1}',
                                              ),
                                              onChanged: (value) {
                                                final updated =
                                                    List<String>.from(
                                                      _distanceLabels,
                                                    );
                                                while (updated.length <=
                                                    index) {
                                                  updated.add(
                                                    '${updated.length + 1}',
                                                  );
                                                }
                                                updated[index] =
                                                    value.trim().isEmpty
                                                    ? '${index + 1}'
                                                    : value;
                                                setState(() {
                                                  _distanceLabels = updated;
                                                });
                                              },
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 18),
                    RecordPhotoPicker(draft: photoDraft),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FeatureAccessLock(
                        features: const ['land.create_and_save'],
                        child: ElevatedButton(
                          onPressed: () async {
                            final name = _nameController.text.trim();
                            final place = _placeController.text.trim();
                            final description = _descriptionController.text
                                .trim();
                            if (name.isEmpty || description.isEmpty) {
                              ScaffoldMessenger.of(sheetContext).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    l10n.t(
                                      'Name and description are required.',
                                    ),
                                  ),
                                ),
                              );
                              return;
                            }

                            if (photoDraft.busy) return;
                            await photoDraft.persist(
                              (photos) => _saveDistanceRecord(
                                name: name,
                                place: place,
                                phone: _phoneController.text.trim(),
                                description: description,
                                photos: photos,
                              ),
                            );
                            if (!sheetContext.mounted) return;
                            _nameController.clear();
                            _placeController.clear();
                            _phoneController.clear();
                            _descriptionController.clear();
                            Navigator.pop(sheetContext);
                          },
                          child: Text(l10n.t('Save distance')),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      );
    } finally {
      photoDraft.dispose();
    }
  }
}

// Helper Widgets
class _NavigationMapAction extends StatelessWidget {
  const _NavigationMapAction({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.isActive = false,
  });

  final dynamic icon;
  final String label;
  final VoidCallback onPressed;
  final bool isActive;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final foreground = isActive
        ? theme.colorScheme.onPrimary
        : theme.colorScheme.onSurface;
    return Tooltip(
      message: label,
      child: Material(
        color: isActive
            ? theme.colorScheme.primary
            : theme.colorScheme.surfaceContainerHigh,
        elevation: 3,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onPressed,
          borderRadius: BorderRadius.circular(12),
          child: SizedBox(
            width: 52,
            height: 52,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                HugeIcon(icon: icon, color: foreground, size: 19),
                const SizedBox(height: 2),
                Text(
                  label.toUpperCase(),
                  style: TextStyle(
                    color: foreground,
                    fontSize: 8,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MapControlButton extends StatelessWidget {
  final String? tooltip;
  final dynamic icon;
  final VoidCallback onPressed;
  final bool enabled;
  final bool isLoading;
  final bool isActive;

  const _MapControlButton({
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.enabled = true,
    this.isLoading = false,
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final accent = colors.primary;
    final foreground = isActive
        ? colors.onPrimary
        : (enabled ? accent : colors.onSurfaceVariant);
    return Container(
      decoration: BoxDecoration(
        color: isActive ? accent : colors.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(
              alpha: colors.brightness == Brightness.dark ? 0.3 : 0.12,
            ),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IconButton(
        tooltip: tooltip,
        isSelected: isActive,
        icon: isLoading
            ? SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: foreground,
                ),
              )
            : icon is IconData
            ? Icon(icon as IconData, size: 20, color: foreground)
            : HugeIcon(icon: icon, size: 20, color: foreground),
        onPressed: enabled ? onPressed : null,
        color: foreground,
        iconSize: 22,
      ),
    );
  }
}

class _MapTypeOption extends StatelessWidget {
  final String label;
  final Widget preview;
  final bool isSelected;
  final VoidCallback onTap;
  final bool isLocked;

  const _MapTypeOption({
    required this.label,
    required this.preview,
    required this.isSelected,
    required this.onTap,
    this.isLocked = false,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: isSelected,
      label: isLocked ? '$label, locked' : label,
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          width: 76,
          child: Column(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? colors.primary : colors.outlineVariant,
                    width: isSelected ? 3 : 1.5,
                  ),
                  boxShadow: [
                    if (isSelected)
                      BoxShadow(
                        color: colors.primary.withValues(alpha: 0.35),
                        blurRadius: 10,
                        spreadRadius: 1,
                      ),
                  ],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    preview,
                    if (isLocked)
                      Container(
                        color: Colors.black.withValues(alpha: .28),
                        alignment: Alignment.center,
                        child: const HugeIcon(
                          icon: HugeIcons.strokeRoundedLockKey,
                          size: 22,
                          color: Colors.white,
                        ),
                      ),
                    if (isSelected)
                      Container(color: colors.primary.withValues(alpha: 0.18)),
                  ],
                ),
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
                  color: isSelected ? colors.primary : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LayerOption extends StatelessWidget {
  final String label;
  final Widget icon;
  final Color color;
  final bool isSelected;
  final VoidCallback onTap;
  final int count;
  final VoidCallback? onClear;

  const _LayerOption({
    required this.label,
    required this.icon,
    required this.color,
    required this.isSelected,
    required this.onTap,
    this.count = 0,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: onTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: isSelected ? color : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? color : colors.outlineVariant,
                    width: 2,
                  ),
                ),
                child: Center(
                  child: Opacity(opacity: isSelected ? 1 : 0.45, child: icon),
                ),
              ),
              // Count badge — top-right corner
              if (count > 0)
                Positioned(
                  top: -6,
                  right: -6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected ? color : colors.onSurfaceVariant,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: colors.surface, width: 1.5),
                    ),
                    child: Text(
                      '$count',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 5),
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: isSelected ? color : colors.onSurfaceVariant,
          ),
        ),
        // Clear action — only shown when there's active unsaved data
        SizedBox(
          height: 16,
          child: onClear != null
              ? GestureDetector(
                  onTap: onClear,
                  child: Text(
                    context.l10n.t('Clear'),
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w500,
                      color: Colors.red.shade400,
                    ),
                  ),
                )
              : null,
        ),
      ],
    );
  }
}

class _PointMarker extends StatelessWidget {
  final int index;
  final Color color;
  const _PointMarker({required this.index, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color.withValues(alpha: 0.9),
        border: Border.all(color: Colors.white, width: 2),
      ),
      child: Center(
        child: Text(
          '$index',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
      ),
    );
  }
}

class _CurrentMarker extends StatelessWidget {
  const _CurrentMarker();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        // Outer soft halo to improve visibility on busy tiles.
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFF2563EB).withValues(alpha: 0.20),
          ),
        ),
        Container(
          width: 24,
          height: 24,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF60A5FA), Color(0xFF2563EB)],
            ),
            border: Border.all(color: Colors.white, width: 2.2),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF1D4ED8).withValues(alpha: 0.40),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Center(
            child: Container(
              width: 7,
              height: 7,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _SavedMarkerPin extends StatelessWidget {
  final String label;

  const _SavedMarkerPin({required this.label});

  @override
  Widget build(BuildContext context) {
    final clean = label.trim();
    final markerLabel = clean.isEmpty
        ? ''
        : clean.substring(0, min(2, clean.length)).toUpperCase();
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.deepOrange.withValues(alpha: 0.9),
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: markerLabel.isEmpty
          ? const HugeIcon(
              icon: HugeIcons.strokeRoundedPinLocation02,
              color: Colors.white,
              size: 20,
            )
          : Center(
              child: Text(
                markerLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w500,
                  fontSize: 10,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
    );
  }
}

class _NavigationDestinationMarker extends StatelessWidget {
  const _NavigationDestinationMarker();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.teal.shade700,
        border: Border.all(color: Colors.white, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: const Center(
        child: HugeIcon(
          icon: HugeIcons.strokeRoundedFlag01,
          color: Colors.white,
          size: 18,
        ),
      ),
    );
  }
}

class _NavigationArrowMarker extends StatelessWidget {
  final double bearing;
  const _NavigationArrowMarker({required this.bearing});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: bearing * pi / 180,
      child: Container(
        width: 48,
        height: 48,
        alignment: Alignment.center,
        child: CustomPaint(size: const Size(48, 48), painter: _ArrowPainter()),
      ),
    );
  }
}

class _ArrowPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    // Outer glow circle
    canvas.drawCircle(
      Offset(cx, cy),
      size.width / 2,
      Paint()..color = Colors.teal.withValues(alpha: 0.18),
    );

    // White inner circle
    canvas.drawCircle(
      Offset(cx, cy),
      size.width * 0.36,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.fill,
    );

    canvas.drawCircle(
      Offset(cx, cy),
      size.width * 0.36,
      Paint()
        ..color = Colors.teal.shade700
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // Arrow pointing up (toward destination after rotation)
    final arrowPaint = Paint()
      ..color = Colors.teal.shade700
      ..style = PaintingStyle.fill;

    final arrowPath = ui.Path()
      ..moveTo(cx, cy - size.height * 0.28)
      ..lineTo(cx - size.width * 0.12, cy + size.height * 0.08)
      ..lineTo(cx, cy)
      ..lineTo(cx + size.width * 0.12, cy + size.height * 0.08)
      ..close();

    canvas.drawPath(arrowPath, arrowPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _NavigationTargetMarker extends StatelessWidget {
  const _NavigationTargetMarker();

  @override
  Widget build(BuildContext context) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.teal.withValues(alpha: 0.18),
          ),
        ),
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.teal.shade700,
            border: Border.all(color: Colors.white, width: 2.4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 8,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: const Center(
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedNavigation01,
              color: Colors.white,
              size: 14,
            ),
          ),
        ),
      ],
    );
  }
}

class _NavigationTargetVertexMarker extends StatelessWidget {
  final String label;

  const _NavigationTargetVertexMarker({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.teal.shade700,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.18),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Center(
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 9,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}

class _DistancePointMarker extends StatelessWidget {
  final String label;
  const _DistancePointMarker({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.orange.shade700,
        border: Border.all(color: Colors.white, width: 2),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Center(
        child: Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 10,
          ),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
      ),
    );
  }
}

class _SegmentDistancePill extends StatelessWidget {
  final String text;
  final Color color;

  final bool centered;
  const _SegmentDistancePill({
    required this.text,
    required this.color,
    this.centered = false,
  });

  @override
  Widget build(BuildContext context) {
    return Transform.translate(
      offset: centered ? Offset.zero : const Offset(0, -14),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.95),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.10),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: color,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }
}

class _PlacedMarker {
  final String id;
  final LatLng point;
  final String label;
  final DateTime? createdAt;

  const _PlacedMarker({
    required this.id,
    required this.point,
    required this.label,
    required this.createdAt,
  });
}

class _MarkerDraft {
  final String name;
  final String label;
  final String place;
  final String description;
  final List<Map<String, String>> photos;

  const _MarkerDraft({
    required this.name,
    required this.label,
    required this.place,
    required this.description,
    this.photos = const [],
  });
}

class CompassWidget extends StatefulWidget {
  const CompassWidget({super.key});

  @override
  State<CompassWidget> createState() => _CompassWidgetState();
}

class _CompassWidgetState extends State<CompassWidget> {
  double _heading = 0.0;
  StreamSubscription<CompassEvent>? _compassSubscription;

  @override
  void initState() {
    super.initState();
    _initCompass();
  }

  void _initCompass() {
    _compassSubscription = FlutterCompass.events?.listen((CompassEvent event) {
      if (event.heading != null) {
        if (!mounted) return;
        setState(() {
          _heading = event.heading!;
        });
      }
    });
  }

  @override
  void dispose() {
    _compassSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 50,
      height: 50,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Transform.rotate(
        angle: -_heading * (pi / 180), // Convert degrees to radians and rotate
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Compass circle background
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(
                    context,
                  ).colorScheme.primary.withValues(alpha: 0.2),
                  width: 1,
                ),
              ),
            ),
            // North pointer (red)
            CustomPaint(size: const Size(40, 40), painter: _CompassPainter()),
            // N letter
            Positioned(
              top: 6,
              child: Text(
                context.l10n.t('N'),
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFFE53E3E),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CompassPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final paint = Paint()..style = PaintingStyle.fill;

    // North pointer (red)
    paint.color = const Color(0xFFE53E3E);
    final northPath = ui.Path()
      ..moveTo(center.dx, center.dy - 15)
      ..lineTo(center.dx - 4, center.dy)
      ..lineTo(center.dx, center.dy - 3)
      ..close();
    canvas.drawPath(northPath, paint);

    // South pointer (white with dark border)
    paint.color = Colors.white;
    final southPath = ui.Path()
      ..moveTo(center.dx, center.dy + 15)
      ..lineTo(center.dx + 4, center.dy)
      ..lineTo(center.dx, center.dy + 3)
      ..close();
    canvas.drawPath(southPath, paint);

    // Border for south pointer
    paint
      ..color = const Color(0xFF001F3F).withValues(alpha: 0.3)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.5;
    canvas.drawPath(southPath, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _BottomActionBar extends StatefulWidget {
  final _MapTool activeTool;
  final List<LatLng> distancePoints;
  final double totalDistanceMeters;
  final List<LatLng> fieldPoints;
  final double perimeterMeters;
  final double areaSqm;
  final bool isLocating;
  final bool isMarkerSaving;
  final LandNavigationTarget? navigationTarget;
  final String? navigationDistanceText;
  final String? navigationDurationText;
  final DistanceUnit distanceUnit;
  final VoidCallback onClearNavigation;
  final ValueChanged<_MapTool> onToolChanged;
  final VoidCallback onAddGpsPoint;
  final VoidCallback onUndoDistance;
  final VoidCallback onClearDistance;
  final VoidCallback onSaveDistance;
  final VoidCallback onAddFieldPoint;
  final VoidCallback onUndoField;
  final VoidCallback onClearField;
  final VoidCallback onSaveField;
  final VoidCallback onAddMarkerAtGps;
  final ValueChanged<bool>? onExpandedChanged;
  final VoidCallback? onClose;

  const _BottomActionBar({
    required this.activeTool,
    required this.distancePoints,
    required this.totalDistanceMeters,
    required this.fieldPoints,
    required this.perimeterMeters,
    required this.areaSqm,
    required this.isLocating,
    required this.isMarkerSaving,
    required this.navigationTarget,
    required this.navigationDistanceText,
    required this.navigationDurationText,
    required this.distanceUnit,
    required this.onClearNavigation,
    required this.onToolChanged,
    required this.onAddGpsPoint,
    required this.onUndoDistance,
    required this.onClearDistance,
    required this.onSaveDistance,
    required this.onAddFieldPoint,
    required this.onUndoField,
    required this.onClearField,
    required this.onSaveField,
    required this.onAddMarkerAtGps,
    this.onExpandedChanged,
    this.onClose,
  });

  @override
  State<_BottomActionBar> createState() => _BottomActionBarState();
}

class _BottomActionBarState extends State<_BottomActionBar>
    with SingleTickerProviderStateMixin {
  bool _expanded = false;
  AreaDisplayUnit _areaDisplayUnit = AreaDisplayUnit.automatic;
  late final AnimationController _animController;
  late final Animation<double> _expandAnim;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 260),
    );
    _expandAnim = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggle() {
    setState(() => _expanded = !_expanded);
    widget.onExpandedChanged?.call(_expanded);
    if (_expanded) {
      _animController.forward();
    } else {
      _animController.reverse();
    }
  }

  void _selectTool(_MapTool tool) {
    widget.onToolChanged(tool);
    if (!_expanded) {
      setState(() => _expanded = true);
      widget.onExpandedChanged?.call(_expanded);
      _animController.forward();
    }
  }

  String _statusLine() {
    switch (widget.activeTool) {
      case _MapTool.distance:
        if (widget.distancePoints.isEmpty) {
          return context.l10n.t('Long-press map to add points');
        }
        return context.l10n.t(
          '{count} pts · {distance}',
          params: {
            'count': '${widget.distancePoints.length}',
            'distance': _fmt(widget.totalDistanceMeters),
          },
        );
      case _MapTool.marker:
        return context.l10n.t('Long-press map to place marker');
      case _MapTool.none:
        return widget.fieldPoints.isEmpty
            ? context.l10n.t('Long-press map or use + GPS to add area points')
            : context.l10n.t(
                '{count} area pts · long-press to add more',
                params: {'count': '${widget.fieldPoints.length}'},
              );
    }
  }

  String _fmt(double meters) {
    return MeasurementFormatter.distance(meters, widget.distanceUnit);
  }

  Future<void> _chooseAreaUnit() async {
    final selected = await showModalBottomSheet<AreaDisplayUnit>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.7,
          ),
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text(
                  sheetContext.l10n.t('View area in'),
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500),
                ),
              ),
              for (final unit in AreaDisplayUnit.values)
                ListTile(
                  title: Text(sheetContext.l10n.t(unit.label)),
                  trailing: unit == _areaDisplayUnit
                      ? HugeIcon(
                          size: 20,
                          icon: HugeIcons.strokeRoundedTick02,
                          color: Theme.of(sheetContext).colorScheme.primary,
                        )
                      : null,
                  onTap: () => Navigator.of(sheetContext).pop(unit),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) {
      setState(() => _areaDisplayUnit = selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Main bar
        Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 12,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Drag handle — tap to expand/collapse
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 8, 0, 6),
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    GestureDetector(
                      onTap: _toggle,
                      behavior: HitTestBehavior.opaque,
                      child: SizedBox(
                        width: double.infinity,
                        height: 32,
                        child: Center(
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.outlineVariant,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      top: 0,
                      child: GestureDetector(
                        onTap: widget.onClose,
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          width: 32,
                          height: 32,
                          child: Center(
                            child: Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.06,
                                ),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: HugeIcon(
                                  icon: HugeIcons.strokeRoundedCancel01,
                                  size: 16,
                                  color: theme.colorScheme.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Mode tabs
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    _TabButton(
                      label: l10n.t('Area'),
                      icon: HugeIcons.strokeRoundedSquare,
                      isActive: widget.activeTool == _MapTool.none,
                      hasData: widget.fieldPoints.isNotEmpty,
                      onTap: () => _selectTool(_MapTool.none),
                    ),
                    const SizedBox(width: 6),
                    _TabButton(
                      label: l10n.t('Distance'),
                      icon: HugeIcons.strokeRoundedRuler,
                      isActive: widget.activeTool == _MapTool.distance,
                      hasData: widget.distancePoints.isNotEmpty,
                      onTap: () => _selectTool(
                        widget.activeTool == _MapTool.distance
                            ? _MapTool.none
                            : _MapTool.distance,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _TabButton(
                      label: l10n.t('Marker'),
                      icon: HugeIcons.strokeRoundedPinLocation02,
                      isActive: widget.activeTool == _MapTool.marker,
                      hasData: false,
                      onTap: () => _selectTool(
                        widget.activeTool == _MapTool.marker
                            ? _MapTool.none
                            : _MapTool.marker,
                      ),
                    ),
                  ],
                ),
              ),

              // Collapsed status line
              AnimatedBuilder(
                animation: _expandAnim,
                builder: (context, child) {
                  return ClipRect(
                    child: Align(
                      heightFactor: 1 - _expandAnim.value,
                      child: child,
                    ),
                  );
                },
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 12),
                  child: Text(
                    _statusLine(),
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),

              // Expanded content
              AnimatedBuilder(
                animation: _expandAnim,
                builder: (context, child) {
                  return ClipRect(
                    child: Align(heightFactor: _expandAnim.value, child: child),
                  );
                },
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(context).size.height * 0.45,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                    child: _buildExpandedContent(theme, l10n),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildExpandedContent(ThemeData theme, AppLocalizations l10n) {
    switch (widget.activeTool) {
      case _MapTool.distance:
        return _buildDistanceContent(theme, l10n);
      case _MapTool.marker:
        return _buildMarkerContent(theme, l10n);
      case _MapTool.none:
        return _buildAreaContent(theme, l10n);
    }
  }

  Widget _buildDistanceContent(ThemeData theme, AppLocalizations l10n) {
    final canSave = widget.distancePoints.length >= 2;
    final canUndo = widget.distancePoints.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Stats
        Row(
          children: [
            _StatChip(
              label: l10n.t('Points'),
              value: '${widget.distancePoints.length}',
            ),
            const SizedBox(width: 8),
            _StatChip(
              label: l10n.t('Total'),
              value: _fmt(widget.totalDistanceMeters),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Action buttons
        Row(
          children: [
            Expanded(
              child: _ActionBtn(
                label: l10n.t('+ GPS'),
                isLoading: widget.isLocating,
                enabled: !widget.isLocating,
                isPrimary: true,
                onTap: widget.onAddGpsPoint,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _ActionBtn(
                label: l10n.t('Undo'),
                enabled: canUndo,
                onTap: widget.onUndoDistance,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _ActionBtn(
                label: l10n.t('Clear'),
                enabled: canUndo,
                onTap: widget.onClearDistance,
              ),
            ),
          ],
        ),
        if (canSave) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FeatureAccessLock(
              features: ['land.create_and_save'],
              child: ElevatedButton(
                onPressed: widget.onSaveDistance,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  l10n.t('Save distance'),
                  style: TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildAreaContent(ThemeData theme, AppLocalizations l10n) {
    final count = widget.fieldPoints.length;
    final canSave = count >= 3;
    final canUndo = count > 0;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            _StatChip(label: l10n.t('Points'), value: '$count'),
            const SizedBox(width: 8),
            _StatChip(
              label: l10n.t('Perimeter'),
              value: _fmt(widget.perimeterMeters),
            ),
            const SizedBox(width: 8),
            _StatChip(
              label: l10n.t('Area'),
              value: MeasurementFormatter.areaIn(
                widget.areaSqm,
                _areaDisplayUnit,
                widget.distanceUnit,
              ),
              onTap: _chooseAreaUnit,
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          l10n.t(
            'Long-press the map to add area points, or use + GPS for your current location.',
          ),
          style: TextStyle(
            fontSize: 11,
            color: theme.colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w500,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _ActionBtn(
                label: l10n.t('+ GPS'),
                isLoading: widget.isLocating,
                enabled: !widget.isLocating,
                isPrimary: true,
                onTap: widget.onAddFieldPoint,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _ActionBtn(
                label: l10n.t('Undo'),
                enabled: canUndo,
                onTap: widget.onUndoField,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: _ActionBtn(
                label: l10n.t('Clear'),
                enabled: canUndo,
                onTap: widget.onClearField,
              ),
            ),
          ],
        ),
        if (canSave) ...[
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FeatureAccessLock(
              features: ['land.create_and_save'],
              child: ElevatedButton(
                onPressed: widget.onSaveField,
                style: ElevatedButton.styleFrom(
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  foregroundColor: theme.colorScheme.onPrimary,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  elevation: 0,
                ),
                child: Text(
                  l10n.t('Save area'),
                  style: TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildMarkerContent(ThemeData theme, AppLocalizations l10n) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Center(
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedTouch01,
                    color: theme.colorScheme.primary,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  l10n.t('Long-press anywhere on the map to place a marker'),
                  style: TextStyle(
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FeatureAccessLock(
            features: ['land.create_and_save'],
            child: _ActionBtn(
              label: l10n.t('+ GPS'),
              isLoading: widget.isLocating || widget.isMarkerSaving,
              enabled: !widget.isLocating && !widget.isMarkerSaving,
              isPrimary: true,
              onTap: widget.onAddMarkerAtGps,
            ),
          ),
        ),
      ],
    );
  }
}

class _TabButton extends StatelessWidget {
  final String label;
  final dynamic icon;
  final bool isActive;
  final bool hasData;
  final VoidCallback onTap;

  const _TabButton({
    required this.label,
    required this.icon,
    required this.isActive,
    required this.hasData,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(
            color: isActive
                ? colors.primary
                : colors.onSurface.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              HugeIcon(
                icon: icon,
                size: 14,
                color: isActive ? colors.onPrimary : colors.onSurfaceVariant,
              ),
              const SizedBox(width: 4),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: isActive ? colors.onPrimary : colors.onSurfaceVariant,
                ),
              ),
              if (hasData && !isActive) ...[
                const SizedBox(width: 4),
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Colors.orange,
                    shape: BoxShape.circle,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback? onTap;

  const _StatChip({required this.label, required this.value, this.onTap});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Expanded(
      child: Material(
        color: colors.onSurface.withValues(alpha: 0.06),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          fontSize: 9,
                          fontWeight: FontWeight.w500,
                          color: colors.onSurfaceVariant,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                    if (onTap != null)
                      HugeIcon(
                        icon: HugeIcons.strokeRoundedArrowDown01,
                        size: 14,
                        color: colors.primary,
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final String label;
  final bool enabled;
  final bool isPrimary;
  final bool isLoading;
  final VoidCallback? onTap;

  const _ActionBtn({
    required this.label,
    this.enabled = true,
    this.isPrimary = false,
    this.isLoading = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isEnabled = enabled && !isLoading;
    return GestureDetector(
      onTap: isEnabled ? onTap : null,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isPrimary
              ? (isEnabled ? colors.primary : colors.surfaceContainerHighest)
              : colors.onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Center(
          child: isLoading
              ? SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: colors.onPrimary,
                  ),
                )
              : Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: isPrimary
                        ? (isEnabled
                              ? colors.onPrimary
                              : colors.onSurfaceVariant)
                        : (isEnabled
                              ? colors.primary
                              : colors.onSurfaceVariant),
                  ),
                ),
        ),
      ),
    );
  }
}
