import '../../widget/plan_access_lock.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:ffmpeg_kit_flutter_new_full/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new_full/return_code.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_compass/flutter_compass.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive/hive.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:latlong2/latlong.dart' as ll;
import 'package:path_provider/path_provider.dart';
import 'package:saver_gallery/saver_gallery.dart';

import '../../auth/providers/auth_provider.dart';
import '../../subscriptions/entitlement_provider.dart';
import '../models/coordinate_format.dart';
import '../models/reference_ellipsoid.dart';
import '../services/coordinate_converter.dart';
import '../services/media_upload_queue.dart';
import '../services/placemark_display.dart';
import '../state/land_map_notifier.dart';
import '../state/settings_provider.dart';
import 'location_media_page.dart';
import 'package:video_player/video_player.dart';
import 'package:share_plus/share_plus.dart';
import 'package:permission_handler/permission_handler.dart' hide ServiceStatus;
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/app_feedback.dart';

enum MyLocationAction { savePoint, copyBoth, share }

// ─────────────────────────────────────────────────────────
// Persistent Location-Required Dialog
// ─────────────────────────────────────────────────────────

enum _LocationBlockReason { serviceOff, permissionDenied, permissionForever }

class _LocationRequiredDialog extends StatefulWidget {
  final _LocationBlockReason reason;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  const _LocationRequiredDialog({
    required this.reason,
    required this.onRetry,
    required this.onOpenSettings,
  });

  @override
  State<_LocationRequiredDialog> createState() =>
      _LocationRequiredDialogState();
}

