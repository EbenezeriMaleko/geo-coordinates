import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:taref_gps/features/land_map/ui/record_photo_picker.dart';

void main() {
  testWidgets('optional photos use compact camera and gallery controls', (
    tester,
  ) async {
    final draft = RecordPhotoDraft();
    addTearDown(draft.dispose);
    tester.view.physicalSize = const Size(320, 700);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(16),
            child: RecordPhotoPicker(draft: draft, enabled: false),
          ),
        ),
      ),
    );
    expect(find.text('Photos (optional)'), findsOneWidget);
    expect(find.byTooltip('Take photo'), findsOneWidget);
    expect(find.byTooltip('Choose photos'), findsOneWidget);
    final buttons = tester.widgetList<IconButton>(find.byType(IconButton));
    expect(buttons.every((button) => button.onPressed == null), isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('records without photos do not show an empty gallery', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: RecordPhotoGallery())),
    );
    expect(find.text('Photos'), findsNothing);
  });
}
