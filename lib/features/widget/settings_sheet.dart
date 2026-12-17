import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../core/theme/app_tokens.dart';

/// Standard modal bottom sheet used across the app.
Future<T?> showAppSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    showDragHandle: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.large)),
    ),
    builder: builder,
  );
}

Future<T?> showPreferenceSheet<T>(BuildContext context, WidgetBuilder builder) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surface,
    showDragHandle: false,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (sheetContext) =>
        _PlainPreferenceStyle(child: Builder(builder: builder)),
  );
}

class _PlainPreferenceStyle extends InheritedWidget {
  const _PlainPreferenceStyle({required super.child});

  static bool enabled(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_PlainPreferenceStyle>() !=
      null;

  @override
  bool updateShouldNotify(_PlainPreferenceStyle oldWidget) => false;
}

/// Drag handle + icon + title (+ subtitle), then [child].
/// Pass [height] for tall sheets whose [child] is a scrolling list.
class SheetFrame extends StatelessWidget {
  const SheetFrame({
    super.key,
    required this.accent,
    required this.icon,
    required this.title,
    required this.child,
    this.subtitle,
    this.height,
    this.headerAction,
  });

  final Color accent;
  final dynamic icon;
  final String title;
  final String? subtitle;
  final Widget child;
  final double? height;
  final Widget? headerAction;

  @override
  Widget build(BuildContext context) {
    final plain = _PlainPreferenceStyle.enabled(context);
    final header = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (plain)
          Center(
            child: Container(
              width: 38,
              height: 4,
              margin: const EdgeInsets.only(top: 12, bottom: 18),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          )
        else
          const SizedBox(height: AppSpacing.xs),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (!plain)
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(AppRadii.large),
                  ),
                  alignment: Alignment.center,
                  child: HugeIcon(icon: icon, color: accent, size: 22),
                ),
              if (!plain) const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: Theme.of(context).textTheme.titleLarge),
                    if (subtitle != null && headerAction == null) ...[
                      const SizedBox(height: 3),
                      Text(
                        subtitle!,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (headerAction != null) ...[
                const SizedBox(width: AppSpacing.xs),
                headerAction!,
              ],
            ],
          ),
        ),
        if (headerAction != null && subtitle != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              3,
              AppSpacing.md,
              0,
            ),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                subtitle!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
      ],
    );

    if (height != null) {
      return SafeArea(
        top: false,
        child: SizedBox(
          height: height,
          child: Column(
            children: [
              header,
              Expanded(child: child),
            ],
          ),
        ),
      );
    }
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            header,
            child,
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}

/// Small coloured pill, e.g. "Valid here".
class SheetBadge extends StatelessWidget {
  const SheetBadge(this.text, {super.key, required this.fg, required this.bg});
  final String text;
  final Color fg;
  final Color bg;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      text,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: fg),
    ),
  );
}

/// Leading square showing an icon.
class SheetLeadingIcon extends StatelessWidget {
  const SheetLeadingIcon({
    super.key,
    required this.icon,
    required this.accent,
    this.selected = false,
  });
  final dynamic icon;
  final Color accent;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: selected ? 0.16 : 0.09),
      borderRadius: BorderRadius.circular(AppRadii.large),
    ),
    alignment: Alignment.center,
    child: HugeIcon(icon: icon, color: accent, size: 20),
  );
}

/// Leading square showing short text, e.g. "EN", "m", "ft".
class SheetLeadingText extends StatelessWidget {
  const SheetLeadingText(
    this.text, {
    super.key,
    required this.accent,
    this.selected = false,
  });
  final String text;
  final Color accent;
  final bool selected;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    decoration: BoxDecoration(
      color: accent.withValues(alpha: selected ? 0.16 : 0.09),
      borderRadius: BorderRadius.circular(AppRadii.large),
    ),
    alignment: Alignment.center,
    child: Text(
      text,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w500,
        color: accent,
      ),
    ),
  );
}

/// A selectable row: leading, title, optional subtitle and badges, radio on the right.
class SheetOptionTile extends StatelessWidget {
  const SheetOptionTile({
    super.key,
    required this.accent,
    required this.leading,
    required this.title,
    required this.selected,
    required this.onTap,
    this.subtitle,
    this.badges = const [],
  });

  final Color accent;
  final Widget leading;
  final String title;
  final String? subtitle;
  final bool selected;
  final List<Widget> badges;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final plain = _PlainPreferenceStyle.enabled(context);
    return Padding(
      padding: plain
          ? const EdgeInsets.symmetric(horizontal: 12)
          : const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(plain ? 8 : AppRadii.large),
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: plain
                ? const EdgeInsets.symmetric(horizontal: 8, vertical: 11)
                : const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: plain
                  ? Colors.transparent
                  : selected
                  ? accent.withValues(alpha: 0.06)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(plain ? 8 : AppRadii.large),
              border: Border.all(
                color: plain
                    ? Colors.transparent
                    : selected
                    ? accent
                    : Theme.of(context).colorScheme.outline,
                width: selected ? 1.6 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                leading,
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                          fontWeight: selected
                              ? FontWeight.w500
                              : FontWeight.w500,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 3),
                        Text(
                          subtitle!,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ],
                      if (badges.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 6, children: badges),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 24,
                  height: 24,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: selected ? accent : Colors.transparent,
                    border: Border.all(
                      color: selected
                          ? accent
                          : Theme.of(context).colorScheme.outline,
                      width: 2,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: selected
                      ? const HugeIcon(
                          icon: HugeIcons.strokeRoundedTick02,
                          color: Colors.white,
                          size: 14,
                        )
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Small section label used inside long sheets.
class SheetSectionLabel extends StatelessWidget {
  const SheetSectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(24, 14, 24, 8),
    child: Text(text, style: Theme.of(context).textTheme.labelLarge),
  );
}

/// Centered confirmation sheet. Pops `true` on confirm, `false` on cancel.
class ConfirmSheet extends StatelessWidget {
  const ConfirmSheet({
    super.key,
    required this.accent,
    required this.icon,
    required this.title,
    required this.body,
    required this.confirmLabel,
    required this.cancelLabel,
    this.destructive = false,
  });

  final Color accent;
  final dynamic icon;
  final String title;
  final String body;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? Theme.of(context).colorScheme.error : accent;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outline,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: 20),
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.10),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: HugeIcon(icon: icon, color: color, size: 26),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  confirmLabel,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(
                  cancelLabel,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