class _LocationRequiredDialogState extends State<_LocationRequiredDialog>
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
    final l10n = context.l10n;

    final bool isForever =
        widget.reason == _LocationBlockReason.permissionForever;
    final bool isService = widget.reason == _LocationBlockReason.serviceOff;

    final String headline = isService
        ? 'Location is turned off'
        : isForever
        ? 'Location access is off'
        : 'Enable live location?';

    final String body = isService
        ? 'TaREF GPS needs Location Services to display live coordinates, track your position, save GPS points, support navigation, and geotag captured photos or videos. You can continue using other app features without live location.'
        : isForever
        ? 'Location access is blocked for TaREF GPS. Enable it in Settings to display live coordinates, save your current position, support navigation, and geotag media. You can continue using the app without live GPS.'
        : 'TaREF GPS uses your current location only for GPS features such as live coordinates, position tracking, saved points, navigation, and automatic photo or video geotagging. Other app features remain available without it.';

    final String primaryLabel = isService || isForever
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
              color: Colors.white,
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
                // Icon badge
                Container(
                  width: 72,
                  height: 72,
                  decoration: BoxDecoration(
                    color: primary.withValues(alpha: 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: HugeIcon(
                    icon: isService
                        ? HugeIcons.strokeRoundedLocationOffline01
                        : HugeIcons.strokeRoundedLocationOffline01,
                    size: 36,
                    color: primary,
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
                    color: Colors.black54,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 28),
                // Primary action
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: isService || isForever
                        ? widget.onOpenSettings
                        : widget.onRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: primary,
                      foregroundColor: Colors.white,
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
                        foregroundColor: Colors.black54,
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

// ─────────────────────────────────────────────────────────
// MyLocationPage
// ─────────────────────────────────────────────────────────

class MyLocationPage extends ConsumerStatefulWidget {
  final bool isTabActive;
  final Future<void> Function()? onRefresh;
  final Future<void> Function(MyLocationAction action)? onMenuAction;
  const MyLocationPage({
    super.key,
    this.isTabActive = false,
    this.onRefresh,
    this.onMenuAction,
  });

  @override
  ConsumerState<MyLocationPage> createState() => _MyLocationPageState();
}

class _MyLocationPageState extends ConsumerState<MyLocationPage>
    with AutomaticKeepAliveClientMixin, WidgetsBindingObserver {
  static const String _latestPhotoKey = 'my_location_latest_photo';
  static const String _recentMediaKey = 'my_location_recent_media';
  static const String _photosDirName = 'geo_photos';
  static const String _galleryAlbumName = 'TaREF GPS - Coordinates';

  StreamSubscription<Position>? _locationSubscription;
  StreamSubscription<ServiceStatus>? _serviceStatusSubscription;
  late final LandMapNotifier _landMapNotifier;

  bool _isInitializing = false;
  bool _isStreaming = false;

  // Instead of showing inline states, we drive a persistent dialog
  _LocationBlockReason? _blockReason;
  bool _blockDialogVisible = false;

  String? _errorMessage;
  bool _isCapturingPhoto = false;
  bool _showCompass = false;
  _GeoTaggedPhoto? _latestPhoto;
  List<_GeoTaggedPhoto> _recentMedia = <_GeoTaggedPhoto>[];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _landMapNotifier = ref.read(landMapProvider.notifier);
    Future.microtask(() async {
      await _restoreRecentMedia();
      if (widget.isTabActive) {
        await _activateTracking();
      }
    });
  }

  @override
  void didUpdateWidget(covariant MyLocationPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isTabActive && !oldWidget.isTabActive) {
      unawaited(_activateTracking());
    } else if (!widget.isTabActive && oldWidget.isTabActive) {
      unawaited(_pauseTracking());
    }
  }

  Future<void> _activateTracking() async {
    await _startServiceStatusListener();
    await _initializeTracking();
  }

  Future<void> _pauseTracking() async {
    await _locationSubscription?.cancel();
    _locationSubscription = null;
    await _serviceStatusSubscription?.cancel();
    _serviceStatusSubscription = null;
    if (!mounted) return;
    setState(() => _isStreaming = false);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _locationSubscription?.cancel();
    _serviceStatusSubscription?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      Future.microtask(_syncLocationAvailability);
    }
  }

  // ── Tracking setup ──────────────────────────────────────

  Future<void> _initializeTracking() async {
    if (!mounted || !widget.isTabActive) return;

    // Skip redundant re-initialization: if the stream is already healthy there
    // is nothing to do. This prevents the location from being restarted every
    // time the user switches back to this tab.
    if (_isStreaming &&
        _locationSubscription != null &&
        _blockReason == null &&
        !_isInitializing) {
      return;
    }

    setState(() {
      _isInitializing = true;
      _isStreaming = false;
      _errorMessage = null;
    });

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      if (!mounted) return;
      await _handleLocationServiceDisabled(isInitializing: false);
      return;
    }

    final accessErr = await _landMapNotifier.ensureLocationAccess();
    if (!mounted || !widget.isTabActive) return;

    if (accessErr != null) {
      if (accessErr.contains('permanently denied')) {
        setState(() {
          _isInitializing = false;
          _blockReason = _LocationBlockReason.permissionForever;
        });
        return;
      }
      if (accessErr.contains('Permission denied')) {
        setState(() {
          _isInitializing = false;
          _blockReason = _LocationBlockReason.permissionDenied;
        });
        return;
      }
      setState(() {
        _isInitializing = false;
        _blockReason = _LocationBlockReason.serviceOff;
      });
      return;
    }

    // All clear — clear any previous block and start streaming
    _blockReason = null;
    _dismissBlockDialog();

    await _landMapNotifier.refreshLocation();
    if (!mounted) return;
    await _startTracking();
    if (!mounted) return;
    setState(() {
      _isInitializing = false;
      _isStreaming = true;
    });
  }

  Future<void> _startTracking() async {
    await _locationSubscription?.cancel();
    if (!mounted) return;

    _locationSubscription =
        Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 1,
            intervalDuration: const Duration(seconds: 2),
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: context.l10n.t('TaREF GPS - Coordinates'),
              notificationText: context.l10n.t('Location tracking is active'),
              enableWakeLock: true,
              notificationIcon: const AndroidResource(
                name: 'ic_launcher',
                defType: 'mipmap',
              ),
            ),
          ),
        ).listen(
          (position) {
            _landMapNotifier.updateCurrentFromPosition(position);
            if (!mounted) return;
            if (_errorMessage != null || _blockReason != null) {
              setState(() {
                _errorMessage = null;
                _blockReason = null;
              });
              _dismissBlockDialog();
            }
          },
          onError: (_) async {
            if (!mounted) return;
            final serviceEnabled = await Geolocator.isLocationServiceEnabled();
            if (!mounted) return;
            if (!serviceEnabled) {
              await _handleLocationServiceDisabled();
            } else {
              setState(() {
                _errorMessage = 'Failed to read live location.';
                _isStreaming = false;
              });
            }
          },
        );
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
        // Service just turned on — re-init quietly when this tab is visible.
        if (!_isInitializing && widget.isTabActive) {
          _initializeTracking();
        }
      },
      onError: (_) {
        if (!mounted) return;
        Future.microtask(_syncLocationAvailability);
      },
    );
  }

  Future<void> _syncLocationAvailability() async {
    if (!mounted || _isInitializing || !widget.isTabActive) return;

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!mounted) return;

    if (!serviceEnabled) {
      await _handleLocationServiceDisabled();
      return;
    }

    if (_blockReason == _LocationBlockReason.serviceOff) {
      await _initializeTracking();
    }
  }

  Future<void> _handleLocationServiceDisabled({
    bool isInitializing = false,
  }) async {
    await _locationSubscription?.cancel();
    _locationSubscription = null;
    if (!mounted) return;

    setState(() {
      _isInitializing = isInitializing;
      _isStreaming = false;
      _errorMessage = null;
      _blockReason = _LocationBlockReason.serviceOff;
    });
  }

  Future<void> _enableLiveLocation() async {
    if (_isInitializing) return;
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!mounted) return;
    if (!serviceEnabled) {
      setState(() => _blockReason = _LocationBlockReason.serviceOff);
      _showBlockDialog();
      return;
    }

    final existing = await Geolocator.checkPermission();
    if (!mounted) return;
    if (existing == LocationPermission.deniedForever) {
      setState(() => _blockReason = _LocationBlockReason.permissionForever);
      _showBlockDialog();
      return;
    }

    setState(() => _isInitializing = true);
    final err = await _landMapNotifier.requestLocationAccess();
    if (!mounted) return;
    if (err != null) {
      setState(() {
        _isInitializing = false;
        _blockReason = err.contains('permanently denied')
            ? _LocationBlockReason.permissionForever
            : _LocationBlockReason.permissionDenied;
      });
      _showBlockDialog();
      return;
    }
    await _initializeTracking();
  }

  // ── Block dialog management ─────────────────────────────

  void _showBlockDialog() {
    if (!mounted || _blockDialogVisible || _blockReason == null) return;
    _blockDialogVisible = true;

    showDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.45),
      builder: (ctx) => _LocationRequiredDialog(
        reason: _blockReason!,
        onRetry: () {
          Navigator.of(ctx).pop();
          Future.microtask(_enableLiveLocation);
        },
        onOpenSettings: () async {
          Navigator.of(ctx).pop();
          if (_blockReason == _LocationBlockReason.serviceOff) {
            await Geolocator.openLocationSettings();
          } else {
            await Geolocator.openAppSettings();
          }
          // After returning from settings, retry init.
          // didChangeAppLifecycleState will also fire on resume — both paths
          // are guarded by _isInitializing / _isStreaming so only one runs.
          if (mounted) Future.microtask(_initializeTracking);
        },
      ),
    ).then((_) {
      _blockDialogVisible = false;
      // NOTE: Do NOT auto-re-show here. The service-status listener and
      // didChangeAppLifecycleState already re-trigger _initializeTracking
      // when the user returns from settings. An auto-re-show loop causes
      // phantom dialogs to appear even after the user has granted permission.
    });
  }

  void _dismissBlockDialog() {
    if (_blockDialogVisible && mounted) {
      // Close the topmost dialog if it's our block dialog
      final nav = Navigator.of(context, rootNavigator: true);
      if (nav.canPop()) nav.pop();
      _blockDialogVisible = false;
    }
  }

  // ── Camera ──────────────────────────────────────────────

  Future<void> _openGeoCamera() async {
    if (_isCapturingPhoto) return;
    setState(() => _isCapturingPhoto = true);

    try {
      final format = ref.read(coordinateFormatProvider);
      final unit = ref.read(distanceUnitProvider);
      final quality = ref.read(photoQualityProvider);
      final captureMode = ref.read(photoCaptureModeProvider);
      final ellipsoid = ref.read(referenceEllipsoidProvider);

      if (captureMode == PhotoCaptureMode.systemCamera && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.t(
                'System camera mode is not available yet, using in-app camera.',
              ),
            ),
          ),
        );
      }

      final capture = await Navigator.of(context).push<_GeoTaggedPhoto>(
        MaterialPageRoute(
          builder: (_) => _GeoCameraCapturePage(
            coordinateFormat: format,
            referenceEllipsoid: ellipsoid,
            distanceUnit: unit,
            quality: quality,
            initialName: _latestPhoto?.name ?? '',
          ),
          fullscreenDialog: true,
        ),
      );

      if (!mounted || capture == null) return;

      final persistedCapture = await _persistCapturedPhoto(capture);
      await _syncCapturedMediaToServer(persistedCapture);
      final saveToGallery = ref.read(saveToGalleryProvider);
      if (saveToGallery) await _saveMediaToGallery(persistedCapture);

      setState(() => _latestPhoto = persistedCapture);
      await _saveRecentMedia(persistedCapture);
      _showCaptureDetails(persistedCapture);
    } on PlatformException catch (e) {
      if (!mounted) return;
      final code = e.code.toLowerCase();
      final message = code.contains('camera_access_denied')
          ? 'Camera permission is denied. Allow camera permission in app settings.'
          : 'Failed to open camera. Please try again.';
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(context.l10n.t(message))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.t('Failed to capture GPS photo. Try again.'),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isCapturingPhoto = false);
    }
  }

  // ── Persistence helpers ─────────────────────────────────

  Future<void> _restoreRecentMedia() async {
    final box = Hive.box('landbox');
    final rawRecent = box.get(_recentMediaKey);
    final restoredRecent = <_GeoTaggedPhoto>[];

    if (rawRecent is List) {
      for (final item in rawRecent.whereType<Map>()) {
        final restored = _GeoTaggedPhoto.fromMap(
          Map<String, dynamic>.from(item),
        );
        if (restored == null) continue;
        if (!await File(restored.imagePath).exists()) continue;
        restoredRecent.add(restored);
      }
    }

    if (restoredRecent.isEmpty) {
      final rawLatest = box.get(_latestPhotoKey);
      if (rawLatest is Map) {
        final restored = _GeoTaggedPhoto.fromMap(
          Map<String, dynamic>.from(rawLatest),
        );
        if (restored != null && await File(restored.imagePath).exists()) {
          restoredRecent.add(restored);
        }
      }
    }

    if (!mounted) return;
    setState(() {
      _recentMedia = restoredRecent;
      _latestPhoto = restoredRecent.isNotEmpty ? restoredRecent.first : null;
    });
  }

  Future<void> _saveRecentMedia(_GeoTaggedPhoto capture) async {
    final next = <_GeoTaggedPhoto>[
      capture,
      ..._recentMedia.where((item) => item.imagePath != capture.imagePath),
    ].take(8).toList();

    final box = Hive.box('landbox');
    await box.put(_latestPhotoKey, capture.toMap());
    await box.put(_recentMediaKey, next.map((item) => item.toMap()).toList());

    if (!mounted) return;
    setState(() => _recentMedia = next);
  }

  Future<void> _syncCapturedMediaToServer(_GeoTaggedPhoto capture) async {
    final session = ref.read(authSessionProvider);
    if (!session.isLoggedIn || !session.isVerified) return;
    final l10n = context.l10n;
    final userId = session.user?.id.toString() ?? '';
    if (userId.isEmpty) return;
    final queue = MediaUploadQueue(Hive.box('landbox'));
    final task = await queue.enqueue(
      userId: userId,
      filePath: capture.imagePath,
      mediaType: capture.mediaType,
      name: capture.name.trim().isEmpty
          ? l10n.t('GPS Capture')
          : capture.name.trim(),
      description: _formatPlacemark(capture.placemark),
      latitude: capture.position?.latitude,
      longitude: capture.position?.longitude,
    );
    final uploaded = await MediaUploadSyncService(
      queue,
    ).syncTask(id: task.id, token: session.token, userId: userId);
    if (!mounted) return;
    final mediaTypeName = l10n.t(
      capture.mediaType == 'video' ? 'Video' : 'Photo',
    );
    if (uploaded) {
      AppFeedback.success(context, l10n.uploaded(mediaTypeName));
    } else {
      AppFeedback.warning(
        context,
        l10n.t(
          '{media} saved locally. Cloud upload queued for retry.',
          params: {'media': mediaTypeName},
        ),
      );
    }
  }

  Future<_GeoTaggedPhoto> _persistCapturedPhoto(_GeoTaggedPhoto capture) async {
    final photosDir = await _getPhotosDirectory();
    final source = File(capture.imagePath);
    var storedPath = capture.imagePath;

    if (await source.exists()) {
      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final keepOriginal = ref.read(saveOriginalPhotoProvider);
      final ext = capture.mediaType == 'video'
          ? _fileExtension(capture.imagePath)
          : '.png';
      final safeName = _safeFileName(capture.name);
      final fileName = safeName.isEmpty
          ? 'gps_$timestamp$ext'
          : '${safeName}_$timestamp$ext';
      final destination = File('${photosDir.path}/$fileName');
      final copied = capture.mediaType == 'video'
          ? await _copyVideoWithLocationOverlay(
              source: source,
              destination: destination,
              capture: capture,
            )
          : keepOriginal
          ? await source.copy(destination.path)
          : await _copyImageWithLocationOverlay(
              source: source,
              destination: destination,
              capture: capture,
            );
      storedPath = copied.path;
      if (source.path != copied.path) {
        try {
          await source.delete();
        } catch (_) {}
      }
    }

    final persisted = capture.copyWith(imagePath: storedPath);
    final box = Hive.box('landbox');
    await box.put(_latestPhotoKey, persisted.toMap());
    return persisted;
  }

  Future<void> _saveMediaToGallery(_GeoTaggedPhoto capture) async {
    try {
      final file = File(capture.imagePath);
      if (!await file.exists()) {
        _debugLog(
          'Gallery save skipped — file not found: ${capture.imagePath}',
        );
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.t('Could not save to gallery — file not found.'),
            ),
          ),
        );
        return;
      }
      final result = await SaverGallery.saveFile(
        filePath: capture.imagePath,
        fileName: file.uri.pathSegments.last,
        albumPath: _galleryAlbumName,
        skipIfExists: false,
      );
      if (!mounted) return;
      if (result.isSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.t(
                capture.mediaType == 'video'
                    ? 'Video saved to gallery'
                    : 'Photo saved to gallery',
              ),
            ),
          ),
        );
      } else {
        _debugLog('Gallery save failed: ${result.errorMessage}');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              context.l10n.t(
                'Could not save media to gallery. Check permissions.',
              ),
            ),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            context.l10n.t(
              'Could not save media to gallery. Check permissions.',
            ),
          ),
        ),
      );
    }
  }

  Future<File> _copyImageWithLocationOverlay({
    required File source,
    required File destination,
    required _GeoTaggedPhoto capture,
  }) async {
    try {
      final bytes = await source.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      final image = frame.image;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final size = Size(image.width.toDouble(), image.height.toDouble());
      canvas.drawImage(image, Offset.zero, Paint());
      _paintPersistedLocationOverlay(
        canvas: canvas,
        size: size,
        capture: capture,
      );
      final picture = recorder.endRecording();
      final rendered = await picture.toImage(image.width, image.height);
      final data = await rendered.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      rendered.dispose();
      picture.dispose();
      if (data == null) return await source.copy(destination.path);
      await destination.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return destination;
    } catch (_) {
      return await source.copy(destination.path);
    }
  }

  Future<File> _copyVideoWithLocationOverlay({
    required File source,
    required File destination,
    required _GeoTaggedPhoto capture,
  }) async {
    File? overlayCard;
    final tempOutput = File('${destination.path}.processing.mp4');
    try {
      overlayCard = await _createVideoOverlayCard(capture: capture);
      if (overlayCard == null || !await overlayCard.exists()) {
        _debugLog('Video overlay card missing. Using original video.');
        return await source.copy(destination.path);
      }
      final command =
          '-y '
          '-i ${_ffmpegQuotePath(source.path)} '
          '-i ${_ffmpegQuotePath(overlayCard.path)} '
          '-filter_complex '
          '"[1:v]scale=350:-1[overlay];'
          '[0:v][overlay]overlay=x=W-w-34:y=H-h-34" '
          '-map 0:v:0 '
          '-map 0:a? '
          '-c:v mpeg4 '
          '-b:v 2500k '
          '-pix_fmt yuv420p '
          '-c:a aac '
          '${_ffmpegQuotePath(tempOutput.path)}';
      final session = await FFmpegKit.execute(command);
      final rc = await session.getReturnCode();
      _debugLog('FFmpeg return code: ${rc?.getValue()}');
      if (ReturnCode.isSuccess(rc) && await tempOutput.exists()) {
        if (await destination.exists()) await destination.delete();
        return await tempOutput.rename(destination.path);
      }
    } catch (_) {
    } finally {
      try {
        if (overlayCard != null && await overlayCard.exists()) {
          await overlayCard.delete();
        }
      } catch (_) {}
      try {
        if (await tempOutput.exists()) await tempOutput.delete();
      } catch (_) {}
    }
    return await source.copy(destination.path);
  }

  Future<File?> _createVideoOverlayCard({
    required _GeoTaggedPhoto capture,
  }) async {
    try {
      final format = ref.read(coordinateFormatProvider);
      final ellipsoid = ref.read(referenceEllipsoidProvider);
      final unit = ref.read(distanceUnitProvider);
      final lines = _buildOverlayLines(
        l10n: context.l10n,
        capture: capture,
        coordinateFormat: format,
        referenceEllipsoid: ellipsoid,
        unit: unit,
        includeLocationNote: false,
      );
      final title = capture.name.trim();
      const maxWidth = 620.0;
      const padding = 32.0;
      const spacing = 8.0;
      final painters = <TextPainter>[];
      if (title.isNotEmpty) {
        painters.add(
          _overlayPainter(
            title,
            fontSize: 26,
            weight: FontWeight.w500,
            maxWidth: maxWidth,
          ),
        );
      }
      for (final line in lines) {
        painters.add(
          _overlayPainter(
            line,
            fontSize: 20,
            weight: FontWeight.w500,
            maxWidth: maxWidth,
          ),
        );
      }
      if (painters.isEmpty) return null;
      final textHeight =
          painters.fold<double>(0, (sum, p) => sum + p.height) +
          spacing * (painters.length - 1);
      final textWidth = painters.fold<double>(
        0,
        (maxLine, p) => max(maxLine, p.width),
      );
      final cardWidth = textWidth + padding * 1.8;
      final cardHeight = textHeight + padding * 1.4;
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final size = Size(cardWidth, cardHeight);
      canvas.drawRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(22)),
        Paint()..color = Colors.black.withValues(alpha: 0.42),
      );
      var y = padding * 0.7;
      for (final painter in painters) {
        painter.paint(canvas, Offset(cardWidth - padding - painter.width, y));
        y += painter.height + spacing;
      }
      final picture = recorder.endRecording();
      final image = await picture.toImage(cardWidth.ceil(), cardHeight.ceil());
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      picture.dispose();
      image.dispose();
      if (data == null) return null;
      final dir = await getTemporaryDirectory();
      final file = File(
        '${dir.path}/geo_overlay_${DateTime.now().microsecondsSinceEpoch}.png',
      );
      await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      return file;
    } catch (_) {
      return null;
    }
  }

  String _ffmpegQuotePath(String path) =>
      '\'${path.replaceAll('\'', '\'\\\\\'\'')}\'';

  void _debugLog(String message) {
    if (!kDebugMode) return;
    debugPrint('[MyLocationPage] $message');
  }

  void _paintPersistedLocationOverlay({
    required Canvas canvas,
    required Size size,
    required _GeoTaggedPhoto capture,
  }) {
    final format = ref.read(coordinateFormatProvider);
    final ellipsoid = ref.read(referenceEllipsoidProvider);
    final unit = ref.read(distanceUnitProvider);
    final lines = _buildOverlayLines(
      l10n: context.l10n,
      capture: capture,
      coordinateFormat: format,
      referenceEllipsoid: ellipsoid,
      unit: unit,
    );
    final textScale = (size.shortestSide / 900).clamp(1.0, 2.4);
    final padding = 34.0 * textScale;
    final maxWidth = min(size.width * 0.72, 520.0 * textScale);
    final titleSize = 22.0 * textScale;
    final lineSize = 17.0 * textScale;
    final spacing = 8.0 * textScale;
    final painters = <TextPainter>[];
    if (capture.name.trim().isNotEmpty) {
      painters.add(
        _overlayPainter(
          capture.name.trim(),
          fontSize: titleSize,
          weight: FontWeight.w500,
          maxWidth: maxWidth,
        ),
      );
    }
    for (final line in lines) {
      painters.add(
        _overlayPainter(
          line,
          fontSize: lineSize,
          weight: FontWeight.w500,
          maxWidth: maxWidth,
        ),
      );
    }
    if (painters.isEmpty) return;
    final blockHeight =
        painters.fold<double>(0, (sum, p) => sum + p.height) +
        spacing * (painters.length - 1);
    final blockWidth = painters.fold<double>(
      0,
      (maxW, p) => max(maxW, p.width),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          size.width - blockWidth - padding * 1.45,
          size.height - blockHeight - padding * 1.35,
          blockWidth + padding * 0.8,
          blockHeight + padding * 0.7,
        ),
        Radius.circular(18 * textScale),
      ),
      Paint()..color = Colors.black.withValues(alpha: 0.34),
    );
    var y = size.height - padding - blockHeight;
    for (final painter in painters) {
      painter.paint(canvas, Offset(size.width - padding - painter.width, y));
      y += painter.height + spacing;
    }
  }

  TextPainter _overlayPainter(
    String text, {
    required double fontSize,
    required FontWeight weight,
    required double maxWidth,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: Colors.white,
          fontSize: fontSize,
          fontWeight: weight,
          height: 1.22,
          shadows: [
            Shadow(
              color: Colors.black.withValues(alpha: 0.86),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
      ),
      textAlign: TextAlign.right,
      textDirection: TextDirection.ltr,
      maxLines: 2,
      ellipsis: '...',
    )..layout(maxWidth: maxWidth);
    return painter;
  }

  Future<Directory> _getPhotosDirectory() async {
    final appDir = await getApplicationDocumentsDirectory();
    final photosDir = Directory('${appDir.path}/$_photosDirName');
    if (!await photosDir.exists()) await photosDir.create(recursive: true);
    return photosDir;
  }

  String _fileExtension(String path) {
    final index = path.lastIndexOf('.');
    if (index == -1) return '.jpg';
    final ext = path.substring(index);
    return ext.isEmpty ? '.jpg' : ext;
  }

  String _safeFileName(String name) {
    final trimmed = name.trim().toLowerCase();
    if (trimmed.isEmpty) return '';
    final cleaned = trimmed.replaceAll(RegExp(r'[^a-z0-9]+'), '_');
    return cleaned.replaceAll(RegExp(r'^_+|_+$'), '');
  }

  void _showCaptureDetails(_GeoTaggedPhoto capture) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        final format = ref.read(coordinateFormatProvider);
        return _CapturedPhotoDetailsSheet(
          capture: capture,
          formattedCoordinates: capture.position == null
              ? context.l10n.t('Coordinates unavailable')
              : CoordinateFormatter.format(
                  capture.position!.latitude,
                  capture.position!.longitude,
                  format,
                ),
          coordinateFormat: format,
          referenceEllipsoid: ref.read(referenceEllipsoidProvider),
          distanceUnit: ref.read(distanceUnitProvider),
          onDelete: () => _deleteCapture(capture),
        );
      },
    );
  }

  Future<void> _deleteCapture(_GeoTaggedPhoto capture) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.t('Delete media?')),
        content: Text(
          context.l10n.t(
            'This will delete the media from this device and from the cloud if uploaded.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.t('Cancel')),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              context.l10n.t('Delete'),
              style: const TextStyle(color: Colors.red),
            ),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    // Delete local file
    try {
      final file = File(capture.imagePath);
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {}

    // Remove from recent media list and persist
    final updatedMedia = _recentMedia
        .where((item) => item.imagePath != capture.imagePath)
        .toList();
    final box = Hive.box('landbox');
    await box.put(
      _recentMediaKey,
      updatedMedia.map((item) => item.toMap()).toList(),
    );
    if (updatedMedia.isNotEmpty) {
      await box.put(_latestPhotoKey, updatedMedia.first.toMap());
    } else {
      await box.delete(_latestPhotoKey);
    }

    if (!mounted) return;
    setState(() {
      _recentMedia = updatedMedia;
      _latestPhoto = updatedMedia.isNotEmpty ? updatedMedia.first : null;
    });

    // Note: Cloud deletion requires the media ID which is not stored locally.
    // The media will be removed from the cloud on next sync or manually from the cloud media page.

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          context.l10n.t(
            capture.mediaType == 'video' ? 'Video deleted' : 'Photo deleted',
          ),
        ),
      ),
    );
  }

  // ── Build ────────────────────────────────────────────────

  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final l10n = context.l10n;
    final baseTheme = Theme.of(context);
    final accent = baseTheme.brightness == Brightness.dark
        ? baseTheme.colorScheme.primary
        : const Color(0xFF001F3F);
    final theme = baseTheme.copyWith(
      colorScheme: baseTheme.colorScheme.copyWith(primary: accent),
    );
    final st = ref.watch(landMapProvider);
    final ellipsoid = ref.watch(referenceEllipsoidProvider);
    final selectedDatum = ref.watch(selectedDatumProvider);
    final unit = ref.watch(distanceUnitProvider);
    final coordinateFormat = ref.watch(coordinateFormatProvider);

    final lat = st.current?.latitude;
    final lon = st.current?.longitude;
    final coordinateText = lat != null && lon != null
        ? CoordinateFormatter.format(lat, lon, coordinateFormat)
        : '--';

    final utmData = st.current == null
        ? null
        : CoordinateConverter.deriveDisplayCoordinate(
            st.current!,
            ellipsoid,
            selectedDatum,
          ).utm;
    final eastingText = utmData != null
        ? utmData.easting.toStringAsFixed(1)
        : '—';
    final northingText = utmData != null
        ? utmData.northing.toStringAsFixed(1)
        : '—';
    final utmZoneText = utmData != null
        ? '${utmData.zoneNumber}${utmData.zoneLetter}'
        : '--';

    final altitudeText = _formatDistanceValue(st.altitudeMeters, unit);
    final speedText = _formatSpeed(st.speedMps, unit);
    final qualityKey = _qualityFromAccuracy(st.accuracyMeters);
    final qualityColor = _qualityColor(qualityKey);
    final quality = l10n.t(qualityKey);
    final lastUpdateText = _formatLastUpdated(st.locationTimestamp);
    final accuracyText = _formatDistanceValue(st.accuracyMeters, unit);
    final ageText = _formatAge(st.locationTimestamp);

    final bool isLive = _isStreaming && _blockReason == null;
    final Color headerColor = theme.brightness == Brightness.dark
        ? theme.colorScheme.surfaceContainerHigh
        : theme.colorScheme.primary;

    return SafeArea(
      bottom: false,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    l10n.t('Navigate'),
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: theme.colorScheme.onSurface,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                PopupMenuButton<MyLocationAction>(
                  tooltip: l10n.t('More'),
                  padding: EdgeInsets.zero,
                  color: theme.colorScheme.surface,
                  icon: Container(
                    width: 44,
                    height: 44,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: HugeIcon(
                      icon: HugeIcons.strokeRoundedMoreHorizontal,
                      size: 20,
                      color: theme.colorScheme.onSurface,
                    ),
                  ),
                  onSelected: (action) {
                    if (action == MyLocationAction.savePoint &&
                        ref
                                .read(entitlementProvider)
                                .asData
                                ?.value['land.create_and_save']
                                ?.allowed ==
                            false) {
                      openPlansAccess(context);
                      return;
                    }
                    widget.onMenuAction?.call(action);
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: MyLocationAction.copyBoth,
                      child: Text(l10n.t('Copy coordinates')),
                    ),
                    PopupMenuItem(
                      value: MyLocationAction.share,
                      child: Text(l10n.t('Share location')),
                    ),
                    PopupMenuItem(
                      value: MyLocationAction.savePoint,
                      child: FeatureAccessLock(
                        features: const ['land.create_and_save'],
                        child: Text(l10n.t('Save location')),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _NavigateModeButton(
                      label: l10n.t('My Location'),
                      icon: HugeIcons.strokeRoundedGps01,
                      selected: !_showCompass,
                      onTap: () {
                        if (_showCompass) {
                          setState(() => _showCompass = false);
                        }
                      },
                    ),
                  ),
                  Expanded(
                    child: _NavigateModeButton(
                      label: l10n.t('Compass'),
                      icon: HugeIcons.strokeRoundedCompass01,
                      selected: _showCompass,
                      onTap: () {
                        if (!_showCompass) {
                          setState(() => _showCompass = true);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: _showCompass
                ? _CompassPage(isActive: widget.isTabActive)
                : SingleChildScrollView(
                    child: Container(
                      color: theme.scaffoldBackgroundColor,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Header card ──────────────────────────────
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: Stack(
                              clipBehavior: Clip.none,
                              children: [
                                Container(
                                  width: double.infinity,
                                  padding: const EdgeInsets.fromLTRB(
                                    20,
                                    20,
                                    20,
                                    44,
                                  ),
                                  decoration: BoxDecoration(
                                    color: headerColor,
                                    borderRadius: BorderRadius.circular(22),
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      // Live location status
                                      _LiveStatusPill(
                                        isLive: isLive,
                                        isLoading: _isInitializing,
                                      ),
                                      const SizedBox(height: 24),

                                      // UTM coordinates — hero numbers
                                      _CoordDisplay(
                                        label: l10n.t('EASTING'),
                                        value: eastingText,
                                        theme: theme,
                                      ),
                                      const SizedBox(height: 18),
                                      _CoordDisplay(
                                        label: l10n.t('NORTHING'),
                                        value: northingText,
                                        theme: theme,
                                      ),
                                      const SizedBox(height: 18),

                                      // Zone + selected coordinate format
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 10,
                                        ),
                                        decoration: BoxDecoration(
                                          color: Colors.white.withValues(
                                            alpha: 0.12,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                        ),
                                        child: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                _SubInfoChip(
                                                  label: l10n.t('Zone'),
                                                  value: utmZoneText,
                                                ),
                                                _SubInfoDot(),
                                                _SubInfoChip(
                                                  label: l10n.t('Format'),
                                                  value: coordinateFormat
                                                      .shortName,
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 6),
                                            AnimatedSwitcher(
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              child: Text(
                                                coordinateText,
                                                key: ValueKey(coordinateText),
                                                textAlign: TextAlign.center,
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 13,
                                                  fontWeight: FontWeight.w500,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      Text(
                                        '${l10n.t('Datum')} · ${l10n.t(ref.watch(selectedReferenceNameProvider))}   ·   ${l10n.t('Updated')} $lastUpdateText',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: Colors.white54,
                                              fontWeight: FontWeight.w500,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                // FAB camera button
                                Positioned(
                                  right: 20,
                                  bottom: -24,
                                  child: _CameraFab(
                                    isLoading: _isCapturingPhoto,
                                    onTap: _isCapturingPhoto
                                        ? null
                                        : _openGeoCamera,
                                    color: headerColor,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 40),

                          if (_blockReason != null) ...[
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                              ),
                              child: Card(
                                elevation: 0,
                                color: theme.colorScheme.surface,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Row(
                                    children: [
                                      HugeIcon(
                                        icon: HugeIcons
                                            .strokeRoundedLocationOffline01,
                                        color: theme.colorScheme.primary,
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              l10n.t(
                                                'Live location is unavailable',
                                              ),
                                              style: TextStyle(
                                                fontWeight: FontWeight.w500,
                                              ),
                                            ),
                                            SizedBox(height: 4),
                                            Text(
                                              l10n.t(
                                                'Live coordinates and GPS tracking are off. Other app features remain available.',
                                              ),
                                              style: TextStyle(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                                height: 1.3,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      TextButton(
                                        onPressed: _enableLiveLocation,
                                        child: Text(l10n.t('Enable')),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                          ],

                          // ── Stats grid ───────────────────────────────
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _StatsGrid(
                              altitude: altitudeText,
                              accuracy: accuracyText,
                              quality: quality,
                              qualityColor: qualityColor,
                              age: ageText,
                              speed: speedText,
                              isStreaming: _isStreaming,
                            ),
                          ),

                          const SizedBox(height: 16),

                          // ── Recent media ─────────────────────────────
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            child: _RecentMediaStrip(
                              media: _recentMedia,
                              isLoggedIn: ref
                                  .watch(authSessionProvider)
                                  .isLoggedIn,
                              onViewMore: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => const LocationMediaPage(),
                                ),
                              ),
                              onOpenItem: _showCaptureDetails,
                              onCapture: _openGeoCamera,
                            ),
                          ),

                          const SizedBox(height: 32),
                        ],
                      ),
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  // ── Formatters ──────────────────────────────────────────

  String _formatAge(DateTime? timestamp) {
    if (timestamp == null) return '—';
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 0) return '—';
    final h = diff.inHours.toString().padLeft(2, '0');
    final m = diff.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = diff.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$h:$m:$s';
  }

  String _formatLastUpdated(DateTime? ts) {
    if (ts == null) return '—';
    return '${ts.hour.toString().padLeft(2, '0')}:'
        '${ts.minute.toString().padLeft(2, '0')}:'
        '${ts.second.toString().padLeft(2, '0')}';
  }

  String _qualityFromAccuracy(double? accuracy) {
    if (accuracy == null) return 'Unknown';
    if (accuracy <= 8) return 'Good';
    if (accuracy <= 20) return 'Fair';
    return 'Poor';
  }

  Color _qualityColor(String quality) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    switch (quality) {
      case 'Good':
        return dark ? const Color(0xFF4ADE80) : const Color(0xFF1B8F4B);
      case 'Fair':
        return dark ? const Color(0xFFFBBF24) : const Color(0xFFC67B12);
      case 'Poor':
        return dark ? const Color(0xFFFF7B72) : const Color(0xFFC94835);
      default:
        return theme.colorScheme.onSurfaceVariant;
    }
  }

  String _formatDistanceValue(double? meters, DistanceUnit unit) {
    if (meters == null) return '—';
    if (unit == DistanceUnit.feet) {
      return '${(meters * 3.28084).toStringAsFixed(1)} ft';
    }
    return '${meters.toStringAsFixed(1)} m';
  }

  String _formatSpeed(double? mps, DistanceUnit unit) {
    if (mps == null || mps < 0) return '—';
    if (unit == DistanceUnit.feet) {
      final mph = mps * 2.23694;
      return '${mph.toStringAsFixed(1)} mph';
    }
    final kmh = mps * 3.6;
    return '${kmh.toStringAsFixed(1)} km/h';
  }
}

// ─────────────────────────────────────────────────────────
// Small header UI helpers
// ─────────────────────────────────────────────────────────

class _NavigateModeButton extends StatelessWidget {
  const _NavigateModeButton({
    required this.label,
    required this.icon,
    required this.selected,
    this.onTap,
  });

  final String label;
  final List<List<dynamic>> icon;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      child: Container(
        decoration: BoxDecoration(
          color: selected ? colors.surface : Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          boxShadow: selected
              ? [
                  BoxShadow(
                    color: colors.shadow.withValues(alpha: 0.08),
                    blurRadius: 5,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: Colors.transparent,
          borderRadius: BorderRadius.circular(11),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(11),
            overlayColor: const WidgetStatePropertyAll(Colors.transparent),
            child: SizedBox(
              height: 40,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  HugeIcon(
                    icon: icon,
                    size: 16,
                    color: selected
                        ? colors.onSurface
                        : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 7),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: selected
                            ? colors.onSurface
                            : colors.onSurfaceVariant,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CompassPage extends ConsumerStatefulWidget {
  const _CompassPage({required this.isActive});

  final bool isActive;

  @override
  ConsumerState<_CompassPage> createState() => _CompassPageState();
}

class _CompassPageState extends ConsumerState<_CompassPage> {
  StreamSubscription<CompassEvent>? _compassSubscription;
  StreamSubscription<Position>? _positionSubscription;
  double? _heading;
  double? _accuracy;
  Position? _currentPosition;
  bool _hasPermission = false;
  bool _checkingPermission = true;

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _checkPermissionAndStart();
  }

  @override
  void didUpdateWidget(covariant _CompassPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive && !oldWidget.isActive) {
      _checkPermissionAndStart();
    } else if (!widget.isActive && oldWidget.isActive) {
      unawaited(_compassSubscription?.cancel());
      unawaited(_positionSubscription?.cancel());
      _compassSubscription = null;
      _positionSubscription = null;
      setState(() {
        _heading = null;
        _accuracy = null;
        _currentPosition = null;
        _hasPermission = false;
        _checkingPermission = true;
      });
    }
  }

  Future<void> _checkPermissionAndStart() async {
    if (!widget.isActive) return;
    if (Platform.isAndroid) {
      var status = await Permission.locationWhenInUse.status;
      if (!status.isGranted) {
        status = await Permission.locationWhenInUse.request();
        if (!mounted || !widget.isActive) return;
        if (!status.isGranted) {
          setState(() {
            _hasPermission = false;
            _checkingPermission = false;
          });
          return;
        }
      }
    }
    if (!mounted || !widget.isActive) return;
    setState(() {
      _hasPermission = true;
      _checkingPermission = false;
    });
    _startListening();
    _startPositionTracking();
  }

  void _startListening() {
    _compassSubscription?.cancel();
    _compassSubscription = FlutterCompass.events?.listen((event) {
      if (!mounted || !widget.isActive) return;
      final h = event.heading;
      if (h == null) return;
      setState(() {
        _heading = h;
        _accuracy = event.accuracy;
      });
    });
  }

  void _startPositionTracking() {
    _positionSubscription?.cancel();
    Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
          ),
        )
        .then((position) {
          if (!mounted || !widget.isActive) return;
          setState(() => _currentPosition = position);
        })
        .catchError((_) {});

    _positionSubscription =
        Geolocator.getPositionStream(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 5,
          ),
        ).listen((position) {
          if (!mounted || !widget.isActive) return;
          setState(() => _currentPosition = position);
        }, onError: (_) {});
  }

  @override
  void dispose() {
    _compassSubscription?.cancel();
    _positionSubscription?.cancel();
    super.dispose();
  }

  String get _headingText {
    final h = _displayHeading;
    if (h == null) return '--';
    return '${(h % 360).toStringAsFixed(0)}°';
  }

  String get _directionText {
    final h = _displayHeading;
    if (h == null) return 'Unavailable';
    const labels = [
      'North',
      'North East',
      'East',
      'South East',
      'South',
      'South West',
      'West',
      'North West',
    ];
    return context.l10n.t(labels[((h + 22.5) / 45).floor() % labels.length]);
  }

  String get _shortDirectionText {
    final h = _displayHeading;
    if (h == null) return '--';
    const labels = ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW'];
    return context.l10n.compassAbbreviation(
      labels[((h + 22.5) / 45).floor() % labels.length],
    );
  }

  /// Returns heading corrected for the compass north type setting.
  double? get _displayHeading {
    final h = _heading;
    if (h == null) return null;
    final northType = ref.read(compassNorthTypeProvider);
    if (northType == CompassNorthType.trueNorth) {
      final declination = _estimateMagneticDeclination();
      return (h + declination) % 360;
    }
    return h;
  }

  /// Approximate magnetic declination in degrees based on current GPS position.
  /// Uses a simplified dipole model. Positive = east declination.
  double _estimateMagneticDeclination() {
    final pos = _currentPosition;
    if (pos == null) return 0;
    // Simplified World Magnetic Model approximation
    // Declination varies by location; this gives a rough estimate
    final lat = pos.latitude;
    final lon = pos.longitude;
    // Simple tilted dipole approximation
    return 11.5 * sin((lon + 21) * pi / 180) * cos(lat * pi / 180);
  }

  String get _northTypeLabel {
    final northType = ref.watch(compassNorthTypeProvider);
    return context.l10n.t(
      northType == CompassNorthType.trueNorth ? 'True North' : 'Magnetic',
    );
  }

  String get _accuracyText {
    final a = _accuracy;
    if (a == null) return '--';
    return '±${a.toStringAsFixed(0)}°';
  }

  String get _accuracyQualityText {
    final a = _accuracy;
    if (a == null) return context.l10n.t('Not reported');
    if (a <= 10) return context.l10n.t('High');
    if (a <= 25) return context.l10n.t('Moderate');
    return context.l10n.t('Low');
  }

  String get _utmZoneText {
    final pos = _currentPosition;
    if (pos == null) return '--';
    final ellipsoid = ref.read(referenceEllipsoidProvider);
    final utm = CoordinateConverter.deriveDisplayCoordinate(
      ll.LatLng(pos.latitude, pos.longitude),
      ellipsoid,
      ref.read(selectedDatumProvider),
    ).utm;
    if (utm == null) return '--';
    return '${utm.zoneNumber}${utm.zoneLetter} ${context.l10n.t(ref.read(selectedReferenceNameProvider))}';
  }

  String get _eastingText {
    final pos = _currentPosition;
    if (pos == null) return '--';
    final ellipsoid = ref.read(referenceEllipsoidProvider);
    final utm = CoordinateConverter.deriveDisplayCoordinate(
      ll.LatLng(pos.latitude, pos.longitude),
      ellipsoid,
      ref.read(selectedDatumProvider),
    ).utm;
    if (utm == null) return '--';
    return utm.easting.toStringAsFixed(1);
  }

  String get _northingText {
    final pos = _currentPosition;
    if (pos == null) return '--';
    final ellipsoid = ref.read(referenceEllipsoidProvider);
    final utm = CoordinateConverter.deriveDisplayCoordinate(
      ll.LatLng(pos.latitude, pos.longitude),
      ellipsoid,
      ref.read(selectedDatumProvider),
    ).utm;
    if (utm == null) return '--';
    return utm.northing.toStringAsFixed(1);
  }

  Color _accuracyColor() {
    final a = _accuracy;
    final theme = Theme.of(context);
    if (a == null) return theme.colorScheme.onSurfaceVariant;
    final dark = theme.brightness == Brightness.dark;
    if (a <= 10) {
      return dark ? const Color(0xFF4ADE80) : const Color(0xFF14804A);
    }
    if (a <= 25) {
      return dark ? const Color(0xFFFBBF24) : const Color(0xFFB54708);
    }
    return dark ? const Color(0xFFFF7B72) : const Color(0xFFB42318);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final colors = theme.colorScheme;

    return Column(
      children: [
        Expanded(
          child: _checkingPermission
              ? const Center(child: CircularProgressIndicator())
              : !_hasPermission
              ? _buildPermissionDenied()
              : LayoutBuilder(
                  builder: (context, constraints) {
                    final dialSize = min(constraints.maxWidth - 32, 340.0);
                    return SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 24, 16, 32),
                        child: Column(
                          children: [
                            // Compass dial
                            SizedBox(
                              width: dialSize,
                              height: dialSize,
                              child: CustomPaint(
                                painter: _CompassRingPainter(
                                  heading: _heading ?? 0,
                                  l10n: context.l10n,
                                  colors: colors,
                                ),
                                child: Stack(
                                  alignment: Alignment.center,
                                  children: [
                                    // Compass ring rotates
                                    Transform.rotate(
                                      angle:
                                          -((_displayHeading ?? 0) * pi / 180),
                                      child: CustomPaint(
                                        size: Size.square(dialSize),
                                        painter: _CompassRingPainter(
                                          heading:
                                              0, // ring handles labels only
                                          l10n: context.l10n,
                                          colors: colors,
                                        ),
                                      ),
                                    ),

                                    // Crosshair stays fixed
                                    CustomPaint(
                                      size: Size.square(dialSize),
                                      painter: _CrosshairPainter(
                                        color: colors.onSurfaceVariant,
                                      ),
                                    ),

                                    // Fixed North indicator
                                    Positioned(
                                      top: dialSize * 0.04,
                                      child: CustomPaint(
                                        size: const Size(24, 30),
                                        painter: _NorthTrianglePainter(),
                                      ),
                                    ),

                                    // Center point
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: colors.onSurface,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            const SizedBox(height: 32),

                            // Heading display
                            Text(
                              '$_headingText $_shortDirectionText',
                              style: theme.textTheme.displayMedium?.copyWith(
                                color: colors.onSurface,
                                fontWeight: FontWeight.w500,
                                fontSize: 48,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _directionText,
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: primary,
                                fontWeight: FontWeight.w500,
                              ),
                            ),

                            const SizedBox(height: 24),

                            // GPS details — listed layout
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: colors.surface,
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Compass accuracy
                                  _CompassDetailRow(
                                    icon: HugeIcons.strokeRoundedLocation01,
                                    iconColor: _accuracyColor(),
                                    label: context.l10n.t('Compass accuracy'),
                                    value: _accuracyText,
                                    badge: _accuracyQualityText,
                                    badgeColor: _accuracyColor(),
                                  ),
                                  const Divider(height: 20),
                                  // UTM Zone
                                  _CompassDetailRow(
                                    icon: HugeIcons.strokeRoundedGrid,
                                    iconColor: colors.onSurfaceVariant,
                                    label: context.l10n.t('UTM Zone'),
                                    value: _utmZoneText,
                                  ),
                                  const Divider(height: 20),
                                  // Easting
                                  _CompassDetailRow(
                                    icon: HugeIcons.strokeRoundedArrowRight01,
                                    iconColor: primary,
                                    label: context.l10n.t('Easting'),
                                    value: _eastingText,
                                    badge: context.l10n.t('E'),
                                    badgeColor: primary,
                                  ),
                                  const Divider(height: 20),
                                  // Northing
                                  _CompassDetailRow(
                                    icon: HugeIcons.strokeRoundedArrowUp01,
                                    iconColor: primary,
                                    label: context.l10n.t('Northing'),
                                    value: _northingText,
                                    badge: context.l10n.t('N'),
                                    badgeColor: primary,
                                  ),
                                ],
                              ),
                            ),

                            const SizedBox(height: 12),

                            // Status row
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: _heading == null
                                    ? colors.errorContainer
                                    : colors.tertiaryContainer,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  HugeIcon(
                                    icon: _heading == null
                                        ? HugeIcons.strokeRoundedCompass01
                                        : HugeIcons.strokeRoundedCompass01,
                                    color: _heading == null
                                        ? colors.onErrorContainer
                                        : colors.onTertiaryContainer,
                                    size: 18,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _heading == null
                                          ? context.l10n.t(
                                              'Compass sensor unavailable on this device.',
                                            )
                                          : context.l10n.t(
                                              'Live compass · {north}',
                                              params: {
                                                'north': _northTypeLabel,
                                              },
                                            ),
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: _heading == null
                                                ? colors.onErrorContainer
                                                : colors.onTertiaryContainer,
                                            fontWeight: FontWeight.w500,
                                          ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildPermissionDenied() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            HugeIcon(
              icon: HugeIcons.strokeRoundedLocationOffline01,
              size: 48,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              context.l10n.t(
                'Location permission is required for the compass sensor on Android.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: () {
                setState(() => _checkingPermission = true);
                _checkPermissionAndStart();
              },
              child: Text(context.l10n.t('Grant Permission')),
            ),
          ],
        ),
      ),
    );
  }
}

/// Rotating outer ring with tick marks, degree numbers, and N/E/S/W letters.
/// The whole ring rotates with the heading so N points correctly.
class _CompassRingPainter extends CustomPainter {
  final double heading;
  final AppLocalizations l10n;
  final ColorScheme colors;

  const _CompassRingPainter({
    required this.heading,
    required this.l10n,
    required this.colors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final outerR = radius - 2;
    final innerR = radius * 0.58;

    // Background circle
    canvas.drawCircle(
      center,
      outerR,
      Paint()..color = colors.surfaceContainerHigh,
    );

    canvas.drawCircle(center, innerR, Paint()..color = colors.surface);

    // Rotate the ring based on heading
    canvas.save();
    canvas.translate(center.dx, center.dy);
    canvas.rotate(-heading * pi / 180);
    canvas.translate(-center.dx, -center.dy);

    final tickPaint = Paint()..strokeCap = StrokeCap.round;

    for (int i = 0; i < 360; i += 2) {
      final angleRad = (i - 90) * pi / 180;
      final isCardinal = i % 90 == 0;
      final isMajor = i % 10 == 0;
      final isMid = i % 5 == 0;

      final tickOuter = outerR - 4;
      final tickInner = isCardinal
          ? outerR - 28
          : isMajor
          ? outerR - 20
          : isMid
          ? outerR - 14
          : outerR - 10;

      tickPaint
        ..strokeWidth = isCardinal
            ? 2.5
            : isMajor
            ? 1.8
            : 1.0
        ..color = isCardinal
            ? colors.onSurface
            : colors.onSurface.withValues(alpha: isMajor ? 0.55 : 0.28);

      canvas.drawLine(
        Offset(
          center.dx + cos(angleRad) * tickInner,
          center.dy + sin(angleRad) * tickInner,
        ),
        Offset(
          center.dx + cos(angleRad) * tickOuter,
          center.dy + sin(angleRad) * tickOuter,
        ),
        tickPaint,
      );

      // Degree numbers every 30°
      if (i % 30 == 0 && !isCardinal) {
        final labelR = outerR - 38;
        final tp = TextPainter(
          text: TextSpan(
            text: '$i',
            style: TextStyle(
              color: colors.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(
          canvas,
          Offset(
            center.dx + cos(angleRad) * labelR - tp.width / 2,
            center.dy + sin(angleRad) * labelR - tp.height / 2,
          ),
        );
      }
    }

    // Cardinal letters N E S W — inside the ring near the inner circle edge
    final cardinals = {'N': 0, 'E': 90, 'S': 180, 'W': 270};
    final labelR = innerR + (outerR - innerR) * 0.5;

    cardinals.forEach((letter, deg) {
      final angleRad = (deg - 90) * pi / 180;
      final isNorth = letter == 'N';
      final tp = TextPainter(
        text: TextSpan(
          text: l10n.compassAbbreviation(letter),
          style: TextStyle(
            color: isNorth ? colors.primary : colors.onSurfaceVariant,
            fontSize: isNorth ? 22 : 18,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        Offset(
          center.dx + cos(angleRad) * labelR - tp.width / 2,
          center.dy + sin(angleRad) * labelR - tp.height / 2,
        ),
      );
    });

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CompassRingPainter old) =>
      old.heading != heading ||
      old.l10n.locale != l10n.locale ||
      old.colors != colors;
}

/// Static crosshair lines inside the inner circle.
class _CrosshairPainter extends CustomPainter {
  const _CrosshairPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final innerR = size.width / 2 * 0.58;
    final gap = 10.0;

    final paint = Paint()
      ..color = color.withValues(alpha: 0.35)
      ..strokeWidth = 1.0;

    // Horizontal line (left half)
    canvas.drawLine(
      Offset(center.dx - innerR + 8, center.dy),
      Offset(center.dx - gap, center.dy),
      paint,
    );
    // Horizontal line (right half)
    canvas.drawLine(
      Offset(center.dx + gap, center.dy),
      Offset(center.dx + innerR - 8, center.dy),
      paint,
    );
    // Vertical line (top half)
    canvas.drawLine(
      Offset(center.dx, center.dy - innerR + 8),
      Offset(center.dx, center.dy - gap),
      paint,
    );
    // Vertical line (bottom half)
    canvas.drawLine(
      Offset(center.dx, center.dy + gap),
      Offset(center.dx, center.dy + innerR - 8),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _CrosshairPainter old) => old.color != color;
}

/// Fixed red triangle at the bottom of the dial pointing up toward north.
class _NorthTrianglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFE53E3E)
      ..style = PaintingStyle.fill;

    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(0, size.height)
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class _CompassDetailRow extends StatelessWidget {
  final dynamic icon;
  final Color iconColor;
  final String label;
  final String value;
  final String? badge;
  final Color? badgeColor;

  const _CompassDetailRow({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    this.badge,
    this.badgeColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        HugeIcon(icon: icon, color: iconColor, size: 18),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: colors.onSurface,
                ),
              ),
            ],
          ),
        ),
        if (badge != null && badgeColor != null)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: badgeColor!.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              badge!,
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: badgeColor,
              ),
            ),
          ),
      ],
    );
  }
}

class _LiveStatusPill extends StatelessWidget {
  final bool isLive;
  final bool isLoading;
  const _LiveStatusPill({required this.isLive, required this.isLoading});

  @override
  Widget build(BuildContext context) {
    final label = isLoading
        ? 'Initializing GPS…'
        : isLive
        ? 'Live tracking'
        : 'Tracking paused';
    final color = isLive
        ? const Color(0xFF1B8F4B)
        : isLoading
        ? const Color(0xFF2A6FB3)
        : const Color(0xFFC65D12);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isLive && !isLoading)
            Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.only(right: 7),
              decoration: BoxDecoration(
                color: const Color(0xFF4ADE80),
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF4ADE80).withValues(alpha: 0.7),
                    blurRadius: 6,
                  ),
                ],
              ),
            )
          else if (isLoading)
            const SizedBox(
              width: 10,
              height: 10,
              child: CircularProgressIndicator(
                strokeWidth: 1.5,
                color: Colors.white,
              ),
            )
          else
            Container(
              width: 7,
              height: 7,
              margin: const EdgeInsets.only(right: 7),
              decoration: const BoxDecoration(
                color: Color(0xFFF97316),
                shape: BoxShape.circle,
              ),
            ),
          if (isLoading) const SizedBox(width: 7),
          Flexible(
            child: Text(
              context.l10n.t(label),
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.3,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CoordDisplay extends StatelessWidget {
  final String label;
  final String value;
  final ThemeData theme;
  const _CoordDisplay({
    required this.label,
    required this.value,
    required this.theme,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      children: [
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: Colors.white54,
            fontWeight: FontWeight.w500,
            letterSpacing: 2,
            fontSize: 11,
          ),
        ),
        const SizedBox(height: 4),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          transitionBuilder: (child, anim) =>
              FadeTransition(opacity: anim, child: child),
          child: Text(
            value,
            key: ValueKey(value),
            style: theme.textTheme.headlineLarge?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w500,
              letterSpacing: -0.5,
              fontSize: 38,
            ),
          ),
        ),
      ],
    );
  }
}

class _SubInfoChip extends StatelessWidget {
  final String label;
  final String value;
  const _SubInfoChip({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 10,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}

class _SubInfoDot extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Container(
        width: 3,
        height: 3,
        decoration: const BoxDecoration(
          color: Colors.white24,
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}

class _CameraFab extends StatelessWidget {
  final bool isLoading;
  final VoidCallback? onTap;
  final Color color;
  const _CameraFab({
    required this.isLoading,
    required this.onTap,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 56,
        height: 56,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: [
            BoxShadow(
              color: color.withValues(alpha: 0.4),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        alignment: Alignment.center,
        child: isLoading
            ? const Padding(
                padding: EdgeInsets.all(16),
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : const HugeIcon(
                icon: HugeIcons.strokeRoundedCamera01,
                color: Colors.white,
                size: 22,
              ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────
// Stats grid
// ─────────────────────────────────────────────────────────

class _StatsGrid extends StatelessWidget {
  final String altitude;
  final String accuracy;
  final String quality;
  final Color qualityColor;
  final String age;
  final String speed;
  final bool isStreaming;

  const _StatsGrid({
    required this.altitude,
    required this.accuracy,
    required this.quality,
    required this.qualityColor,
    required this.age,
    required this.speed,
    required this.isStreaming,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final trackingColor = isStreaming
        ? dark
              ? const Color(0xFF4ADE80)
              : const Color(0xFF1B8F4B)
        : dark
        ? const Color(0xFFFF7B72)
        : const Color(0xFFC94835);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: HugeIcons.strokeRoundedMountain,
                label: context.l10n.t('Altitude'),
                value: altitude,
                iconColor: dark
                    ? theme.colorScheme.primary
                    : const Color(0xFF0284C7),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                icon: HugeIcons.strokeRoundedLocation01,
                label: context.l10n.t('Accuracy'),
                value: accuracy,
                valueColor: qualityColor,
                iconColor: qualityColor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: HugeIcons.strokeRoundedSignal,
                label: context.l10n.t('Signal'),
                value: quality,
                valueColor: qualityColor,
                iconColor: qualityColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                icon: HugeIcons.strokeRoundedClock01,
                label: context.l10n.t('Location age'),
                value: age,
                iconColor: dark
                    ? theme.colorScheme.tertiary
                    : const Color(0xFF7C3AED),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _StatCard(
                icon: HugeIcons.strokeRoundedGps01,
                label: context.l10n.t('Tracking'),
                value: isStreaming ? 'Live' : 'Stopped',
                valueColor: trackingColor,
                iconColor: trackingColor,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _StatCard(
                icon: HugeIcons.strokeRoundedDashboardSpeed01,
                label: context.l10n.t('Speed'),
                value: speed,
                iconColor: dark
                    ? theme.colorScheme.secondary
                    : const Color(0xFF0369A1),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _StatCard extends StatelessWidget {
  final dynamic icon;
  final String label;
  final String value;
  final Color? valueColor;
  final Color iconColor;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.iconColor,
    this.valueColor,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            alignment: Alignment.center,
            child: HugeIcon(icon: icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: valueColor ?? theme.colorScheme.onSurface,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────
// Data models (unchanged from original)
// ─────────────────────────────────────────────────────────

class _GeoTaggedPhoto {
  final String imagePath;
  final DateTime capturedAt;
  final Position? position;
  final Placemark? placemark;
  final String? locationError;
  final String name;
  final String mediaType;

  const _GeoTaggedPhoto({
    required this.imagePath,
    required this.capturedAt,
    required this.position,
    required this.placemark,
    required this.locationError,
    required this.name,
    this.mediaType = 'image',
  });

  _GeoTaggedPhoto copyWith({
    String? imagePath,
    DateTime? capturedAt,
    Position? position,
    Placemark? placemark,
    String? locationError,
    String? name,
    String? mediaType,
  }) {
    return _GeoTaggedPhoto(
      imagePath: imagePath ?? this.imagePath,
      capturedAt: capturedAt ?? this.capturedAt,
      position: position ?? this.position,
      placemark: placemark ?? this.placemark,
      locationError: locationError ?? this.locationError,
      name: name ?? this.name,
      mediaType: mediaType ?? this.mediaType,
    );
  }

  Map<String, dynamic> toMap() => {
    'imagePath': imagePath,
    'capturedAt': capturedAt.toIso8601String(),
    'position': _positionToMap(position),
    'placemark': _placemarkToMap(placemark),
    'locationError': locationError,
    'name': name,
    'mediaType': mediaType,
  };

  static _GeoTaggedPhoto? fromMap(Map<String, dynamic> raw) {
    final imagePath = raw['imagePath']?.toString();
    final capturedAtRaw = raw['capturedAt']?.toString();
    final capturedAt = capturedAtRaw == null
        ? null
        : DateTime.tryParse(capturedAtRaw);
    if (imagePath == null || imagePath.isEmpty || capturedAt == null) {
      return null;
    }
    return _GeoTaggedPhoto(
      imagePath: imagePath,
      capturedAt: capturedAt,
      position: _positionFromMap(raw['position']),
      placemark: _placemarkFromMap(raw['placemark']),
      locationError: raw['locationError']?.toString(),
      name: raw['name']?.toString() ?? '',
      mediaType: raw['mediaType']?.toString().trim().isEmpty == true
          ? 'image'
          : raw['mediaType']?.toString() ?? 'image',
    );
  }
}

// ─────────────────────────────────────────────────────────
// Capture details sheet (unchanged logic, minor style tweaks)
// ─────────────────────────────────────────────────────────

class _CapturedPhotoDetailsSheet extends ConsumerWidget {
  final _GeoTaggedPhoto capture;
  final String formattedCoordinates;
  final CoordinateFormat coordinateFormat;
  final ReferenceEllipsoid referenceEllipsoid;
  final DistanceUnit distanceUnit;
  final VoidCallback? onDelete;

  const _CapturedPhotoDetailsSheet({
    required this.capture,
    required this.formattedCoordinates,
    required this.coordinateFormat,
    required this.referenceEllipsoid,
    required this.distanceUnit,
    this.onDelete,
  });

  Future<void> _shareMedia(_GeoTaggedPhoto capture) async {
    final file = XFile(capture.imagePath);
    final shareText = capture.name.trim();

    await SharePlus.instance.share(
      ShareParams(files: [file], text: shareText.isEmpty ? null : shareText),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final pos = capture.position;
    final placemarkText = context.l10n.t(_formatPlacemark(capture.placemark));
    final date = capture.capturedAt;
    final title = capture.name.isEmpty
        ? context.l10n.t('GPS media details')
        : capture.name;
    final when =
        '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')} '
        '${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}:${date.second.toString().padLeft(2, '0')}';
    final utmText = pos == null
        ? '—'
        : CoordinateConverter.deriveDisplayCoordinate(
                ll.LatLng(pos.latitude, pos.longitude),
                ref.watch(referenceEllipsoidProvider),
                ref.watch(selectedDatumProvider),
              ).utm?.toDisplayString() ??
              context.l10n.t('UTM unavailable for this latitude');
    final accuracyText = pos == null
        ? '—'
        : '${pos.accuracy.toStringAsFixed(1)} m';
    final altitudeText = pos == null
        ? '—'
        : '${pos.altitude.toStringAsFixed(1)} m';
    final speedText = pos == null ? '—' : '${pos.speed.toStringAsFixed(2)} m/s';
    final headingText = pos == null
        ? '—'
        : '${pos.heading.toStringAsFixed(1)}°';

    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: ListView(
            shrinkWrap: true,
            children: [
              Center(
                child: Container(
                  width: 44,
                  height: 4,
                  decoration: BoxDecoration(
                    color: colors.outlineVariant,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          when,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Row(
                    children: [
                      IconButton(
                        onPressed: () => _shareMedia(capture),
                        icon: const HugeIcon(
                          icon: HugeIcons.strokeRoundedShare01,
                        ),
                        color: colors.onSurfaceVariant,
                      ),
                      if (onDelete != null)
                        IconButton(
                          onPressed: () {
                            Navigator.of(context).pop();
                            onDelete!();
                          },
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedDelete02,
                          ),
                          color: Colors.red.shade600,
                        ),
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const HugeIcon(
                          icon: HugeIcons.strokeRoundedCancel01,
                        ),
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _MetaChip(
                    label: context.l10n.t(
                      capture.mediaType == 'video' ? 'Video' : 'Photo',
                    ),
                    icon: capture.mediaType == 'video'
                        ? HugeIcons.strokeRoundedVideo01
                        : HugeIcons.strokeRoundedCamera01,
                  ),
                  _MetaChip(
                    label: '${context.l10n.t('Accuracy')} $accuracyText',
                    icon: HugeIcons.strokeRoundedLocation01,
                  ),
                  _MetaChip(
                    label: '${context.l10n.t('Altitude')} $altitudeText',
                    icon: HugeIcons.strokeRoundedMountain,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: double.infinity,
                    child: capture.mediaType == 'video'
                        ? _DetailVideoPlayer(filePath: capture.imagePath)
                        : Image.file(
                            File(capture.imagePath),
                            fit: BoxFit.contain,
                            errorBuilder: (_, _, _) => Container(
                              height: 300,
                              color: colors.surfaceContainerHighest,
                              child: Center(
                                child: HugeIcon(
                                  icon: HugeIcons.strokeRoundedImage01,
                                  size: 42,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _DetailSection(
                title: context.l10n.t('Coordinates'),
                children: [
                  _DetailRow(
                    label: context.l10n.t('Lat/Lon'),
                    value: formattedCoordinates,
                  ),
                  _DetailRow(label: context.l10n.t('UTM'), value: utmText),
                ],
              ),
              const SizedBox(height: 12),
              _DetailSection(
                title: context.l10n.t('Motion'),
                children: [
                  _DetailRow(label: context.l10n.t('Speed'), value: speedText),
                  _DetailRow(
                    label: context.l10n.t('Heading'),
                    value: headingText,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _DetailSection(
                title: context.l10n.t('Reference'),
                children: [
                  _DetailRow(
                    label: context.l10n.t('Display datum'),
                    value: context.l10n.t(
                      ref.watch(selectedReferenceNameProvider),
                    ),
                  ),
                  _DetailRow(label: context.l10n.t('Captured at'), value: when),
                ],
              ),
              const SizedBox(height: 12),
              _DetailSection(
                title: context.l10n.t('Address'),
                children: [
                  _DetailRow(
                    label: context.l10n.t('Location'),
                    value: placemarkText,
                  ),
                  if (capture.locationError != null)
                    _DetailRow(
                      label: context.l10n.t('Location note'),
                      value: context.l10n.t(capture.locationError!),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────
// Reusable sub-widgets (unchanged from original)
// ─────────────────────────────────────────────────────────

class _DetailSection extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _DetailSection({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.2,
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final String label;
  final dynamic icon;
  const _MetaChip({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HugeIcon(icon: icon, size: 16, color: colors.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: colors.onSurface,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _GeoCameraCapturePage extends StatefulWidget {
  final CoordinateFormat coordinateFormat;
  final ReferenceEllipsoid referenceEllipsoid;
  final DistanceUnit distanceUnit;
  final PhotoCaptureQuality quality;
  final String initialName;

  const _GeoCameraCapturePage({
    required this.coordinateFormat,
    required this.referenceEllipsoid,
    required this.distanceUnit,
    required this.quality,
    required this.initialName,
  });

  @override
  State<_GeoCameraCapturePage> createState() => _GeoCameraCapturePageState();
}

class _GeoCameraCapturePageState extends State<_GeoCameraCapturePage> {
  CameraController? _cameraController;
  StreamSubscription<Position>? _positionSubscription;
  final TextEditingController _nameController = TextEditingController();
  bool _isInitializing = true;
  bool _isTakingPhoto = false;
  bool _isRecordingVideo = false;
  bool _videoMode = false;
  String? _setupError;
  String? _locationError;
  Position? _livePosition;
  Placemark? _livePlacemark;
  Position? _placemarkPosition;
  XFile? _capturedPhoto;
  DateTime? _capturedAt;
  Position? _capturedPosition;
  Placemark? _capturedPlacemark;
  String _capturedMediaType = 'image';

  @override
  void initState() {
    super.initState();
    _nameController.text = widget.initialName;
    Future.microtask(_initialize);
  }

  @override
  void dispose() {
    _positionSubscription?.cancel();
    _cameraController?.dispose();
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    try {
      // Check camera permission first
      var cameraStatus = await Permission.camera.status;
      if (!cameraStatus.isGranted) {
        cameraStatus = await Permission.camera.request();
        if (!mounted) return;
        if (!cameraStatus.isGranted) {
          setState(() {
            _isInitializing = false;
            _setupError = cameraStatus.isPermanentlyDenied
                ? 'camera_permanently_denied'
                : 'camera_denied';
          });
          return;
        }
      }

      final cameras = await availableCameras();
      final rearCamera = cameras.where(
        (c) => c.lensDirection == CameraLensDirection.back,
      );
      final description = rearCamera.isNotEmpty
          ? rearCamera.first
          : cameras.first;
      final controller = CameraController(
        description,
        _resolutionForQuality(widget.quality),
        enableAudio: false,
      );
      await controller.initialize();
      _cameraController = controller;
      await _startLocationTracking();
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _setupError = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isInitializing = false;
        _setupError = 'camera_generic_error';
      });
    }
  }

  Future<void> _startLocationTracking() async {
    final l10n = context.l10n;
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      _locationError = 'Location service is disabled.';
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      _locationError =
          'Location is off. Media will be saved without a GPS tag.';
      return;
    }
    if (permission == LocationPermission.deniedForever) {
      _locationError =
          'Location is off. Media will be saved without a GPS tag.';
      return;
    }
    try {
      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.bestForNavigation,
        ),
      );
      _livePosition = current;
      _livePlacemark = await _reverseGeocode(current);
      _placemarkPosition = current;
    } catch (_) {
      _locationError = 'Unable to resolve current location.';
    }
    _positionSubscription =
        Geolocator.getPositionStream(
          locationSettings: AndroidSettings(
            accuracy: LocationAccuracy.bestForNavigation,
            distanceFilter: 1,
            intervalDuration: const Duration(seconds: 2),
            foregroundNotificationConfig: ForegroundNotificationConfig(
              notificationTitle: l10n.t('TaREF GPS - Coordinates'),
              notificationText: l10n.t('Location tracking is active'),
              enableWakeLock: true,
              notificationIcon: const AndroidResource(
                name: 'ic_launcher',
                defType: 'mipmap',
              ),
            ),
          ),
        ).listen(
          (position) async {
            _livePosition = position;
            if (!mounted) return;
            setState(() {});
            final shouldRefresh =
                _placemarkPosition == null ||
                Geolocator.distanceBetween(
                      _placemarkPosition!.latitude,
                      _placemarkPosition!.longitude,
                      position.latitude,
                      position.longitude,
                    ) >
                    20;
            if (!shouldRefresh) return;
            final next = await _reverseGeocode(position);
            if (!mounted) return;
            setState(() {
              _livePlacemark = next;
              _placemarkPosition = position;
            });
          },
          onError: (_) {
            if (!mounted) return;
            setState(() => _locationError = 'Live location updates failed.');
          },
        );
  }

  Future<void> _captureMedia() async {
    final controller = _cameraController;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isTakingPhoto ||
        _isRecordingVideo) {
      return;
    }
    setState(() => _isTakingPhoto = true);
    try {
      if (_videoMode) {
        await controller.startVideoRecording();
        if (!mounted) return;
        setState(() => _isRecordingVideo = true);
      } else {
        final file = await controller.takePicture();
        if (!mounted) return;
        final captureTime = DateTime.now();
        final position = _livePosition;
        Placemark? placemark = _livePlacemark;
        if (position != null && placemark == null) {
          placemark = await _reverseGeocode(position);
        }
        if (!mounted) return;
        setState(() {
          _capturedPhoto = file;
          _capturedAt = captureTime;
          _capturedPosition = position;
          _capturedPlacemark = placemark;
          _capturedMediaType = 'image';
        });
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.t('Failed to capture photo.'))),
      );
    } finally {
      if (mounted) setState(() => _isTakingPhoto = false);
    }
  }

  Future<void> _stopVideoRecording() async {
    final controller = _cameraController;
    if (controller == null || !controller.value.isRecordingVideo) return;
    try {
      final file = await controller.stopVideoRecording();
      if (!mounted) return;
      final captureTime = DateTime.now();
      final position = _livePosition;
      Placemark? placemark = _livePlacemark;
      if (position != null && placemark == null) {
        placemark = await _reverseGeocode(position);
      }
      if (!mounted) return;
      setState(() {
        _capturedPhoto = file;
        _capturedAt = captureTime;
        _capturedPosition = position;
        _capturedPlacemark = placemark;
        _capturedMediaType = 'video';
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(context.l10n.t('Failed to stop video recording.')),
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _isRecordingVideo = false;
          _isTakingPhoto = false;
        });
      }
    }
  }

  void _retake() => setState(() {
    _capturedPhoto = null;
    _capturedAt = null;
    _capturedPosition = null;
    _capturedPlacemark = null;
    _capturedMediaType = 'image';
  });

  Future<void> _save() async {
    final capturedPhoto = _capturedPhoto;
    if (capturedPhoto == null) return;
    final shouldContinue = await _promptForPlaceName();
    if (!mounted || !shouldContinue) return;
    Navigator.of(context).pop(
      _GeoTaggedPhoto(
        imagePath: capturedPhoto.path,
        capturedAt: _capturedAt ?? DateTime.now(),
        position: _capturedPosition,
        placemark: _capturedPlacemark,
        locationError: _locationError,
        name: _nameController.text.trim(),
        mediaType: _capturedMediaType,
      ),
    );
  }

  Future<bool> _promptForPlaceName() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(context.l10n.t('Place name')),
        content: TextField(
          controller: _nameController,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: context.l10n.t('Enter place name'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(context.l10n.t('Cancel')),
          ),
          TextButton(
            onPressed: () {
              _nameController.clear();
              Navigator.of(dialogContext).pop(true);
            },
            child: Text(context.l10n.t('Skip')),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(context.l10n.t('Save')),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final previewLines = _buildOverlayLines(
      l10n: context.l10n,
      capture: _GeoTaggedPhoto(
        imagePath: _capturedPhoto?.path ?? '',
        capturedAt: _capturedAt ?? DateTime.now(),
        position: _capturedPhoto == null ? _livePosition : _capturedPosition,
        placemark: _capturedPhoto == null ? _livePlacemark : _capturedPlacemark,
        locationError: _locationError,
        name: _nameController.text.trim(),
        mediaType: _capturedPhoto == null
            ? (_videoMode ? 'video' : 'image')
            : _capturedMediaType,
      ),
      coordinateFormat: widget.coordinateFormat,
      referenceEllipsoid: widget.referenceEllipsoid,
      unit: widget.distanceUnit,
      includeLocationNote: false,
    );

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: _isInitializing
            ? const Center(child: CircularProgressIndicator())
            : _setupError != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      HugeIcon(
                        icon: _setupError == 'camera_permanently_denied'
                            ? HugeIcons.strokeRoundedCamera01
                            : HugeIcons.strokeRoundedCamera01,
                        color: Colors.white70,
                        size: 34,
                      ),
                      const SizedBox(height: 16),
                      Text(
                        context.l10n.t(
                          _setupError == 'camera_permanently_denied'
                              ? 'Camera permission is blocked'
                              : _setupError == 'camera_denied'
                              ? 'Camera permission is required'
                              : 'Failed to initialize the camera',
                        ),
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w500,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        context.l10n.t(
                          _setupError == 'camera_permanently_denied'
                              ? 'Open app settings and allow camera access to take GPS photos.'
                              : _setupError == 'camera_denied'
                              ? 'Grant camera permission to capture GPS-tagged photos and videos.'
                              : 'Something went wrong. Try again or check your device camera.',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: Colors.white60,
                          height: 1.4,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      if (_setupError == 'camera_permanently_denied')
                        ElevatedButton.icon(
                          onPressed: () async {
                            await openAppSettings();
                            if (!mounted) return;
                            setState(() {
                              _isInitializing = true;
                              _setupError = null;
                            });
                            await _initialize();
                          },
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedSettings01,
                            size: 18,
                          ),
                          label: Text(context.l10n.t('Open Settings')),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black87,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        )
                      else
                        ElevatedButton.icon(
                          onPressed: () {
                            setState(() {
                              _isInitializing = true;
                              _setupError = null;
                            });
                            _initialize();
                          },
                          icon: const HugeIcon(
                            icon: HugeIcons.strokeRoundedRefresh,
                            size: 18,
                          ),
                          label: Text(
                            context.l10n.t(
                              _setupError == 'camera_denied'
                                  ? 'Grant Permission'
                                  : 'Try Again',
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.white,
                            foregroundColor: Colors.black87,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24,
                              vertical: 12,
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: Text(
                          context.l10n.t('Close'),
                          style: const TextStyle(color: Colors.white60),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : Stack(
                fit: StackFit.expand,
                children: [
                  Positioned.fill(
                    child: _capturedPhoto == null
                        ? _buildCameraPreview()
                        : _CapturedMediaPreview(
                            filePath: _capturedPhoto!.path,
                            mediaType: _capturedMediaType,
                            name: _nameController.text.trim(),
                            lines: previewLines,
                          ),
                  ),
                  Positioned.fill(
                    child: IgnorePointer(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.black.withValues(alpha: 0.55),
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.72),
                            ],
                            stops: const [0, 0.36, 1],
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 12,
                    left: 16,
                    right: 16,
                    child: Row(
                      children: [
                        _TopIconButton(
                          icon: HugeIcons.strokeRoundedCancel01,
                          onTap: () => Navigator.of(context).pop(),
                        ),
                        Expanded(
                          child: Center(
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.42),
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.2),
                                ),
                              ),
                              child: Text(
                                context.l10n.t(
                                  _capturedPhoto == null
                                      ? 'GPS Camera'
                                      : 'Preview',
                                ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 46, height: 46),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 20,
                    right: 20,
                    bottom: 28,
                    child: _CameraBottomControls(
                      capturedPhoto: _capturedPhoto,
                      isTakingPhoto: _isTakingPhoto,
                      isRecordingVideo: _isRecordingVideo,
                      videoMode: _videoMode,
                      locationError: _locationError,
                      onTogglePhoto: _isRecordingVideo
                          ? null
                          : () => setState(() => _videoMode = false),
                      onToggleVideo: _isRecordingVideo
                          ? null
                          : () => setState(() => _videoMode = true),
                      onCapture: _isTakingPhoto
                          ? null
                          : (_videoMode
                                ? (_isRecordingVideo
                                      ? _stopVideoRecording
                                      : _captureMedia)
                                : _captureMedia),
                      onRetake: _retake,
                      onSave: _save,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _buildCameraPreview() {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return const ColoredBox(color: Colors.black);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        CameraPreview(controller),
        IgnorePointer(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 24, 20, 116),
            child: Align(
              alignment: Alignment.bottomRight,
              child: _OverlayTextBlock(
                title: _nameController.text.trim(),
                lines: _buildOverlayLines(
                  l10n: context.l10n,
                  capture: _GeoTaggedPhoto(
                    imagePath: '',
                    capturedAt: DateTime.now(),
                    position: _livePosition,
                    placemark: _livePlacemark,
                    locationError: _locationError,
                    name: _nameController.text.trim(),
                    mediaType: _videoMode ? 'video' : 'image',
                  ),
                  coordinateFormat: widget.coordinateFormat,
                  referenceEllipsoid: widget.referenceEllipsoid,
                  unit: widget.distanceUnit,
                  includeLocationNote: false,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Future<Placemark?> _reverseGeocode(Position position) async {
    try {
      final marks = await placemarkFromCoordinates(
        position.latitude,
        position.longitude,
      );
      if (marks.isEmpty) return null;
      return marks.first;
    } catch (_) {
      return null;
    }
  }

  ResolutionPreset _resolutionForQuality(PhotoCaptureQuality quality) {
    switch (quality) {
      case PhotoCaptureQuality.low:
        return ResolutionPreset.medium;
      case PhotoCaptureQuality.medium:
        return ResolutionPreset.high;
      case PhotoCaptureQuality.high:
        return ResolutionPreset.veryHigh;
    }
  }
}

// Extracted camera bottom controls widget for cleaner build method
class _CameraBottomControls extends StatelessWidget {
  final XFile? capturedPhoto;
  final bool isTakingPhoto;
  final bool isRecordingVideo;
  final bool videoMode;
  final String? locationError;
  final VoidCallback? onTogglePhoto;
  final VoidCallback? onToggleVideo;
  final VoidCallback? onCapture;
  final VoidCallback onRetake;
  final Future<void> Function() onSave;

  const _CameraBottomControls({
    required this.capturedPhoto,
    required this.isTakingPhoto,
    required this.isRecordingVideo,
    required this.videoMode,
    required this.locationError,
    required this.onTogglePhoto,
    required this.onToggleVideo,
    required this.onCapture,
    required this.onRetake,
    required this.onSave,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withValues(alpha: 0.15)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (locationError != null) ...[
            Row(
              children: [
                const HugeIcon(
                  icon: HugeIcons.strokeRoundedInformationCircle,
                  color: Colors.white70,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    context.l10n.t(locationError!),
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          if (capturedPhoto == null) ...[
            // Mode toggle
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: onTogglePhoto,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: !videoMode ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          context.l10n.t('Photo'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: !videoMode ? Colors.black87 : Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: onToggleVideo,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        decoration: BoxDecoration(
                          color: videoMode ? Colors.white : Colors.transparent,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          context.l10n.t('Video'),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: videoMode ? Colors.black87 : Colors.white,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Shutter
            Column(
              children: [
                GestureDetector(
                  onTap: onCapture,
                  child: Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                    ),
                    child: Center(
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.2),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: isTakingPhoto
                            ? const Padding(
                                padding: EdgeInsets.all(12),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                ),
                              )
                            : isRecordingVideo
                            ? Center(
                                child: Container(
                                  width: 18,
                                  height: 18,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFC94835),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              )
                            : Center(
                                child: SizedBox.square(
                                  dimension: 20,
                                  child: HugeIcon(
                                    icon: videoMode
                                        ? HugeIcons.strokeRoundedVideo01
                                        : HugeIcons.strokeRoundedCamera01,
                                    color: videoMode
                                        ? const Color(0xFFC94835)
                                        : Colors.black87,
                                    size: 20,
                                  ),
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  context.l10n.t(
                    isRecordingVideo
                        ? 'Recording… Tap to stop'
                        : videoMode
                        ? 'Tap to record video'
                        : 'Tap to capture photo',
                  ),
                  style: const TextStyle(
                    color: Colors.white70,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onRetake,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      side: const BorderSide(color: Colors.white70),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(context.l10n.t('Retake')),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onSave,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0C8A8C),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                    child: Text(context.l10n.t('Save')),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────
// Remaining helpers (unchanged from original)
// ─────────────────────────────────────────────────────────

Map<String, dynamic>? _positionToMap(Position? position) {
  if (position == null) return null;
  return {
    'latitude': position.latitude,
    'longitude': position.longitude,
    'timestamp': position.timestamp.toIso8601String(),
    'accuracy': position.accuracy,
    'altitude': position.altitude,
    'altitudeAccuracy': position.altitudeAccuracy,
    'heading': position.heading,
    'headingAccuracy': position.headingAccuracy,
    'speed': position.speed,
    'speedAccuracy': position.speedAccuracy,
    'floor': position.floor,
    'isMocked': position.isMocked,
  };
}

Position? _positionFromMap(dynamic raw) {
  if (raw is! Map) return null;
  try {
    final data = Map<String, dynamic>.from(raw);
    return Position(
      latitude: (data['latitude'] as num).toDouble(),
      longitude: (data['longitude'] as num).toDouble(),
      timestamp: DateTime.parse(data['timestamp'].toString()),
      accuracy: (data['accuracy'] as num).toDouble(),
      altitude: (data['altitude'] as num).toDouble(),
      altitudeAccuracy: (data['altitudeAccuracy'] as num).toDouble(),
      heading: (data['heading'] as num).toDouble(),
      headingAccuracy: (data['headingAccuracy'] as num).toDouble(),
      speed: (data['speed'] as num).toDouble(),
      speedAccuracy: (data['speedAccuracy'] as num).toDouble(),
      floor: (data['floor'] as num?)?.toInt(),
      isMocked: data['isMocked'] == true,
    );
  } catch (_) {
    return null;
  }
}

Map<String, dynamic>? _placemarkToMap(Placemark? placemark) {
  if (placemark == null) return null;
  return {
    'name': placemark.name,
    'street': placemark.street,
    'isoCountryCode': placemark.isoCountryCode,
    'country': placemark.country,
    'postalCode': placemark.postalCode,
    'administrativeArea': placemark.administrativeArea,
    'subAdministrativeArea': placemark.subAdministrativeArea,
    'locality': placemark.locality,
    'subLocality': placemark.subLocality,
    'thoroughfare': placemark.thoroughfare,
    'subThoroughfare': placemark.subThoroughfare,
  };
}

Placemark? _placemarkFromMap(dynamic raw) {
  if (raw is! Map) return null;
  final data = Map<String, dynamic>.from(raw);
  return Placemark(
    name: data['name']?.toString(),
    street: data['street']?.toString(),
    isoCountryCode: data['isoCountryCode']?.toString(),
    country: data['country']?.toString(),
    postalCode: data['postalCode']?.toString(),
    administrativeArea: data['administrativeArea']?.toString(),
    subAdministrativeArea: data['subAdministrativeArea']?.toString(),
    locality: data['locality']?.toString(),
    subLocality: data['subLocality']?.toString(),
    thoroughfare: data['thoroughfare']?.toString(),
    subThoroughfare: data['subThoroughfare']?.toString(),
  );
}

class _GeoPhotoCanvas extends StatelessWidget {
  final String imagePath;
  final String name;
  final String mediaType;
  final List<String> lines;
  final bool dense;

  const _GeoPhotoCanvas({
    required this.imagePath,
    required this.name,
    required this.mediaType,
    required this.lines,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        if (mediaType == 'video')
          Container(
            color: Colors.black,
            child: const Center(
              child: HugeIcon(
                icon: HugeIcons.strokeRoundedPlayCircle,
                color: Colors.white,
                size: 44,
              ),
            ),
          )
        else
          Image.file(File(imagePath), fit: BoxFit.cover),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Colors.black.withValues(alpha: 0.08),
                Colors.black.withValues(alpha: 0.28),
              ],
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            dense ? 18 : 26,
            dense ? 18 : 26,
            dense ? 16 : 20,
            dense ? 22 : 30,
          ),
          child: Align(
            alignment: Alignment.bottomRight,
            child: _OverlayTextBlock(title: name, lines: lines, dense: dense),
          ),
        ),
      ],
    );
  }
}

class _OverlayTextBlock extends StatelessWidget {
  final String title;
  final List<String> lines;
  final bool dense;

  const _OverlayTextBlock({
    required this.title,
    required this.lines,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final fontSize = dense ? 11.0 : 14.0;
    final titleSize = dense ? 14.0 : 18.0;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: dense ? 220 : 300),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (title.isNotEmpty)
            Text(
              title,
              textAlign: TextAlign.right,
              style: _overlayStyle(
                fontSize: titleSize,
                weight: FontWeight.w500,
              ),
            ),
          if (title.isNotEmpty) SizedBox(height: dense ? 8 : 12),
          for (final line in lines) ...[
            Text(
              line,
              textAlign: TextAlign.right,
              style: _overlayStyle(fontSize: fontSize),
            ),
            SizedBox(height: dense ? 4 : 8),
          ],
        ],
      ),
    );
  }
}

class _TopIconButton extends StatelessWidget {
  final dynamic icon;
  final VoidCallback onTap;
  const _TopIconButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(999),
      child: Ink(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.42),
          shape: BoxShape.circle,
        ),
        child: Center(
          child: SizedBox.square(
            dimension: 20,
            child: HugeIcon(icon: icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

class _DetailVideoPlayer extends StatefulWidget {
  final String filePath;

  const _DetailVideoPlayer({required this.filePath});

  @override
  State<_DetailVideoPlayer> createState() => _DetailVideoPlayerState();
}

class _DetailVideoPlayerState extends State<_DetailVideoPlayer> {
  VideoPlayerController? _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _initVideo();
  }

  Future<void> _initVideo() async {
    final controller = VideoPlayerController.file(File(widget.filePath));
    _controller = controller;
    await controller.initialize();
    if (!mounted) return;
    setState(() => _initialized = true);
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    final c = _controller;
    if (c == null) return;
    setState(() => c.value.isPlaying ? c.pause() : c.play());
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (!_initialized || controller == null) {
      return Container(
        height: 240,
        color: Colors.black,
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    final isPlaying = controller.value.isPlaying;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: _togglePlayPause,
          child: Container(
            color: Colors.black,
            child: Stack(
              alignment: Alignment.center,
              children: [
                AspectRatio(
                  aspectRatio: controller.value.aspectRatio,
                  child: VideoPlayer(controller),
                ),
                AnimatedOpacity(
                  opacity: isPlaying ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const HugeIcon(
                      icon: HugeIcons.strokeRoundedPlay,
                      color: Colors.white,
                      size: 36,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        VideoProgressIndicator(
          controller,
          allowScrubbing: true,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          colors: const VideoProgressColors(
            playedColor: Color(0xFF001F3F),
            bufferedColor: Color(0xFFBBDEFB),
            backgroundColor: Color(0xFFE0E0E0),
          ),
        ),
      ],
    );
  }
}

class _CapturedMediaPreview extends StatefulWidget {
  final String filePath;
  final String mediaType;
  final String name;
  final List<String> lines;

  const _CapturedMediaPreview({
    required this.filePath,
    required this.mediaType,
    required this.name,
    required this.lines,
  });

  @override
  State<_CapturedMediaPreview> createState() => _CapturedMediaPreviewState();
}

class _CapturedMediaPreviewState extends State<_CapturedMediaPreview> {
  VideoPlayerController? _videoController;
  bool _videoInitialized = false;

  @override
  void initState() {
    super.initState();
    if (widget.mediaType == 'video') _initVideo();
  }

  Future<void> _initVideo() async {
    final controller = VideoPlayerController.file(File(widget.filePath));
    _videoController = controller;
    await controller.initialize();
    if (!mounted) return;
    setState(() => _videoInitialized = true);
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  void _togglePlayPause() {
    final c = _videoController;
    if (c == null) return;
    setState(() => c.value.isPlaying ? c.pause() : c.play());
  }

  @override
  Widget build(BuildContext context) {
    if (widget.mediaType != 'video') {
      return _GeoPhotoCanvas(
        imagePath: widget.filePath,
        name: widget.name,
        mediaType: widget.mediaType,
        lines: widget.lines,
      );
    }
    final controller = _videoController;
    final isPlaying = controller?.value.isPlaying ?? false;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (_videoInitialized && controller != null)
          GestureDetector(
            onTap: _togglePlayPause,
            child: Center(
              child: AspectRatio(
                aspectRatio: controller.value.aspectRatio,
                child: VideoPlayer(controller),
              ),
            ),
          )
        else
          const ColoredBox(
            color: Colors.black,
            child: Center(
              child: CircularProgressIndicator(color: Colors.white),
            ),
          ),
        if (_videoInitialized)
          GestureDetector(
            onTap: _togglePlayPause,
            child: AnimatedOpacity(
              opacity: isPlaying ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 200),
              child: const ColoredBox(
                color: Colors.transparent,
                child: Center(
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedPlayCircle,
                    color: Colors.white,
                    size: 44,
                  ),
                ),
              ),
            ),
          ),
        if (_videoInitialized && controller != null)
          Positioned(
            left: 0,
            right: 0,
            bottom: 100,
            child: VideoProgressIndicator(
              controller,
              allowScrubbing: true,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              colors: const VideoProgressColors(
                playedColor: Colors.white,
                bufferedColor: Colors.white38,
                backgroundColor: Colors.white12,
              ),
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 20, 116),
          child: Align(
            alignment: Alignment.bottomRight,
            child: _OverlayTextBlock(title: widget.name, lines: widget.lines),
          ),
        ),
      ],
    );
  }
}

class _RecentMediaStrip extends StatelessWidget {
  final List<_GeoTaggedPhoto> media;
  final bool isLoggedIn;
  final VoidCallback onViewMore;
  final ValueChanged<_GeoTaggedPhoto> onOpenItem;
  final VoidCallback onCapture;

  const _RecentMediaStrip({
    required this.media,
    required this.onViewMore,
    required this.onOpenItem,
    required this.isLoggedIn,
    required this.onCapture,
  });

  @override
  Widget build(BuildContext context) {
    final visibleItems = media.take(3).toList();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              context.l10n.t('Recent media'),
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            TextButton(
              onPressed: onViewMore,
              child: Text(context.l10n.t('View more')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (visibleItems.isEmpty)
          InkWell(
            onTap: isLoggedIn ? onViewMore : onCapture,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
              decoration: BoxDecoration(
                color: theme.colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  HugeIcon(
                    icon: isLoggedIn
                        ? HugeIcons.strokeRoundedAlbum02
                        : HugeIcons.strokeRoundedCamera01,
                    color: theme.colorScheme.onSurfaceVariant,
                    size: 28,
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        context.l10n.t(
                          isLoggedIn
                              ? 'No local media yet'
                              : 'No photos captured yet',
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w500,
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        context.l10n.t(
                          isLoggedIn
                              ? 'Tap to view cloud media'
                              : 'Tap to capture your first photo',
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowRight01,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                ],
              ),
            ),
          )
        else
          SizedBox(
            height: 118,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: visibleItems.length,
              separatorBuilder: (_, _) => const SizedBox(width: 10),
              itemBuilder: (context, index) {
                final capture = visibleItems[index];
                return InkWell(
                  onTap: () => onOpenItem(capture),
                  borderRadius: BorderRadius.circular(14),
                  child: Ink(
                    width: 150,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.surface,
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.06),
                          blurRadius: 10,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          _GeoPhotoCanvas(
                            imagePath: capture.imagePath,
                            name: capture.name,
                            mediaType: capture.mediaType,
                            lines: const [],
                            dense: true,
                          ),
                          Positioned(
                            left: 8,
                            right: 8,
                            bottom: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.42),
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                context.l10n.t(
                                  capture.mediaType == 'video'
                                      ? 'Video'
                                      : 'Photo',
                                ),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  const _DetailRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: Colors.black54,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────
// Pure utility functions (unchanged)
// ─────────────────────────────────────────────────────────

List<String> _buildOverlayLines({
  required AppLocalizations l10n,
  required _GeoTaggedPhoto capture,
  required CoordinateFormat coordinateFormat,
  required ReferenceEllipsoid referenceEllipsoid,
  required DistanceUnit unit,
  bool includeLocationNote = true,
}) {
  final placemark = capture.placemark;
  final position = capture.position;
  final street = PlacemarkDisplay.street(placemark);
  final area = PlacemarkDisplay.placeWithCountry(placemark);

  final lines = <String>[
    _formatCaptureDateTime(capture.capturedAt),
    if (street.isNotEmpty) street,
    if (area.isNotEmpty) area,
    if (position != null)
      CoordinateFormatter.format(
        position.latitude,
        position.longitude,
        coordinateFormat,
      ),
    if (position != null) _formatOverlayDistance(position.accuracy, unit),
  ];

  if (includeLocationNote && capture.locationError != null) {
    lines.add(l10n.t(capture.locationError!));
  }

  return lines.isEmpty ? [l10n.t('Waiting for GPS details')] : lines;
}

String _formatOverlayDistance(double meters, DistanceUnit unit) {
  if (unit == DistanceUnit.feet) {
    return '${(meters * 3.28084).toStringAsFixed(1)} ft';
  }
  return '${meters.toStringAsFixed(1)} m';
}

String _formatCaptureDateTime(DateTime value) {
  final day = value.day.toString().padLeft(2, '0');
  final month = value.month.toString().padLeft(2, '0');
  final hh = value.hour.toString().padLeft(2, '0');
  final mm = value.minute.toString().padLeft(2, '0');
  return '$day/$month/${value.year} $hh:$mm';
}

TextStyle _overlayStyle({
  required double fontSize,
  FontWeight weight = FontWeight.w500,
}) {
  return TextStyle(
    color: Colors.white,
    fontSize: fontSize,
    fontWeight: weight,
    height: 1.22,
    shadows: const [
      Shadow(color: Colors.black87, blurRadius: 8, offset: Offset(0, 2)),
    ],
  );
}

String _formatPlacemark(Placemark? placemark) {
  final address = PlacemarkDisplay.address(placemark);
  return address.isEmpty ? 'Address unavailable' : address;
}
