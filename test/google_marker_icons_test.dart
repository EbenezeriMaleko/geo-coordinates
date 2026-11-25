import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as google;
import 'package:taref_gps/features/land_map/ui/google_marker_icons.dart';

void main() {
  testWidgets('icons render in a small pool and notify once per batch', (
    tester,
  ) async {
    var running = 0, peak = 0, rendered = 0, notifications = 0;
    final icons = GoogleMarkerIcons(
      renderer: (kind, text, color) {
        running++;
        if (running > peak) peak = running;
        rendered++;
        return Future.value(
          google.BitmapDescriptor.defaultMarkerWithHue(30),
        ).whenComplete(() => running--);
      },
    );
    addTearDown(icons.dispose);
    icons.beginFrame();
    for (var i = 0; i < 20; i++) {
      icons.get(
        kind: GoogleMarkerIconKind.point,
        text: '$i',
        color: Colors.blue,
        onReady: () => notifications++,
      );
    }
    icons.endFrame();
    expect(rendered, 2);
    await tester.pump();
    expect(rendered, 20);
    expect(peak, lessThanOrEqualTo(2));
    expect(notifications, 0);
    await tester.pump(const Duration(milliseconds: 40));
    expect(notifications, 1);
    icons.get(
      kind: GoogleMarkerIconKind.point,
      text: '0',
      color: Colors.blue,
      onReady: () => notifications++,
    );
    expect(rendered, 20);
  });

  testWidgets('obsolete queued icons are dropped after geometry changes', (
    tester,
  ) async {
    final pending = <Completer<google.BitmapDescriptor>>[];
    final icons = GoogleMarkerIcons(
      renderer: (kind, text, color) {
        final result = Completer<google.BitmapDescriptor>();
        pending.add(result);
        return result.future;
      },
    );
    addTearDown(icons.dispose);
    icons.beginFrame();
    for (var i = 0; i < 5; i++) {
      icons.get(
        kind: GoogleMarkerIconKind.point,
        text: '$i',
        color: Colors.blue,
        onReady: () {},
      );
    }
    icons.endFrame();
    expect(pending, hasLength(2));
    icons.beginFrame();
    icons.get(
      kind: GoogleMarkerIconKind.point,
      text: '0',
      color: Colors.blue,
      onReady: () {},
    );
    icons.endFrame();
    for (final job in pending) {
      job.complete(google.BitmapDescriptor.defaultMarker);
    }
    await tester.pump();
    expect(pending, hasLength(2));
    icons.dispose();
  });

  testWidgets('disposing suppresses late icon completions and redraws', (
    tester,
  ) async {
    final pending = Completer<google.BitmapDescriptor>();
    var notifications = 0;
    final icons = GoogleMarkerIcons(renderer: (_, _, _) => pending.future);
    icons.get(
      kind: GoogleMarkerIconKind.point,
      text: '1',
      color: Colors.blue,
      onReady: () => notifications++,
    );
    icons.dispose();
    pending.complete(google.BitmapDescriptor.defaultMarker);
    await tester.pump(const Duration(seconds: 1));
    expect(notifications, 0);
  });

  testWidgets('old inactive icons are evicted without losing visible icons', (
    tester,
  ) async {
    var rendered = 0;
    final icons = GoogleMarkerIcons(
      maxCachedIcons: 1,
      renderer: (_, _, _) async {
        rendered++;
        return google.BitmapDescriptor.defaultMarker;
      },
    );
    addTearDown(icons.dispose);
    icons.beginFrame();
    for (var i = 0; i < 3; i++) {
      icons.get(
        kind: GoogleMarkerIconKind.point,
        text: '$i',
        color: Colors.blue,
        onReady: () {},
      );
    }
    icons.endFrame();
    await tester.pump();
    expect(rendered, 3);
    icons.beginFrame();
    icons.get(
      kind: GoogleMarkerIconKind.point,
      text: '2',
      color: Colors.blue,
      onReady: () {},
    );
    icons.endFrame();
    expect(rendered, 3);
    icons.get(
      kind: GoogleMarkerIconKind.point,
      text: '0',
      color: Colors.blue,
      onReady: () {},
    );
    expect(rendered, 4);
    await tester.pump();
    icons.dispose();
  });
}
