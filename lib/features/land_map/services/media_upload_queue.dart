import 'dart:io';

import 'package:hive/hive.dart';
import 'package:uuid/uuid.dart';

import '../models/location_media_models.dart';
import 'location_media_service.dart';

enum MediaUploadStatus { pending, uploading, failed }

class MediaUploadTask {
  const MediaUploadTask({
    required this.id,
    required this.userId,
    required this.filePath,
    required this.mediaType,
    required this.name,
    required this.description,
    required this.latitude,
    required this.longitude,
    required this.locationId,
    required this.status,
    required this.attempts,
    required this.error,
    this.progress = 0,
    required this.createdAt,
  });

  final String id;
  final String userId;
  final String filePath;
  final String mediaType;
  final String name;
  final String? description;
  final double? latitude;
  final double? longitude;
  final String? locationId;
  final MediaUploadStatus status;
  final int attempts;
  final String? error;
  final double progress;
  final DateTime createdAt;

  String get fileName => File(filePath).uri.pathSegments.last;

  MediaUploadTask copyWith({
    String? locationId,
    MediaUploadStatus? status,
    int? attempts,
    String? error,
    double? progress,
    bool clearError = false,
  }) => MediaUploadTask(
    id: id,
    userId: userId,
    filePath: filePath,
    mediaType: mediaType,
    name: name,
    description: description,
    latitude: latitude,
    longitude: longitude,
    locationId: locationId ?? this.locationId,
    status: status ?? this.status,
    attempts: attempts ?? this.attempts,
    error: clearError ? null : error ?? this.error,
    progress: progress ?? this.progress,
    createdAt: createdAt,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'user_id': userId,
    'file_path': filePath,
    'media_type': mediaType,
    'name': name,
    'description': description,
    'latitude': latitude,
    'longitude': longitude,
    'location_id': locationId,
    'status': status.name,
    'attempts': attempts,
    'error': error,
    'progress': progress,
    'created_at': createdAt.toUtc().toIso8601String(),
  };

  static MediaUploadTask? fromMap(Map<String, dynamic> map) {
    final id = map['id']?.toString() ?? '';
    final userId = map['user_id']?.toString() ?? '';
    final filePath = map['file_path']?.toString() ?? '';
    final createdAt = DateTime.tryParse(map['created_at']?.toString() ?? '');
    if (id.isEmpty || userId.isEmpty || filePath.isEmpty || createdAt == null) {
      return null;
    }
    final statusName = map['status']?.toString();
    final status = MediaUploadStatus.values.firstWhere(
      (value) => value.name == statusName,
      orElse: () => MediaUploadStatus.pending,
    );
    return MediaUploadTask(
      id: id,
      userId: userId,
      filePath: filePath,
      mediaType: map['media_type']?.toString() == 'video' ? 'video' : 'image',
      name: map['name']?.toString() ?? '',
      description: map['description']?.toString(),
      latitude: (map['latitude'] as num?)?.toDouble(),
      longitude: (map['longitude'] as num?)?.toDouble(),
      locationId: map['location_id']?.toString(),
      status: status,
      attempts: (map['attempts'] as num?)?.toInt() ?? 0,
      error: map['error']?.toString(),
      progress: (map['progress'] as num?)?.toDouble() ?? 0,
      createdAt: createdAt,
    );
  }
}

class MediaUploadQueue {
  MediaUploadQueue(this.box);

  static const storageKey = 'pending_location_media_uploads_v1';
  final Box box;

