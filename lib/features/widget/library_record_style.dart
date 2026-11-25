import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../core/theme/app_tokens.dart';
import '../../core/widgets/app_layout.dart';

/// Visual treatment shared by the pages opened from a library record.
class LibraryRecordScaffold extends StatelessWidget {
  const LibraryRecordScaffold({
    super.key,
    required this.appBar,
    required this.body,
    this.company = false,
  });

  final PreferredSizeWidget appBar;
  final Widget body;
  final bool company;

  @override
  Widget build(BuildContext context) {
    final base = Theme.of(context);
    final accent = base.colorScheme.primary;
    final colors = base.colorScheme;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadii.large),
    );
    OutlineInputBorder inputBorder(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadii.large),
          borderSide: BorderSide(color: color, width: width),
        );
    return Theme(
      data: base.copyWith(
        scaffoldBackgroundColor: base.scaffoldBackgroundColor,
        colorScheme: base.colorScheme.copyWith(primary: accent),
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: colors.surface,
          foregroundColor: colors.onSurface,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          centerTitle: false,
          iconTheme: IconThemeData(color: accent, size: 20),
          titleTextStyle: base.textTheme.titleLarge?.copyWith(
            color: colors.onSurface,
          ),
        ),
        iconTheme: IconThemeData(color: accent, size: 20),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: colors.surface,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 16,
          ),
          border: inputBorder(colors.outline),
          enabledBorder: inputBorder(colors.outline),
          disabledBorder: inputBorder(colors.outline.withValues(alpha: 0.7)),
          focusedBorder: inputBorder(accent, 1.5),
          labelStyle: base.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
          floatingLabelStyle: TextStyle(
            color: accent,
            fontWeight: FontWeight.w600,
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            backgroundColor: accent,
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 48),
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            textStyle: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: accent,
            side: BorderSide(color: colors.outline),
            minimumSize: const Size(0, 46),
            shape: shape,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          ),
        ),
        listTileTheme: ListTileThemeData(
          iconColor: accent,
          tileColor: colors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadii.large),
            side: BorderSide(color: colors.outline),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          titleTextStyle: base.textTheme.bodyLarge?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w600,
          ),
          subtitleTextStyle: base.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
        dividerTheme: DividerThemeData(color: colors.outline, thickness: 1),
      ),
      child: Scaffold(appBar: appBar, body: body),
    );
  }
}

class LibraryRecordHeader extends StatelessWidget {
  const LibraryRecordHeader({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  final dynamic icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return AppSurface(
      margin: const EdgeInsets.only(bottom: 20),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(AppRadii.large),
            ),
            child: HugeIcon(icon: icon, size: 22, color: accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
