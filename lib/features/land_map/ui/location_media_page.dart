import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:video_player/video_player.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:share_plus/share_plus.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:hive/hive.dart';
import 'dart:io';

import '../../auth/providers/auth_provider.dart';
import '../../auth/ui/login_page.dart';
import '../models/coordinate_format.dart';
import '../models/location_media_models.dart';
import '../models/reference_ellipsoid.dart';
import '../models/geodetic_datum.dart';
import '../services/location_media_service.dart';
import '../services/media_upload_queue.dart';
import '../services/coordinate_converter.dart';
import '../state/settings_provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_layout.dart';
import '../../widget/settings_sheet.dart';

class LocationMediaPage extends ConsumerStatefulWidget {
  final String? initialType;

  const LocationMediaPage({super.key, this.initialType});

  @override
  ConsumerState<LocationMediaPage> createState() => _LocationMediaPageState();
}

class _LocationMediaPageState extends ConsumerState<LocationMediaPage> {
  final LocationMediaService _service = LocationMediaService();
  final List<LocationMediaItem> _items = <LocationMediaItem>[];
  List<MediaUploadTask> _uploads = const [];
  bool _isLoading = true;
  String? _errorMessage;
  String? _filterType;
  String? _filterLocationId;
  List<LocationMediaLocationSummary> _locationOptions = const [];
  bool _showDeleteToast = false;

  @override
  void initState() {
    super.initState();
    _filterType = widget.initialType;
    Future.microtask(_loadMedia);
  }

