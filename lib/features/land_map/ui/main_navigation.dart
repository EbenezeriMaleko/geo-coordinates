import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:hive/hive.dart';
import 'package:latlong2/latlong.dart';
import 'package:uuid/uuid.dart';

import 'land_map_page.dart';
import 'my_location_page.dart';
import 'saved_locations_page.dart';
import 'profile_page.dart';
import '../services/land_sync_service.dart';
import '../services/app_review_service.dart';
import '../services/survey_sync_service.dart';
import '../services/media_upload_queue.dart';
import '../services/coordinate_converter.dart';
import '../models/geodetic_datum.dart';
import '../models/reference_ellipsoid.dart';
import 'settings_page.dart';
import '../state/land_map_notifier.dart';
import '../state/settings_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../workspaces/workspace_context.dart';
import '../../workspaces/workspace_provider.dart';
import '../../auth/providers/auth_provider.dart';
import '../../notifications/services/push_notification_service.dart';
import 'package:hugeicons/hugeicons.dart';

enum _StartupLocationIssue { serviceOff, permissionDenied, permissionForever }

// ─── Main navigation ──────────────────────────────────────────────────────────

class MainNavigation extends ConsumerStatefulWidget {
  const MainNavigation({super.key});

  @override
  ConsumerState<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends ConsumerState<MainNavigation> {
  int _currentIndex = 0;
  Timer? _syncTimer;
  bool _syncInProgress = false;
  bool _startupPermissionRequestInProgress = false;
  final SavedLocationsToolbarController _savedLocationsToolbarController =
      SavedLocationsToolbarController();

  static const double _bottomNavHeight = 70;
  static const Color _selectedColor = Color(0xFF001F3F);
  static const Duration _syncInterval = Duration(seconds: 60);

  bool get _recordWorkspaceAllowed {
    final session = ref.read(authSessionProvider);
    return canUseRecordWorkspace(
      session.user?.role,
      ref.read(workspaceProvider).activeCompanyId,
    );
  }

  @override
  void initState() {
    super.initState();
    _savedLocationsToolbarController.addListener(_onSavedToolbarChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        PushNotificationService.instance.syncSession(
          ProviderScope.containerOf(
            context,
            listen: false,
          ).read(authSessionProvider),
        ),
      );
      unawaited(PushNotificationService.instance.handleInitialMessage());
      unawaited(_requestStartupNotifications());
      unawaited(_requestStartupLocationPermission());
      _runBackgroundSync();
      _syncTimer = Timer.periodic(_syncInterval, (_) => _runBackgroundSync());
    });
  }

  Future<void> _requestStartupNotifications() async {
    await Future<void>.delayed(const Duration(seconds: 8));
    if (!mounted) return;
    await PushNotificationService.instance.requestOnceAfterStartup(
      ref.read(authSessionProvider),
    );
  }

  Future<void> _requestStartupLocationPermission() async {
    if (!_recordWorkspaceAllowed) return;
    if (_startupPermissionRequestInProgress) return;
    _startupPermissionRequestInProgress = true;
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!mounted) return;
      if (!serviceEnabled) {
        await _showStartupLocationFallbackDialog(
          _StartupLocationIssue.serviceOff,
        );
        return;
      }

      final permission = await Geolocator.checkPermission();
      if (!mounted) return;

      if (permission == LocationPermission.deniedForever) {
        await _showStartupLocationFallbackDialog(
          _StartupLocationIssue.permissionForever,
        );
        return;
      }

      if (permission != LocationPermission.denied) return;

      final result = await Geolocator.requestPermission();
      if (!mounted) return;

      if (result == LocationPermission.denied) {
        await _showStartupLocationFallbackDialog(
          _StartupLocationIssue.permissionDenied,
        );
        return;
      }

      if (result == LocationPermission.deniedForever) {
        await _showStartupLocationFallbackDialog(
          _StartupLocationIssue.permissionForever,
        );
        return;
      }

      if (result == LocationPermission.whileInUse ||
          result == LocationPermission.always) {
        final container = ProviderScope.containerOf(context, listen: false);
        await container.read(landMapProvider.notifier).refreshLocation();
      }
    } finally {
      _startupPermissionRequestInProgress = false;
    }
  }

  Future<void> _showStartupLocationFallbackDialog(
    _StartupLocationIssue issue,
  ) async {
    if (!mounted) return;

    final isService = issue == _StartupLocationIssue.serviceOff;
    final isForever = issue == _StartupLocationIssue.permissionForever;
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final headline = l10n.t(
      isService
          ? 'Location is turned off'
          : isForever
          ? 'Location access is blocked'
          : 'Location access is off',
    );
    final body = l10n.t(
      isService
          ? 'TaREF GPS needs Location Services for live coordinates, GPS point capture, navigation, distance tracking, and media geotagging. You can use the app without live GPS features.'
          : isForever
          ? 'Location access is blocked for TaREF GPS. Enable it in Settings to use live coordinates, GPS point capture, navigation, distance tracking, and media geotagging. You can use the app without live GPS features.'
          : 'TaREF GPS uses location for live coordinates, GPS point capture, navigation, distance tracking, and media geotagging. You can use the app without live GPS features.',
    );
    final primaryLabel = l10n.t(
      isService
          ? 'Turn On Location'
          : isForever
          ? 'Open Settings'
          : 'Grant Permission',
    );
    final icon = isService
        ? Icons.location_off_rounded
        : isForever
        ? Icons.lock_outline_rounded
        : Icons.location_disabled_rounded;

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        elevation: 0,
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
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
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, size: 36, color: primary),
              ),
              const SizedBox(height: 20),
              Text(
                headline,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w500,
                  fontSize: 20,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                body,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.black54,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () async {
                    Navigator.of(dialogContext).pop();
                    if (isService) {
                      await Geolocator.openLocationSettings();
                      return;
                    }
                    if (isForever) {
                      await Geolocator.openAppSettings();
                      return;
                    }
                    final result = await Geolocator.requestPermission();
                    if (!mounted) return;
                    if (result == LocationPermission.whileInUse ||
                        result == LocationPermission.always) {
                      final container = ProviderScope.containerOf(
                        context,
                        listen: false,
                      );
                      await container
                          .read(landMapProvider.notifier)
                          .refreshLocation();
                    }
                  },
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
                    primaryLabel,
                    style: const TextStyle(
                      fontWeight: FontWeight.w500,
                      fontSize: 15,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    foregroundColor: Colors.black54,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    l10n.t('Maybe Later'),
                    style: TextStyle(fontWeight: FontWeight.w500),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _savedLocationsToolbarController.removeListener(_onSavedToolbarChanged);
    _savedLocationsToolbarController.dispose();
    _syncTimer?.cancel();
    super.dispose();
  }

  void _onSavedToolbarChanged() {
    if (!mounted || _currentIndex != 2) return;
    setState(() {});
  }

  Future<void> _runBackgroundSync() async {
    if (_syncInProgress || !mounted || !_recordWorkspaceAllowed) return;

    _syncInProgress = true;
    try {
      final service = LandSyncService(Hive.box('landbox'));
      await service.syncPendingLands(limit: 10);
    } finally {
      // Survey answers are anonymous and should retry even when land sync
      // cannot run (for example, when the user is signed out).
      try {
        await SurveySyncService(Hive.box('landbox')).syncPending();
      } finally {
        try {
          final session = ref.read(authSessionProvider);
          final userId = session.user?.id.toString() ?? '';
          if (session.isLoggedIn && session.isVerified && userId.isNotEmpty) {
            final queue = MediaUploadQueue(Hive.box('landbox'));
            await MediaUploadSyncService(
              queue,
            ).syncPending(token: session.token, userId: userId);
          }
        } finally {
          _syncInProgress = false;
        }
      }
    }
  }

  void _navigateToPage(int index) {
    if (index <= 2 && !_recordWorkspaceAllowed) return;
    setState(() {
      _currentIndex = index;
    });
  }

  Future<void> _refreshMyLocation() async {
    final container = ProviderScope.containerOf(context, listen: false);
    final err = await container
        .read(landMapProvider.notifier)
        .refreshLocation();
    if (!mounted) return;
    if (err != null) {
      AppFeedback.error(context, err);
      return;
    }
    AppFeedback.success(context, context.l10n.t('Location refreshed'));
  }

  Future<void> _copyText(String text, String label) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    AppFeedback.success(context, context.l10n.copied(label));
  }

  Future<void> _handleMyLocationMenu(MyLocationAction action) async {
    final container = ProviderScope.containerOf(context, listen: false);
    final current = container.read(landMapProvider).current;
    switch (action) {
      case MyLocationAction.savePoint:
        if (!_recordWorkspaceAllowed) return;
        if (current == null) {
          if (!mounted) return;
          AppFeedback.warning(
            context,
            context.l10n.t('Location not available yet'),
          );
          return;
        }
        final customName = await _promptForLocationName();
        if (!mounted) return;
        if (customName == null) return;
        final id = const Uuid().v4();
        final box = Hive.box('landbox');
        final now = DateTime.now().toIso8601String();
        final ellipsoid = container.read(referenceEllipsoidProvider);
        final name = customName.trim().isEmpty
            ? context.l10n.t('My location {date}', params: {'date': now})
            : customName.trim();
        await box.put(
          id,
          WorkspaceContext.stampRecord({
            'id': id,
            'entityType': 'point',
            'type': 'point',
            'name': name,
            'referenceEllipsoid': ellipsoid.name,
            'labels': ['1'],
            'points': [
              {
                'order': 0,
                'lat': current.latitude,
                'lng': current.longitude,
                'label': '1',
              },
            ],
            'syncStatus': 'pending',
            'createdAt': now,
            'updatedAt': now,
          }),
        );
        if (!mounted) return;
        AppFeedback.success(context, context.l10n.t('Location saved'));
        unawaited(AppReviewService(box).recordSuccessfulSave());
        await _runBackgroundSync();
        return;

      case MyLocationAction.copyBoth:
        if (current == null) return;
        final ellipsoid = container.read(referenceEllipsoidProvider);
        await _copyText(
          _buildMyLocationPayload(
            current: current,
            accuracy: container.read(landMapProvider).accuracyMeters,
            referenceEllipsoid: ellipsoid,
            datum: container.read(selectedDatumProvider),
          ),
          context.l10n.t('Coordinates'),
        );
        return;
      case MyLocationAction.share:
        if (current == null) return;
        final ellipsoid = container.read(referenceEllipsoidProvider);
        final accuracy = container.read(landMapProvider).accuracyMeters;
        final details = _buildMyLocationPayload(
          current: current,
          accuracy: accuracy,
          referenceEllipsoid: ellipsoid,
          datum: container.read(selectedDatumProvider),
        );
        final mapUrl = Uri.https('www.google.com', '/maps/search/', {
          'api': '1',
          'query':
              '${current.latitude.toStringAsFixed(8)},${current.longitude.toStringAsFixed(8)}',
        });
        await SharePlus.instance.share(
          ShareParams(
            text:
                '${details.trimRight()}\n\n${context.l10n.t('View on map')}: $mapUrl',
          ),
        );
        return;
    }
  }

  Future<String?> _promptForLocationName() async {
    final controller = TextEditingController();
    final result = await showDialog<String?>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(dialogContext.l10n.t('Save location')),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            hintText: dialogContext.l10n.t('Enter location name (optional)'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: Text(dialogContext.l10n.t('Cancel')),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(dialogContext, controller.text.trim()),
            child: Text(dialogContext.l10n.t('Save')),
          ),
        ],
      ),
    );
    return result;
  }

  String _buildMyLocationPayload({
    required LatLng current,
    required double? accuracy,
    required ReferenceEllipsoid referenceEllipsoid,
    GeodeticDatum? datum,
  }) {
    final l10n = context.l10n;
    final utm = CoordinateConverter.deriveDisplayCoordinate(
      current,
      referenceEllipsoid,
      datum,
    ).utm;
    final buffer = StringBuffer()
      ..writeln(l10n.t('My current location'))
      ..writeln(
        '${l10n.t('Lat/Long')}: ${current.latitude.toStringAsFixed(6)}, ${current.longitude.toStringAsFixed(6)}',
      )
      ..writeln(
        '${l10n.t('E/N')}: ${utm?.easting.toStringAsFixed(2) ?? '—'}, ${utm?.northing.toStringAsFixed(2) ?? '—'}',
      )
      ..writeln(
        '${l10n.t('UTM Zone')}: ${utm?.zone ?? '—'} ${datum?.displayName ?? referenceEllipsoid.displayName}',
      )
      ..writeln(
        '${l10n.t('Accuracy')}: ${accuracy == null ? '—' : '${accuracy.toStringAsFixed(1)} m'}',
      );
    return buffer.toString();
  }

  List<Widget>? _buildAppBarActions() {
    if (_currentIndex == 0) {
      return null;
    }

    if (_currentIndex == 2) {
      final canActOnSelection = _savedLocationsToolbarController.hasSelection;
      final isSelectionMode = _savedLocationsToolbarController.isSelectionMode;

      if (isSelectionMode) {
        return [
          IconButton(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedFolder01,
              color: Colors.black87,
            ),
            tooltip: context.l10n.t('Set group'),
            onPressed: canActOnSelection
                ? () => _savedLocationsToolbarController.dispatch(
                    SavedLocationsToolbarAction.setGroup,
                  )
                : null,
          ),
          IconButton(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedShare01,
              color: Colors.black87,
            ),
            tooltip: context.l10n.t('Share selected'),
            onPressed: canActOnSelection
                ? () => _savedLocationsToolbarController.dispatch(
                    SavedLocationsToolbarAction.share,
                  )
                : null,
          ),
          IconButton(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedTrash,
              color: Colors.black87,
            ),
            tooltip: context.l10n.t('Delete selected'),
            onPressed: canActOnSelection
                ? () => _savedLocationsToolbarController.dispatch(
                    SavedLocationsToolbarAction.delete,
                  )
                : null,
          ),
          IconButton(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedMultiplicationSign,
              color: Colors.black87,
            ),
            tooltip: context.l10n.t('Exit selection'),
            onPressed: () => _savedLocationsToolbarController.dispatch(
              SavedLocationsToolbarAction.exitSelection,
            ),
          ),
        ];
      }

      return [
        IconButton(
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedMore,
            color: Colors.black87,
          ),
          tooltip: context.l10n.t('More'),
          onPressed: () => _savedLocationsToolbarController.dispatch(
            SavedLocationsToolbarAction.menu,
          ),
        ),
      ];
    }

    return null;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(authSessionProvider, (previous, next) {
      unawaited(PushNotificationService.instance.syncSession(next));
      if (next.isVerified && previous?.isVerified != true) {
        unawaited(_requestStartupNotifications());
      }
    });
    final l10n = context.l10n;
    final session = ref.watch(authSessionProvider);
    final workspace = ref.watch(workspaceProvider);
    final companyWorkspace = workspace.activeCompanyId != null;
    final recordWorkspaceAllowed = canUseRecordWorkspace(
      session.user?.role,
      workspace.activeCompanyId,
    );
    final visibleIndex = !recordWorkspaceAllowed && _currentIndex <= 2
        ? 3
        : _currentIndex;
    final scheme = Theme.of(context).colorScheme;
    final selectedColor = Theme.of(context).brightness == Brightness.dark
        ? scheme.primary
        : companyWorkspace
        ? const Color(0xFF001F3F)
        : _selectedColor;
    final unselectedColor = scheme.onSurfaceVariant;
    final bottomInset =
        _bottomNavHeight + 12 + MediaQuery.of(context).padding.bottom;
    final pages = [
      LandMapPage(bottomInset: bottomInset, isActive: _currentIndex == 0),
      MyLocationPage(
        isTabActive: visibleIndex == 1,
        onRefresh: _refreshMyLocation,
        onMenuAction: _handleMyLocationMenu,
      ),
      SafeArea(
        bottom: false,
        child: SavedLocationsPage(
          isActive: visibleIndex == 2,
          toolbarController: _savedLocationsToolbarController,
          onOpenMapRequested: () => _navigateToPage(0),
          onToolbarStateChanged: () {
            if (mounted && visibleIndex == 2) {
              setState(() {});
            }
          },
          showEmbeddedToolbar: true,
        ),
      ),
      const SafeArea(bottom: false, child: ProfilePage()),
      const SettingsPage(),
    ];

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: visibleIndex == 4
          ? AppBar(
              automaticallyImplyLeading: false,
              title: Text(
                visibleIndex == 2
                    ? companyWorkspace
                          ? 'Company library'
                          : 'My library'
                    : companyWorkspace
                    ? 'Company settings'
                    : 'Settings',
                style: TextStyle(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w500,
                  fontSize: 18,
                ),
              ),
              actions: _buildAppBarActions(),
              backgroundColor: scheme.surface,
              elevation: 0,
            )
          : null,
      body: IndexedStack(index: visibleIndex, children: pages),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            height: _bottomNavHeight + MediaQuery.of(context).padding.bottom,
            padding: EdgeInsets.only(
              left: 12,
              right: 12,
              top: 6,
              bottom: 6 + MediaQuery.of(context).padding.bottom,
            ),
            color: scheme.surface,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                if (recordWorkspaceAllowed) ...[
                  _BottomNavItem(
                    label: l10n.t('Map'),
                    semanticLabel: l10n.t('Map'),
                    icon: HugeIcons.strokeRoundedGlobe02,
                    isSelected: visibleIndex == 0,
                    selectedColor: selectedColor,
                    unselectedColor: unselectedColor,
                    onTap: () => _navigateToPage(0),
                  ),
                  _BottomNavItem(
                    label: l10n.t('Location'),
                    semanticLabel: l10n.t('My location'),
                    icon: HugeIcons.strokeRoundedLocation01,
                    isSelected: visibleIndex == 1,
                    selectedColor: selectedColor,
                    unselectedColor: unselectedColor,
                    onTap: () => _navigateToPage(1),
                  ),
                  _BottomNavItem(
                    label: l10n.t('Library'),
                    semanticLabel: l10n.t('My library'),
                    icon: HugeIcons.strokeRoundedLibrary,
                    isSelected: visibleIndex == 2,
                    selectedColor: selectedColor,
                    unselectedColor: unselectedColor,
                    onTap: () => _navigateToPage(2),
                  ),
                ],
                _BottomNavItem(
                  label: l10n.t('Profile'),
                  semanticLabel: l10n.t('Profile'),
                  icon: HugeIcons.strokeRoundedUser,
                  isSelected: visibleIndex == 3,
                  selectedColor: selectedColor,
                  unselectedColor: unselectedColor,
                  onTap: () => _navigateToPage(3),
                ),
                _BottomNavItem(
                  label: l10n.t('Settings'),
                  semanticLabel: l10n.t('Settings'),
                  icon: HugeIcons.strokeRoundedSettings02,
                  isSelected: visibleIndex == 4,
                  selectedColor: selectedColor,
                  unselectedColor: unselectedColor,
                  onTap: () => _navigateToPage(4),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomNavItem extends StatelessWidget {
  final String label;
  final String semanticLabel;
  final List<List<dynamic>> icon;
  final bool isSelected;
  final Color selectedColor;
  final Color unselectedColor;
  final VoidCallback onTap;

  const _BottomNavItem({
    required this.label,
    required this.semanticLabel,
    required this.icon,
    required this.isSelected,
    required this.selectedColor,
    required this.unselectedColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Semantics(
        label: semanticLabel,
        button: true,
        selected: isSelected,
        onTap: onTap,
        child: ExcludeSemantics(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                TweenAnimationBuilder<Color?>(
                  duration: const Duration(milliseconds: 180),
                  tween: ColorTween(
                    end: isSelected ? selectedColor : unselectedColor,
                  ),
                  builder: (context, color, _) => AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? selectedColor.withValues(alpha: 0.12)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: HugeIcon(
                      icon: icon,
                      size: 20,
                      color: color ?? unselectedColor,
                    ),
                  ),
                ),

                const SizedBox(height: 3),
                AnimatedDefaultTextStyle(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  style: TextStyle(
                    color: isSelected ? selectedColor : unselectedColor,
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.w500 : FontWeight.w500,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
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