  List<MediaUploadTask> get tasks {
    final raw = box.get(storageKey);
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => MediaUploadTask.fromMap(Map<String, dynamic>.from(item)))
        .whereType<MediaUploadTask>()
        .toList(growable: false);
  }

  List<MediaUploadTask> forUser(String userId) =>
      tasks.where((task) => task.userId == userId).toList(growable: false);

  Future<MediaUploadTask> enqueue({
    required String userId,
    required String filePath,
    required String mediaType,
    required String name,
    String? description,
    double? latitude,
    double? longitude,
  }) async {
    final existing = tasks.where(
      (task) => task.userId == userId && task.filePath == filePath,
    );
    if (existing.isNotEmpty) return existing.first;
    final task = MediaUploadTask(
      id: const Uuid().v4(),
      userId: userId,
      filePath: filePath,
      mediaType: mediaType == 'video' ? 'video' : 'image',
      name: name.trim(),
      description: description?.trim(),
      latitude: latitude,
      longitude: longitude,
      locationId: null,
      status: MediaUploadStatus.pending,
      attempts: 0,
      error: null,
      progress: 0,
      createdAt: DateTime.now().toUtc(),
    );
    await _replace([...tasks, task]);
    return task;
  }

  Future<void> put(MediaUploadTask task) async {
    final current = tasks.toList();
    final index = current.indexWhere((item) => item.id == task.id);
    if (index < 0) return;
    current[index] = task;
    await _replace(current);
  }

  Future<void> retry(String id) async {
    final task = tasks.where((item) => item.id == id).firstOrNull;
    if (task == null || task.status == MediaUploadStatus.uploading) return;
    await put(
      task.copyWith(
        status: MediaUploadStatus.pending,
        progress: 0,
        clearError: true,
      ),
    );
  }

  Future<void> recoverInterrupted(String userId) async {
    final current = tasks.toList();
    var changed = false;
    for (var index = 0; index < current.length; index++) {
      final task = current[index];
      if (task.userId == userId && task.status == MediaUploadStatus.uploading) {
        current[index] = task.copyWith(
          status: MediaUploadStatus.pending,
          progress: 0,
        );
        changed = true;
      }
    }
    if (changed) await _replace(current);
  }

  Future<void> remove(String id) async {
    final current = tasks.toList();
    final task = current.where((item) => item.id == id).firstOrNull;
    if (task?.status == MediaUploadStatus.uploading) return;
    current.removeWhere((item) => item.id == id);
    await _replace(current);
  }

  Future<void> removeConfirmed(String id) async {
    await _replace(tasks.where((item) => item.id != id).toList());
  }

  Future<void> _replace(List<MediaUploadTask> value) =>
      box.put(storageKey, value.map((task) => task.toMap()).toList());
}

class MediaUploadSyncService {
  MediaUploadSyncService(this.queue, {LocationMediaService? service})
    : service = service ?? LocationMediaService();

  final MediaUploadQueue queue;
  final LocationMediaService service;
  static final Set<String> _active = <String>{};
  static final Map<String, MediaUploadCancellation> _cancellations = {};

  static bool cancelTask(String id) {
    final cancellation = _cancellations[id];
    if (cancellation == null) return false;
    cancellation.cancel();
    return true;
  }

  Future<bool> syncTask({
    required String id,
    required String token,
    required String userId,
    void Function(double progress)? onProgress,
  }) async {
    if (!_active.add(id)) return false;
    try {
      var task = queue.tasks.where((item) => item.id == id).firstOrNull;
      if (task == null || task.userId != userId) return false;
      if (!await File(task.filePath).exists()) {
        await queue.put(
          task.copyWith(
            status: MediaUploadStatus.failed,
            attempts: task.attempts + 1,
            error: 'The local media file is no longer available.',
          ),
        );
        return false;
      }
      final cancellation = MediaUploadCancellation();
      _cancellations[id] = cancellation;
      task = task.copyWith(
        status: MediaUploadStatus.uploading,
        attempts: task.attempts + 1,
        progress: 0,
        clearError: true,
      );
      await queue.put(task);

      var locationId = task.locationId;
      if (locationId == null || locationId.isEmpty) {
        final location = await service.createLocation(
          token,
          CreateLocationRequest(
            name: task.name,
            description: task.description,
            latitude: task.latitude,
            longitude: task.longitude,
          ),
        );
        locationId = location.id;
        task = task.copyWith(locationId: locationId);
        await queue.put(task);
      }

      await service.uploadLocationMedia(
        token,
        locationId,
        task.filePath,
        task.mediaType,
        onProgress: (progress) {
          onProgress?.call(progress);
        },
        cancellation: cancellation,
      );
      await queue.removeConfirmed(task.id);
      return true;
    } catch (error) {
      final task = queue.tasks.where((item) => item.id == id).firstOrNull;
      if (task != null) {
        if (_cancellations[id]?.isCancelled == true) {
          await queue.removeConfirmed(id);
        } else {
          await queue.put(
            task.copyWith(
              status: MediaUploadStatus.failed,
              progress: 0,
              error: error.toString().replaceFirst('AuthException: ', ''),
            ),
          );
        }
      }
      return false;
    } finally {
      _active.remove(id);
      _cancellations.remove(id);
    }
  }

  Future<int> syncPending({
    required String token,
    required String userId,
    int limit = 3,
  }) async {
    var sent = 0;
    await queue.recoverInterrupted(userId);
    final tasks = queue
        .forUser(userId)
        .where((task) => task.status == MediaUploadStatus.pending)
        .take(limit)
        .toList();
    for (final task in tasks) {
      if (await syncTask(id: task.id, token: token, userId: userId)) sent++;
    }
    return sent;
  }
}