  Future<void> _loadMedia() async {
    final session = ref.read(authSessionProvider);
    if (!session.isLoggedIn || !session.isVerified) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'not_logged_in';
      });
      return;
    }

    if (!mounted) return;
    final userId = session.user?.id.toString() ?? '';
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _uploads = userId.isEmpty
          ? const []
          : MediaUploadQueue(Hive.box('landbox')).forUser(userId);
    });

    try {
      final result = await _service.listMedia(
        session.token,
        type: _filterType,
        locationId: _filterLocationId,
        perPage: 48,
      );
      if (!mounted) return;
      setState(() {
        _items
          ..clear()
          ..addAll(result.items);
        _locationOptions = result.locations;
        _isLoading = false;
        if (_showDeleteToast) {
          _showDeleteToast = false;
          AppFeedback.success(context, context.l10n.t('Media deleted.'));
        }
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = error.toString();
      });
    }
  }

  void _setFilter(String? filter) {
    if (_filterType == filter) return;
    setState(() => _filterType = filter);
    _loadMedia();
  }

  void _setLocationFilter(String? locationId) {
    if (_filterLocationId == locationId) return;
    setState(() => _filterLocationId = locationId);
    _loadMedia();
  }

  Future<void> _retryUpload(MediaUploadTask task) async {
    final session = ref.read(authSessionProvider);
    final userId = session.user?.id.toString() ?? '';
    if (!session.isLoggedIn || !session.isVerified || userId.isEmpty) return;
    final queue = MediaUploadQueue(Hive.box('landbox'));
    await queue.retry(task.id);
    if (mounted) setState(() => _uploads = queue.forUser(userId));
    final upload = MediaUploadSyncService(queue).syncTask(
      id: task.id,
      token: session.token,
      userId: userId,
      onProgress: (progress) {
        if (!mounted) return;
        setState(() {
          _uploads = _uploads
              .map(
                (item) => item.id == task.id
                    ? item.copyWith(
                        status: MediaUploadStatus.uploading,
                        progress: progress,
                      )
                    : item,
              )
              .toList();
        });
      },
    );
    if (mounted) {
      setState(() {
        _uploads = _uploads
            .map(
              (item) => item.id == task.id
                  ? item.copyWith(status: MediaUploadStatus.uploading)
                  : item,
            )
            .toList();
      });
    }
    final uploaded = await upload;
    if (!mounted) return;
    setState(() => _uploads = queue.forUser(userId));
    if (uploaded) {
      AppFeedback.success(context, context.l10n.t('Media uploaded.'));
      await _loadMedia();
    }
  }

  Future<void> _cancelUpload(MediaUploadTask task) async {
    final session = ref.read(authSessionProvider);
    final userId = session.user?.id.toString() ?? '';
    final queue = MediaUploadQueue(Hive.box('landbox'));
    if (task.status == MediaUploadStatus.uploading) {
      final active = MediaUploadSyncService.cancelTask(task.id);
      if (active) {
        for (var attempt = 0; attempt < 20; attempt++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          if (!queue.tasks.any((item) => item.id == task.id)) break;
        }
      } else {
        await queue.recoverInterrupted(userId);
        await queue.remove(task.id);
      }
      if (mounted) setState(() => _uploads = queue.forUser(userId));
      return;
    }
    await queue.remove(task.id);
    if (mounted) setState(() => _uploads = queue.forUser(userId));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        foregroundColor: theme.colorScheme.onSurface,
        iconTheme: IconThemeData(color: theme.colorScheme.onSurface),
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          color: theme.colorScheme.onSurface,
        ),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: Text(l10n.t('Location media')),
        actions: [
          IconButton(
            onPressed: _loadMedia,
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedRefresh,
              size: 20,
            ),
            tooltip: l10n.t('Refresh'),
          ),
        ],
        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const HugeIcon(icon: HugeIcons.strokeRoundedArrowLeft01),
          tooltip: l10n.t('Back'),
        ),
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _loadMedia,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ChoiceChip(
                    label: Text(l10n.t('All')),
                    selected: _filterType == null,
                    onSelected: (_) => _setFilter(null),
                  ),
                  ChoiceChip(
                    label: Text(l10n.t('Images')),
                    selected: _filterType == 'image',
                    onSelected: (_) => _setFilter('image'),
                  ),
                  ChoiceChip(
                    label: Text(l10n.t('Videos')),
                    selected: _filterType == 'video',
                    onSelected: (_) => _setFilter('video'),
                  ),
                ],
              ),
              if (_locationOptions.isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surface,
                    borderRadius: BorderRadius.circular(AppRadii.large),
                    border: Border.all(color: theme.colorScheme.outline),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String?>(
                      value: _filterLocationId,
                      isExpanded: true,
                      icon: const HugeIcon(
                        icon: HugeIcons.strokeRoundedArrowDown01,
                        size: 18,
                      ),
                      items: [
                        DropdownMenuItem<String?>(
                          value: null,
                          child: Text(l10n.t('All locations')),
                        ),
                        for (final location in _locationOptions)
                          DropdownMenuItem<String?>(
                            value: location.id,
                            child: Text(
                              (location.place?.trim().isNotEmpty ?? false)
                                  ? location.place!.trim()
                                  : location.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: _setLocationFilter,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              if (_uploads.isNotEmpty) ...[
                AppSectionHeader(
                  title: l10n.t('Pending uploads'),
                  subtitle: l10n.t(
                    'Uploads retry automatically while you are signed in.',
                  ),
                ),
                for (final task in _uploads)
                  _UploadTaskCard(
                    task: task,
                    onRetry: () => _retryUpload(task),
                    onCancel: () => _cancelUpload(task),
                  ),
                const SizedBox(height: 8),
              ],
              if (_isLoading)
                const AppLoadingState(label: 'Loading uploaded media')
              else if (_errorMessage != null)
                _errorMessage == 'not_logged_in'
                    ? AppEmptyState(
                        icon: HugeIcons.strokeRoundedCloud,
                        title: l10n.t('Sign in to view uploaded media'),
                        message: l10n.t(
                          'Your cloud media will appear here once you sign in with a verified account.',
                        ),
                        actionLabel: l10n.t('Sign In'),
                        onAction: () async {
                          final result = await Navigator.of(context).push<bool>(
                            MaterialPageRoute<bool>(
                              builder: (_) =>
                                  const LoginPage(returnToPreviousPage: true),
                            ),
                          );
                          if (result == true && mounted) _loadMedia();
                        },
                      )
                    : AppEmptyState(
                        icon: HugeIcons.strokeRoundedAlertCircle,
                        title: l10n.t('Media could not be loaded'),
                        message: _errorMessage!,
                        actionLabel: l10n.t('Retry'),
                        onAction: _loadMedia,
                      )
              else if (_items.isEmpty)
                AppEmptyState(
                  icon: HugeIcons.strokeRoundedImage01,
                  title: l10n.t('No uploaded media found yet.'),
                  message: l10n.t(
                    'Photos and videos uploaded from saved locations will appear here.',
                  ),
                )
              else
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 220,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    childAspectRatio: 0.78,
                  ),
                  itemCount: _items.length,
                  itemBuilder: (context, index) {
                    final item = _items[index];
                    return _MediaCard(
                      item: item,
                      onTap: () async {
                        final deleted = await Navigator.of(context).push<bool>(
                          MaterialPageRoute<bool>(
                            builder: (_) => LocationMediaViewerPage(item: item),
                          ),
                        );
                        if (deleted == true && mounted) {
                          _showDeleteToast = true;
                          await _loadMedia();
                        }
                      },
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MediaCard extends StatelessWidget {
  final LocationMediaItem item;
  final VoidCallback onTap;

  const _MediaCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadii.large),
      child: Ink(
        decoration: BoxDecoration(
          color: theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(AppRadii.large),
          border: Border.all(color: theme.colorScheme.outline),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(AppRadii.large),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    item.isVideo
                        ? Container(
                            color: Colors.black87,
                            child: const Center(
                              child: HugeIcon(
                                icon: HugeIcons.strokeRoundedPlayCircle,
                                color: Colors.white,
                                size: 44,
                              ),
                            ),
                          )
                        : Image.network(
                            item.resolvedUrl,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) =>
                                const _MediaPlaceholder(
                                  icon: HugeIcons.strokeRoundedImageNotFound01,
                                ),
                          ),
                    Positioned(
                      left: 10,
                      top: 10,
                      child: _TypeBadge(
                        label: item.type.isEmpty
                            ? context.l10n.t('Media')
                            : item.isVideo
                            ? context.l10n.t('Video')
                            : context.l10n.t('Photo'),
                      ),
                    ),
                    if (_cloudPlaceText(item) != '—')
                      Positioned(
                        left: 10,
                        right: 10,
                        bottom: 10,
                        child: _MediaLocationOverlay(
                          place: _cloudPlaceText(item),
                          address: _cloudAddressText(item),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _fileSizeLabel(item.fileSize),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MediaPlaceholder extends StatelessWidget {
  const _MediaPlaceholder({required this.icon});

  final List<List<dynamic>> icon;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ColoredBox(
      color: colors.surfaceContainerHighest,
      child: Center(
        child: HugeIcon(icon: icon, size: 36, color: colors.onSurfaceVariant),
      ),
    );
  }
}

class _UploadTaskCard extends StatelessWidget {
  const _UploadTaskCard({
    required this.task,
    required this.onRetry,
    required this.onCancel,
  });

  final MediaUploadTask task;
  final VoidCallback onRetry;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final uploading = task.status == MediaUploadStatus.uploading;
    final failed = task.status == MediaUploadStatus.failed;
    return AppSurface(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(AppSpacing.sm),
      child: Row(
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: uploading
                ? const Padding(
                    padding: EdgeInsets.all(8),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : HugeIcon(
                    icon: failed
                        ? HugeIcons.strokeRoundedAlertCircle
                        : HugeIcons.strokeRoundedCloudUpload,
                    color: failed
                        ? theme.colorScheme.error
                        : theme.colorScheme.primary,
                  ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  task.fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(height: AppSpacing.xxs),
                Text(
                  uploading
                      ? 'Uploading ${(task.progress * 100).clamp(0, 100).toStringAsFixed(0)}%'
                      : failed
                      ? task.error ?? 'Upload failed'
                      : 'Waiting to upload',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: failed
                        ? theme.colorScheme.error
                        : theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (uploading) ...[
                  const SizedBox(height: 7),
                  LinearProgressIndicator(
                    value: task.progress > 0 ? task.progress : null,
                    minHeight: 4,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ],
              ],
            ),
          ),
          if (failed)
            IconButton(
              tooltip: 'Retry upload',
              onPressed: onRetry,
              icon: const HugeIcon(
                icon: HugeIcons.strokeRoundedRefresh,
                size: 19,
              ),
            ),
          IconButton(
            tooltip: uploading ? 'Cancel active upload' : 'Cancel upload',
            onPressed: onCancel,
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedCancel01,
              size: 19,
            ),
          ),
        ],
      ),
    );
  }
}

class _TypeBadge extends StatelessWidget {
  final String label;

  const _TypeBadge({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.56),
        borderRadius: BorderRadius.circular(AppRadii.large),
      ),
      child: Text(
        label.toUpperCase(),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 11,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}

class _MediaLocationOverlay extends StatelessWidget {
  const _MediaLocationOverlay({
    required this.place,
    required this.address,
    this.prominent = false,
  });

  final String place;
  final String address;
  final bool prominent;

  @override
  Widget build(BuildContext context) {
    final showAddress = address != '—' && address != place;
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: prominent ? 12 : 9,
        vertical: prominent ? 10 : 7,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.68),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedLocation01,
              size: prominent ? 18 : 14,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  place,
                  maxLines: prominent ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: prominent ? 14 : 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                if (showAddress) ...[
                  const SizedBox(height: 2),
                  Text(
                    address,
                    maxLines: prominent ? 2 : 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.82),
                      fontSize: prominent ? 12 : 10,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class LocationMediaViewerPage extends ConsumerStatefulWidget {
  final LocationMediaItem item;

  const LocationMediaViewerPage({super.key, required this.item});

  @override
  ConsumerState<LocationMediaViewerPage> createState() =>
      _LocationMediaViewerPageState();
}

class _LocationMediaViewerPageState
    extends ConsumerState<LocationMediaViewerPage> {
  VideoPlayerController? _videoController;
  bool _loadingVideo = false;
  bool _deletingMedia = false;
  final LocationMediaService _service = LocationMediaService();

  @override
  void initState() {
    super.initState();
    _initializeVideo();
  }

  @override
  void dispose() {
    _videoController?.dispose();
    super.dispose();
  }

  Future<void> _initializeVideo() async {
    if (!widget.item.isVideo) return;
    setState(() => _loadingVideo = true);
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.item.resolvedUrl),
    );
    await controller.initialize();
    await controller.setLooping(true);
    await controller.play();
    if (!mounted) {
      await controller.dispose();
      return;
    }
    setState(() {
      _videoController = controller;
      _loadingVideo = false;
    });
  }

  Future<void> _deleteMedia() async {
    if (_deletingMedia) return;
    final session = ref.read(authSessionProvider);
    if (!session.isLoggedIn || !session.isVerified) {
      if (!mounted) return;
      AppFeedback.warning(context, context.l10n.t('Sign in to delete media.'));
      return;
    }

    final confirm = await showAppSheet<bool>(
      context,
      (_) => ConfirmSheet(
        accent: Theme.of(context).colorScheme.error,
        icon: HugeIcons.strokeRoundedDelete02,
        title: context.l10n.t('Delete media?'),
        body: context.l10n.t(
          'This will permanently delete the media from the server.',
        ),
        confirmLabel: context.l10n.t('Delete'),
        cancelLabel: context.l10n.t('Cancel'),
        destructive: true,
      ),
    );

    if (confirm != true || !mounted) return;
    setState(() => _deletingMedia = true);

    try {
      await _service.deleteMedia(session.token, widget.item.id);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      setState(() => _deletingMedia = false);
      AppFeedback.error(context, error.toString());
    }
  }

  Future<void> _shareMedia() async {
    final item = widget.item;
    try {
      // Download file to temp dir then share
      final response = await http.get(Uri.parse(item.resolvedUrl));
      if (response.statusCode != 200) {
        if (!mounted) return;
        AppFeedback.error(
          context,
          context.l10n.t('Failed to download media for sharing.'),
        );
        return;
      }
      final tempDir = await getTemporaryDirectory();
      final ext = item.isVideo ? '.mp4' : '.jpg';
      final tempFile = File('${tempDir.path}/share_${item.id}$ext');
      await tempFile.writeAsBytes(response.bodyBytes);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile(tempFile.path)],
          text: item.location?.name ?? item.fileName,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      AppFeedback.error(context, context.l10n.t('Failed to share media.'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final item = widget.item;
    final coordinateFormat = ref.watch(coordinateFormatProvider);
    final referenceEllipsoid = ref.watch(referenceEllipsoidProvider);
    final placeText = _cloudPlaceText(item);
    final addressText = _cloudAddressText(item);
    final coordinateText = _cloudCoordinateText(item, coordinateFormat);
    final utmText = _cloudUtmText(
      item,
      referenceEllipsoid,
      ref.watch(selectedDatumProvider),
    );
    final subtitleText = coordinateText == '—'
        ? context.l10n.t('Coordinates unavailable')
        : coordinateText;
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: theme.colorScheme.surface,
        foregroundColor: theme.colorScheme.onSurface,
        iconTheme: IconThemeData(color: theme.colorScheme.onSurface),
        titleTextStyle: theme.textTheme.titleLarge?.copyWith(
          color: theme.colorScheme.onSurface,
        ),
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: Text(item.fileName),

        leading: IconButton(
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const HugeIcon(icon: HugeIcons.strokeRoundedArrowLeft01),
        ),
        actions: [
          IconButton(
            onPressed: _shareMedia,
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedShare01,
              size: 20,
            ),
          ),
          IconButton(
            onPressed: _deletingMedia ? null : _deleteMedia,
            icon: _deletingMedia
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : HugeIcon(
                    icon: HugeIcons.strokeRoundedDelete02,
                    color: theme.colorScheme.error,
                    size: 20,
                  ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            AppSurface(
              padding: EdgeInsets.zero,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.large),
                child: SizedBox(
                  height: MediaQuery.sizeOf(context).height * 0.46,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      const ColoredBox(color: Colors.black),
                      item.isVideo
                          ? _loadingVideo || _videoController == null
                                ? const ColoredBox(
                                    color: Colors.black,
                                    child: Center(
                                      child: CircularProgressIndicator(),
                                    ),
                                  )
                                : FittedBox(
                                    fit: BoxFit.contain,
                                    child: SizedBox(
                                      width: _videoController!.value.size.width,
                                      height:
                                          _videoController!.value.size.height,
                                      child: VideoPlayer(_videoController!),
                                    ),
                                  )
                          : Image.network(
                              item.resolvedUrl,
                              fit: BoxFit.contain,
                              errorBuilder: (context, error, stackTrace) =>
                                  const _MediaPlaceholder(
                                    icon:
                                        HugeIcons.strokeRoundedImageNotFound01,
                                  ),
                            ),
                      if (item.isVideo && _videoController != null)
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: 16,
                          child: VideoProgressIndicator(
                            _videoController!,
                            allowScrubbing: true,
                            colors: const VideoProgressColors(
                              playedColor: Colors.white,
                              bufferedColor: Colors.white38,
                              backgroundColor: Colors.white12,
                            ),
                          ),
                        ),
                      if (placeText != '—')
                        Positioned(
                          left: 14,
                          right: 14,
                          bottom: item.isVideo ? 44 : 16,
                          child: _MediaLocationOverlay(
                            place: placeText,
                            address: addressText,
                            prominent: true,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              subtitleText,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _MediaMetaChip(
                  label: item.type.isEmpty
                      ? context.l10n.t('Media')
                      : item.isVideo
                      ? context.l10n.t('Video')
                      : context.l10n.t('Photo'),
                  icon: item.isVideo
                      ? HugeIcons.strokeRoundedVideo01
                      : HugeIcons.strokeRoundedImage01,
                ),
                _MediaMetaChip(
                  label: _fileSizeLabel(item.fileSize),
                  icon: HugeIcons.strokeRoundedHardDrive,
                ),
                _MediaMetaChip(
                  label: item.mimeType.isEmpty ? 'MIME —' : item.mimeType,
                  icon: HugeIcons.strokeRoundedDocumentAttachment,
                ),
              ],
            ),
            const SizedBox(height: 12),
            _MediaSection(
              title: context.l10n.t('Coordinates'),
              children: [
                _detailRow('Lat/Lon', coordinateText),
                _detailRow('UTM', context.l10n.t(utmText)),
                _detailRow(
                  'Display datum',
                  context.l10n.t(ref.watch(selectedReferenceNameProvider)),
                ),
                _detailRow(
                  'Format',
                  context.l10n.t(coordinateFormat.displayName),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _MediaSection(
              title: context.l10n.t('File'),
              children: [
                _detailRow(
                  'File name',
                  item.fileName.isEmpty ? '—' : item.fileName,
                ),
                _detailRow('Path', item.filePath.isEmpty ? '—' : item.filePath),
                _detailRow('MIME', item.mimeType.isEmpty ? '—' : item.mimeType),
                _detailRow('Size', _fileSizeLabel(item.fileSize)),
              ],
            ),
            const SizedBox(height: 12),
            _MediaSection(
              title: context.l10n.t('System'),
              children: [
                _detailRow(
                  'Location ID',
                  item.locationId.isEmpty ? '—' : item.locationId,
                ),
                if (item.createdAt != null)
                  _detailRow('Created', _formatCloudDate(item.createdAt!)),
                if (item.updatedAt != null)
                  _detailRow('Updated', _formatCloudDate(item.updatedAt!)),
              ],
            ),
            if (item.isVideo && _videoController != null) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () {
                  final controller = _videoController!;
                  setState(() {
                    controller.value.isPlaying
                        ? controller.pause()
                        : controller.play();
                  });
                },
                icon: HugeIcon(
                  icon: _videoController!.value.isPlaying
                      ? HugeIcons.strokeRoundedPause
                      : HugeIcons.strokeRoundedPlay,
                ),
                label: Text(
                  context.l10n.t(
                    _videoController!.value.isPlaying ? 'Pause' : 'Play',
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 92,
            child: Text(
              context.l10n.t(label),
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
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

class _MediaSection extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _MediaSection({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppSurface(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _MediaMetaChip extends StatelessWidget {
  final String label;
  final dynamic icon;

  const _MediaMetaChip({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadii.large),
        border: Border.all(color: Theme.of(context).colorScheme.outline),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          HugeIcon(
            icon: icon,
            size: 16,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

String _cloudPlaceText(LocationMediaItem item) {
  final location = item.location;
  final value = [location?.place, location?.name]
      .whereType<String>()
      .map((value) => value.trim())
      .firstWhere((value) => value.isNotEmpty, orElse: () => '');
  return value.isEmpty ? '—' : value;
}

String _cloudAddressText(LocationMediaItem item) {
  final location = item.location;
  final value = [location?.address, location?.description]
      .whereType<String>()
      .map((value) => value.trim())
      .firstWhere((value) => value.isNotEmpty, orElse: () => '');
  return value.isEmpty ? '—' : value;
}

String _cloudCoordinateText(
  LocationMediaItem item,
  CoordinateFormat coordinateFormat,
) {
  final latitude = item.location?.latitude;
  final longitude = item.location?.longitude;
  if (latitude == null || longitude == null) return '—';
  return CoordinateFormatter.format(latitude, longitude, coordinateFormat);
}

String _cloudUtmText(
  LocationMediaItem item,
  ReferenceEllipsoid referenceEllipsoid,
  GeodeticDatum? datum,
) {
  final latitude = item.location?.latitude;
  final longitude = item.location?.longitude;
  if (latitude == null || longitude == null) return '—';
  final utm = CoordinateConverter.deriveDisplayCoordinate(
    LatLng(latitude, longitude),
    referenceEllipsoid,
    datum,
  ).utm;
  return utm?.toDisplayString() ?? 'UTM unavailable for this latitude';
}

String _formatCloudDate(String raw) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return raw;
  final local = parsed.toLocal();
  final day = local.day.toString().padLeft(2, '0');
  final month = local.month.toString().padLeft(2, '0');
  final year = local.year.toString();
  final hour = local.hour.toString().padLeft(2, '0');
  final minute = local.minute.toString().padLeft(2, '0');
  return '$day/$month/$year $hour:$minute';
}

String _fileSizeLabel(int bytes) {
  if (bytes <= 0) return '—';
  if (bytes >= 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
  if (bytes >= 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '$bytes B';
}
