import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google;

import 'bounded_async_work_queue.dart';
import 'lru_cache.dart';

enum GoogleMarkerIconKind { point, label, arrow }

typedef GoogleMarkerIconRenderer =
    Future<google.BitmapDescriptor> Function(
      GoogleMarkerIconKind kind,
      String text,
      Color color,
    );

/// Renders marker artwork in logical pixels and caches it for the map session.
class GoogleMarkerIcons {
  GoogleMarkerIcons({
    int maxCachedIcons = 384,
    int maxConcurrentRenders = 2,
    GoogleMarkerIconRenderer? renderer,
  }) : _cache = LruCache(maxCachedIcons),
       _renders = BoundedAsyncWorkQueue(maxConcurrent: maxConcurrentRenders),
       _renderer = renderer;

  final LruCache<String, google.BitmapDescriptor> _cache;
  final BoundedAsyncWorkQueue _renders;
  final GoogleMarkerIconRenderer? _renderer;
  final Set<String> _pending = {};
  final Set<String> _frameKeys = {};
  Set<String> _visibleKeys = {};
  bool _frameOpen = false;
  Timer? _readyTimer;
  VoidCallback? _onReady;
  int _generation = 0;
  bool _disposed = false;

  void beginFrame() {
    _frameKeys.clear();
    _frameOpen = true;
  }

  void endFrame() {
    _visibleKeys = Set.of(_frameKeys);
    _frameOpen = false;
    _pending.removeAll(_renders.retainPending(_visibleKeys));
  }

  google.BitmapDescriptor get({
    required GoogleMarkerIconKind kind,
    required String text,
    required Color color,
    required VoidCallback onReady,
  }) {
    if (_disposed) return google.BitmapDescriptor.defaultMarker;
    final key = '${kind.name}:${color.toARGB32()}:$text';
    if (_frameOpen) {
      _frameKeys.add(key);
    } else {
      _visibleKeys.add(key);
    }
    final cached = _cache.get(key);
    if (cached != null) return cached;
    if (_pending.add(key)) {
      final generation = _generation;
      _renders.add(() async {
        try {
          final icon = await (_renderer ?? _render)(kind, text, color);
          if (_disposed || generation != _generation) return;
          _pending.remove(key);
          if (!_visibleKeys.contains(key)) return;
          _cache.put(key, icon);
          _scheduleReady(onReady);
        } catch (_) {
          if (generation == _generation) _pending.remove(key);
        }
      }, key: key);
    }
    return google.BitmapDescriptor.defaultMarker;
  }

  void clear() {
    _generation++;
    _cache.clear();
    _pending.clear();
    _renders.clearPending();
    _readyTimer?.cancel();
    _readyTimer = null;
    _onReady = null;
    _frameKeys.clear();
    _visibleKeys.clear();
    _frameOpen = false;
  }

  void dispose() {
    _disposed = true;
    clear();
  }

  void _scheduleReady(VoidCallback callback) {
    _onReady = callback;
    _readyTimer ??= Timer(const Duration(milliseconds: 32), () {
      _readyTimer = null;
      final ready = _onReady;
      _onReady = null;
      if (!_disposed) ready?.call();
    });
  }

  Future<google.BitmapDescriptor> _render(
    GoogleMarkerIconKind kind,
    String text,
    Color color,
  ) async {
    final label = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          color: kind == GoogleMarkerIconKind.label ? color : Colors.white,
          fontSize: 12,
          fontWeight: FontWeight.bold,
        ),
      ),
      textDirection: TextDirection.ltr,
      maxLines: 1,
      ellipsis: '...',
    )..layout(maxWidth: 140);
    final width = kind == GoogleMarkerIconKind.label
        ? (label.width + 20).ceil().clamp(60, 160).toDouble()
        : 36.0;
    const height = 36.0;
    const scale = 3.0;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(scale);
    final bounds = Rect.fromLTWH(1, 1, width - 2, height - 2);
    if (kind == GoogleMarkerIconKind.label) {
      final shape = RRect.fromRectAndRadius(bounds, const Radius.circular(18));
      canvas.drawRRect(shape, Paint()..color = Colors.white);
      canvas.drawRRect(
        shape,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1,
      );
    } else {
      canvas.drawCircle(bounds.center, 17, Paint()..color = Colors.white);
      canvas.drawCircle(bounds.center, 15, Paint()..color = color);
    }
    if (kind == GoogleMarkerIconKind.arrow) {
      final path = Path()
        ..moveTo(width / 2, 6)
        ..lineTo(width / 2 - 7, 26)
        ..lineTo(width / 2, 21)
        ..lineTo(width / 2 + 7, 26)
        ..close();
      canvas.drawPath(path, Paint()..color = Colors.white);
    } else {
      label.paint(
        canvas,
        Offset((width - label.width) / 2, (height - label.height) / 2),
      );
    }
    label.dispose();
    final picture = recorder.endRecording();
    ui.Image? image;
    try {
      image = await picture.toImage(
        (width * scale).round(),
        (height * scale).round(),
      );
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) throw StateError('Could not render map marker');
      return google.BitmapDescriptor.bytes(
        data.buffer.asUint8List(),
        width: width,
        height: height,
      );
    } finally {
      image?.dispose();
      picture.dispose();
    }
  }
}
