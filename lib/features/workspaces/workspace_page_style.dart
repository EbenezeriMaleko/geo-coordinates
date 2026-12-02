import 'package:flutter/material.dart';

class WorkspaceScaffold extends StatelessWidget {
  const WorkspaceScaffold({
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
    final dark = base.brightness == Brightness.dark;
    final navy = dark ? base.colorScheme.primary : const Color(0xFF001F3F);
    final border = dark ? base.colorScheme.outline : const Color(0xFFE2E7ED);
    final surface = dark ? base.colorScheme.surface : Colors.white;
    final foreground = dark
        ? base.colorScheme.onSurface
        : const Color(0xFF17212F);
    final muted = dark
        ? base.colorScheme.onSurfaceVariant
        : const Color(0xFF667085);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(8),
    );
    final theme = base.copyWith(
      scaffoldBackgroundColor: dark
          ? base.scaffoldBackgroundColor
          : Colors.white,
      colorScheme: base.colorScheme.copyWith(
        primary: navy,
        onPrimary: dark ? base.colorScheme.onPrimary : Colors.white,
        surface: surface,
        onSurface: foreground,
        onSurfaceVariant: muted,
      ),
      appBarTheme: base.appBarTheme.copyWith(
        backgroundColor: surface,
        foregroundColor: foreground,
        iconTheme:
            base.appBarTheme.iconTheme?.copyWith(color: foreground) ??
            IconThemeData(color: foreground),
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: base.textTheme.titleMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w500,
          fontSize: 18,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: dark
            ? base.colorScheme.surfaceContainerHighest
            : const Color(0xFFF8FAFC),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 14,
        ),
        labelStyle: base.textTheme.bodyMedium?.copyWith(color: muted),
        hintStyle: base.textTheme.bodyMedium?.copyWith(color: muted),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: navy, width: 1.5),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: navy,
          foregroundColor: dark ? base.colorScheme.onPrimary : Colors.white,
          minimumSize: const Size(0, 46),
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
          shape: shape,
          textStyle: base.textTheme.labelLarge?.copyWith(
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: navy,
          side: BorderSide(color: border),
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: shape,
        ),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1),
      listTileTheme: ListTileThemeData(
        iconColor: navy,
        titleTextStyle: base.textTheme.bodyMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w500,
        ),
        subtitleTextStyle: base.textTheme.bodySmall?.copyWith(
          color: muted,
          height: 1.5,
        ),
        minLeadingWidth: 24,
        horizontalTitleGap: 12,
      ),
    );
    return Theme(
      data: theme,
      child: Scaffold(appBar: appBar, body: body),
    );
  }
}
