import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/ui/navigation_trip_overlay.dart';

void main() {
  for (final brightness in [Brightness.light, Brightness.dark]) {
    testWidgets('navigation overlay fits a compact screen in $brightness', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(320, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var stopped = 0;
      var opened = 0;

      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(brightness: brightness),
          home: Scaffold(
            body: Column(
              children: [
                NavigationGuidanceCard(
                  destination: 'To a very long destination name (area)',
                  distance: '2.48 km',
                  bearing: '12° NNE',
                  detail: 'Straight-line guidance',
                  onStop: () => stopped++,
                ),
                const Spacer(),
                NavigationTripPanel(
                  speed: '4.8 km/h',
                  accuracy: '±3.1 m',
                  arrival: '--',
                  onOpenGoogleMaps: () => opened++,
                  onStop: () => stopped++,
                ),
              ],
            ),
          ),
        ),
      );

      expect(tester.takeException(), isNull);
      expect(find.text('Straight-line guidance'), findsOneWidget);
      expect(find.text('Open in Google Maps'), findsOneWidget);
      await tester.tap(find.text('Open in Google Maps'));
      await tester.tap(find.text('Stop'));
      expect(opened, 1);
      expect(stopped, 1);
    });
  }
}
