import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';
import '../../../core/network/api_client.dart';

int remainingRecordPhotoSlots(Map record) {
  final known =
      ((record['mediaCount'] as num?)?.toInt() ?? 0) +
      (record['pendingPhotos'] as List? ?? []).length;
  final local = (record['recordPhotos'] as List? ?? []).length;
  return (10 - (known > local ? known : local)).clamp(0, 10);
}

/// Copies picked images out of the camera/gallery cache before saving offline.
class RecordPhotoDraft extends ChangeNotifier {
  final List<Map<String, String>> _photos = [];
  List<Map<String, String>> get photos =>
      _photos.map(Map<String, String>.from).toList();
  bool busy = false;
  bool _disposed = false;
  int _saves = 0;
  String? error;

  Future<void> pick(ImageSource source, {int limit = 10}) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    notifyListeners();
    try {
      final picker = ImagePicker();
      final selected = source == ImageSource.camera
          ? [
              await picker.pickImage(
                source: source,
                maxWidth: 4096,
                maxHeight: 4096,
                imageQuality: 85,
              ),
            ].whereType<XFile>().toList()
          : await picker.pickMultiImage(
              maxWidth: 4096,
              maxHeight: 4096,
              imageQuality: 85,
            );
      if (_disposed) return;
      if (_photos.length + selected.length > limit) {
        throw Exception('You can attach up to $limit photos.');
      }
      final directory = Directory(
        '${(await getApplicationSupportDirectory()).path}/record-photos',
      );
      await directory.create(recursive: true);
      for (final image in selected) {
        if (_disposed) break;
        final extension = image.path.split('.').last.toLowerCase();
        final mime = switch (extension) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'png' => 'image/png',
          'webp' => 'image/webp',
          _ => null,
        };
        if (mime == null || await image.length() > 10 * 1024 * 1024) {
          throw Exception('Choose JPG, PNG or WebP photos up to 10 MB each.');
        }
        final id = const Uuid().v4();
        final path = '${directory.path}/$id.$extension';
        await image.saveTo(path);
        if (_disposed) {
          await File(path).delete();
          break;
        }
        _photos.add({'id': id, 'path': path, 'name': image.name, 'mime': mime});
      }
    } catch (failure) {
      error = failure.toString().replaceFirst('Exception: ', '');
    } finally {
      busy = false;
      if (!_disposed) notifyListeners();
    }
  }

  void remove(int index) {
    final photo = _photos.removeAt(index);
    _delete(photo['path']!);
    notifyListeners();
  }

  void commit() {
    _photos.clear();
    if (!_disposed) notifyListeners();
  }

  Future<T> persist<T>(
    Future<T> Function(List<Map<String, String>>) save, {
    bool Function(T)? accepted,
  }) async {
    _saves++;
    try {
      final result = await save(photos);
      if (accepted?.call(result) ?? true) commit();
      return result;
    } finally {
      _saves--;
      if (_disposed && _saves == 0) _discard();
    }
  }

  void _discard() {
    for (final photo in _photos) {
      _delete(photo['path']!);
    }
    _photos.clear();
  }

  Future<void> _delete(String path) async {
    try {
      await File(path).delete();
    } catch (_) {}
  }

  @override
  void dispose() {
    _disposed = true;
    if (_saves == 0) _discard();
    super.dispose();
  }
}

class RecordPhotoGallery extends StatelessWidget {
  const RecordPhotoGallery({
    super.key,
    this.local = const [],
    this.remote = const [],
    this.landId,
    this.token,
  });
  final List<Map<String, dynamic>> local;
  final List<Map<String, dynamic>> remote;
  final String? landId;
  final String? token;

  @override
  Widget build(BuildContext context) {
    final photos = [
      ...local.where((photo) => photo['path'] != null),
      ...remote.where(
        (photo) =>
            photo['mime_type']?.toString().startsWith('image/') == true &&
            photo['id'] != null,
      ),
    ];
    if (photos.isEmpty) return const SizedBox.shrink();
    Widget image(Map<String, dynamic> photo, BoxFit fit) {
      Widget failed(BuildContext context, Object error, StackTrace? stack) =>
          const Center(
            child: Text(
              'Photo unavailable',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11),
            ),
          );
      if (photo['path'] != null) {
        return Image.file(
          File(photo['path'].toString()),
          fit: fit,
          errorBuilder: failed,
        );
      }
      return Image.network(
        ApiClient.uri('/lands/$landId/media/${photo['id']}').toString(),
        headers: ApiClient.multipartHeaders(bearerToken: token),
        fit: fit,
        errorBuilder: failed,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Photos',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: photos
                .map(
                  (photo) => SizedBox(
                    width: 88,
                    height: 88,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: InkWell(
                        onTap: () => showDialog<void>(
                          context: context,
                          builder: (context) => Dialog(
                            child: SizedBox(
                              height: 420,
                              child: Stack(
                                children: [
                                  Positioned.fill(
                                    child: InteractiveViewer(
                                      child: image(photo, BoxFit.contain),
                                    ),
                                  ),
                                  Positioned(
                                    right: 4,
                                    top: 4,
                                    child: IconButton(
                                      tooltip: 'Close photo',
                                      onPressed: () => Navigator.pop(context),
                                      icon: HugeIcon(
                                        icon: HugeIcons.strokeRoundedCancel01,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.onSurface,
                                        size: 20,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        child: image(photo, BoxFit.cover),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }
}

class RecordPhotoPicker extends StatelessWidget {
  const RecordPhotoPicker({
    super.key,
    required this.draft,
    this.enabled = true,
    this.limit = 10,
  });
  final RecordPhotoDraft draft;
  final bool enabled;
  final int limit;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: draft,
    builder: (context, _) {
      final colors = Theme.of(context).colorScheme;
      final photos = draft.photos;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Photos (optional)',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
              ),
              if (draft.busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              IconButton(
                tooltip: 'Take photo',
                onPressed: enabled && !draft.busy && photos.length < limit
                    ? () => draft.pick(ImageSource.camera, limit: limit)
                    : null,
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedCamera01,
                  color: colors.primary,
                  size: 20,
                ),
              ),
              IconButton(
                tooltip: 'Choose photos',
                onPressed: enabled && !draft.busy && photos.length < limit
                    ? () => draft.pick(ImageSource.gallery, limit: limit)
                    : null,
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedImage01,
                  color: colors.primary,
                  size: 20,
                ),
              ),
            ],
          ),
          if (photos.isNotEmpty)
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [
                for (var index = 0; index < photos.length; index++)
                  SizedBox(
                    width: 88,
                    height: 88,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.file(
                            File(photos[index]['path']!),
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) =>
                                const Center(child: Text('Photo unavailable')),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          top: 0,
                          child: IconButton.filledTonal(
                            tooltip: 'Remove photo',
                            constraints: const BoxConstraints.tightFor(
                              width: 32,
                              height: 32,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: enabled && !draft.busy
                                ? () => draft.remove(index)
                                : null,
                            icon: HugeIcon(
                              icon: HugeIcons.strokeRoundedCancel01,
                              color: colors.onSurface,
                              size: 16,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          if (draft.error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                draft.error!,
                style: TextStyle(color: colors.error, fontSize: 12),
              ),
            ),
        ],
      );
    },
  );
}
