import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:taref_gps/features/land_map/models/location_media_models.dart';
import 'package:taref_gps/features/land_map/services/location_media_service.dart';
import 'package:taref_gps/features/land_map/services/media_upload_queue.dart';

class _FakeMediaService extends LocationMediaService {
  int locationsCreated = 0;
  int uploadsAttempted = 0;
  bool failNextUpload = true;

  @override
  Future<LocationRecord> createLocation(
    String bearerToken,
    CreateLocationRequest request,
  ) async {
    locationsCreated++;
    return const LocationRecord(
      id: 'location-1',
      userId: '7',
      name: 'Capture',
      description: null,
      latitude: null,
      longitude: null,
      mediaCount: 0,
      media: [],
      createdAt: null,
      updatedAt: null,
    );
  }

  @override
  Future<LocationMediaItem> uploadLocationMedia(
    String bearerToken,
    String locationId,
    String filePath,
    String mediaType,
  ) async {
    uploadsAttempted++;
    if (failNextUpload) {
      failNextUpload = false;
      throw Exception('offline');
    }
    return const LocationMediaItem(
      id: 'media-1',
      locationId: 'location-1',
      userId: '7',
      fileName: 'capture.jpg',
      filePath: 'capture.jpg',
      url: '/capture.jpg',
      mimeType: 'image/jpeg',
      type: 'image',
      fileSize: 4,
      location: null,
      createdAt: null,
      updatedAt: null,
    );
  }
}

void main() {
  late Directory directory;
  late Box box;
  late File file;

  setUp(() async {
    directory = await Directory.systemTemp.createTemp('media-upload-queue');
    Hive.init(directory.path);
    box = await Hive.openBox('media_upload_test');
    file = File('${directory.path}/capture.jpg');
    await file.writeAsBytes([1, 2, 3, 4]);
  });

  tearDown(() async {
    await Hive.close();
    await directory.delete(recursive: true);
  });

  test('failed retry reuses the confirmed server location', () async {
    final queue = MediaUploadQueue(box);
    final task = await queue.enqueue(
      userId: '7',
      filePath: file.path,
      mediaType: 'image',
      name: 'Capture',
    );
    final service = _FakeMediaService();
    final sync = MediaUploadSyncService(queue, service: service);

    expect(
      await sync.syncTask(id: task.id, token: 'token', userId: '7'),
      isFalse,
    );
    expect(queue.tasks.single.status, MediaUploadStatus.failed);
    expect(queue.tasks.single.locationId, 'location-1');

    await queue.retry(task.id);
    expect(
      await sync.syncTask(id: task.id, token: 'token', userId: '7'),
      isTrue,
    );
    expect(queue.tasks, isEmpty);
    expect(service.locationsCreated, 1);
    expect(service.uploadsAttempted, 2);
  });

  test('queue deduplicates a local file and isolates users', () async {
    final queue = MediaUploadQueue(box);
    final first = await queue.enqueue(
      userId: '7',
      filePath: file.path,
      mediaType: 'image',
      name: 'Capture',
    );
    final duplicate = await queue.enqueue(
      userId: '7',
      filePath: file.path,
      mediaType: 'image',
      name: 'Capture again',
    );
    await queue.enqueue(
      userId: '8',
      filePath: file.path,
      mediaType: 'image',
      name: 'Another account',
    );

    expect(duplicate.id, first.id);
    expect(queue.forUser('7'), hasLength(1));
    expect(queue.forUser('8'), hasLength(1));
  });

  test('an uploading task is restored as pending after restart', () async {
    final queue = MediaUploadQueue(box);
    final task = await queue.enqueue(
      userId: '7',
      filePath: file.path,
      mediaType: 'image',
      name: 'Capture',
    );
    await queue.put(task.copyWith(status: MediaUploadStatus.uploading));

    expect(queue.tasks.single.status, MediaUploadStatus.uploading);
    await queue.recoverInterrupted('7');
    expect(queue.tasks.single.status, MediaUploadStatus.pending);
  });
}
