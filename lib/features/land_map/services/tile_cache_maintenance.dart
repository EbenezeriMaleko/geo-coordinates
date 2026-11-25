import 'dart:io';

class TileCacheMaintenanceResult {
  const TileCacheMaintenanceResult({
    required this.removedFiles,
    required this.removedBytes,
    required this.remainingBytes,
  });

  final int removedFiles;
  final int removedBytes;
  final int remainingBytes;
}

class TileCacheMaintenance {
  const TileCacheMaintenance({
    this.maxAge = const Duration(days: 30),
    this.maxBytes = 192 * 1024 * 1024,
  }) : assert(maxBytes >= 0);

  final Duration maxAge;
  final int maxBytes;

  Future<TileCacheMaintenanceResult> run(
    Directory directory, {
    DateTime? now,
  }) async {
    if (!await directory.exists()) {
      return const TileCacheMaintenanceResult(
        removedFiles: 0,
        removedBytes: 0,
        remainingBytes: 0,
      );
    }

    final cutoff = (now ?? DateTime.now()).subtract(maxAge);
    final retained = <_CacheFile>[];
    var removedFiles = 0;
    var removedBytes = 0;

    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    )) {
      if (entity is! File) continue;
      try {
        final stat = await entity.stat();
        if (stat.modified.isBefore(cutoff)) {
          await entity.delete();
          removedFiles++;
          removedBytes += stat.size;
        } else {
          retained.add(_CacheFile(entity, stat.modified, stat.size));
        }
      } catch (_) {
        // Cache maintenance is best effort. A transient file-system failure
        // must not prevent the map or application from starting.
      }
    }

    var remainingBytes = retained.fold<int>(
      0,
      (total, file) => total + file.bytes,
    );
    if (remainingBytes > maxBytes) {
      retained.sort((left, right) => left.modified.compareTo(right.modified));
      for (final file in retained) {
        if (remainingBytes <= maxBytes) break;
        try {
          await file.file.delete();
          remainingBytes -= file.bytes;
          removedFiles++;
          removedBytes += file.bytes;
        } catch (_) {}
      }
    }

    return TileCacheMaintenanceResult(
      removedFiles: removedFiles,
      removedBytes: removedBytes,
      remainingBytes: remainingBytes,
    );
  }
}

class _CacheFile {
  const _CacheFile(this.file, this.modified, this.bytes);

  final File file;
  final DateTime modified;
  final int bytes;
}
