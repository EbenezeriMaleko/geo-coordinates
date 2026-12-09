import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:taref_gps/core/theme/app_theme.dart';
import 'package:taref_gps/features/widget/record_detail_value.dart';
import 'package:taref_gps/features/widget/saved_location_widgets.dart';

void main() {
  testWidgets('only the current Library tab has a shadow after switching', (
    tester,
  ) async {
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => Row(
              children: List.generate(
                4,
                (index) => Expanded(
                  child: SavedPill(
                    label: ['All', 'Area', 'Route', 'Points'][index],
                    selected: selected == index,
                    accent: Colors.blue,
                    onTap: () => setState(() => selected = index),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    for (final label in ['Area', 'Route', 'Points', 'All']) {
      await tester.tap(find.text(label));
      await tester.pump();
      final shadows = tester
          .widgetList<Container>(
            find.descendant(
              of: find.byType(SavedPill),
              matching: find.byType(Container),
            ),
          )
          .where(
            (widget) =>
                widget.decoration is BoxDecoration &&
                ((widget.decoration as BoxDecoration).boxShadow?.isNotEmpty ??
                    false),
          );
      expect(shadows, hasLength(1));
      expect(
        tester.widgetList<AnimatedContainer>(
          find.descendant(
            of: find.byType(SavedPill),
            matching: find.byType(AnimatedContainer),
          ),
        ),
        isEmpty,
      );
    }
  });

  testWidgets('library controls fit compact screens with large text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final controller = TextEditingController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: MediaQuery(
          data: const MediaQueryData(textScaler: TextScaler.linear(1.6)),
          child: Scaffold(
            body: ListView(
              padding: const EdgeInsets.all(12),
              children: [
                SavedSearchHeader(
                  controller: controller,
                  hintText: 'Search saved records',
                  clearTooltip: 'Clear search',
                  onChanged: (_) {},
                  onClear: controller.clear,
                ),
                const SizedBox(height: 12),
                Wrap(
                  children: [
                    SavedPill(
                      label: 'All',
                      count: 12,
                      selected: true,
                      accent: const Color(0xFF176B87),
                      onTap: _noop,
                    ),
                    SavedPill(
                      label: 'Area',
                      count: 4,
                      selected: false,
                      accent: const Color(0xFF176B87),
                      onTap: _noop,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Search saved records'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Area'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('library card and active filter support dark mode', (
    tester,
  ) async {
    var cleared = false;

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                SavedActiveTag(
                  label: 'Areas only',
                  accent: const Color(0xFF67D4D6),
                  onClear: () => cleared = true,
                ),
                const SizedBox(height: 12),
                SavedLocationTile(
                  accent: const Color(0xFF67D4D6),
                  kindIcon: HugeIcons.strokeRoundedMapsLocation01,
                  kindColor: const Color(0xFF67D4D6),
                  name: 'Northern boundary',
                  subtitle: 'Area - 2.45 ha',
                  dateLabel: 'Saved today',
                  groupLabel: 'Survey work',
                  isCloudSynced: true,
                  selectionMode: true,
                  isSelected: true,
                  compact: true,
                  onTap: _noop,
                  onLongPress: _noop,
                  onMore: _noop,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.text('Northern boundary'), findsOneWidget);
    expect(find.byType(HugeIcon), findsWidgets);
    await tester.tap(find.byType(HugeIcon).first);
    expect(cleared, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('record detail values use dark theme text colors', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.dark,
        home: const Scaffold(
          body: RecordDetailValue(label: 'Type', value: 'Polygon'),
        ),
      ),
    );

    expect(
      tester.widget<Text>(find.text('Type')).style?.color,
      AppTheme.dark.colorScheme.onSurfaceVariant,
    );
    expect(
      tester.widget<Text>(find.text('Polygon')).style?.color,
      AppTheme.dark.colorScheme.onSurface,
    );
  });
}

void _noop() {}
