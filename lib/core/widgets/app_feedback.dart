import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import '../theme/app_tokens.dart';

enum AppFeedbackType { success, error, warning, info }

class AppFeedback {
  const AppFeedback._();

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> success(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) => show(
    context,
    message,
    type: AppFeedbackType.success,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> error(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) => show(
    context,
    message,
    type: AppFeedbackType.error,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> warning(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) => show(
    context,
    message,
    type: AppFeedbackType.warning,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> info(
    BuildContext context,
    String message, {
    String? actionLabel,
    VoidCallback? onAction,
  }) => show(
    context,
    message,
    type: AppFeedbackType.info,
    actionLabel: actionLabel,
    onAction: onAction,
  );

  static ScaffoldFeatureController<SnackBar, SnackBarClosedReason> show(
    BuildContext context,
    String message, {
    AppFeedbackType type = AppFeedbackType.info,
    String? actionLabel,
    VoidCallback? onAction,
    Duration? duration,
  }) {
    final messenger = ScaffoldMessenger.of(context);
    final colors = _FeedbackColors.forType(type);
    messenger.hideCurrentSnackBar();
    return messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(AppSpacing.md),
        padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
        duration:
            duration ??
            (type == AppFeedbackType.error
                ? const Duration(seconds: 6)
                : const Duration(seconds: 4)),
        backgroundColor: colors.strong,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadii.large),
        ),
        content: Semantics(
          liveRegion: true,
          child: Row(
            children: [
              HugeIcon(icon: _icon(type), color: colors.onStrong, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  message,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: colors.onStrong,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(width: AppSpacing.xs),
                TextButton(
                  onPressed: () {
                    messenger.hideCurrentSnackBar();
                    onAction();
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onStrong,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: Text(actionLabel),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  static List<List<dynamic>> _icon(AppFeedbackType type) => switch (type) {
    AppFeedbackType.success => HugeIcons.strokeRoundedCheckmarkCircle02,
    AppFeedbackType.error => HugeIcons.strokeRoundedAlertCircle,
    AppFeedbackType.warning => HugeIcons.strokeRoundedAlert02,
    AppFeedbackType.info => HugeIcons.strokeRoundedInformationCircle,
  };
}

class AppFeedbackBanner extends StatelessWidget {
  const AppFeedbackBanner({
    super.key,
    required this.message,
    this.type = AppFeedbackType.info,
    this.title,
    this.actionLabel,
    this.onAction,
    this.onDismiss,
  });

  final String message;
  final String? title;
  final AppFeedbackType type;
  final String? actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = _FeedbackColors.forType(
      type,
      dark: Theme.of(context).brightness == Brightness.dark,
    );
    return Semantics(
      liveRegion: type == AppFeedbackType.error,
      container: true,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: colors.soft,
          borderRadius: BorderRadius.circular(AppRadii.large),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            HugeIcon(
              icon: AppFeedback._icon(type),
              color: colors.strong,
              size: 20,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (title != null) ...[
                    Text(
                      title!,
                      style: Theme.of(
                        context,
                      ).textTheme.titleSmall?.copyWith(color: colors.text),
                    ),
                    const SizedBox(height: AppSpacing.xxs),
                  ],
                  Text(
                    message,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: colors.text),
                  ),
                  if (actionLabel != null && onAction != null) ...[
                    const SizedBox(height: AppSpacing.xs),
                    TextButton(
                      onPressed: onAction,
                      style: TextButton.styleFrom(
                        foregroundColor: colors.strong,
                        padding: EdgeInsets.zero,
                        minimumSize: const Size(44, 36),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: Text(actionLabel!),
                    ),
                  ],
                ],
              ),
            ),
            if (onDismiss != null)
              IconButton(
                tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                onPressed: onDismiss,
                color: colors.strong,
                icon: const HugeIcon(
                  icon: HugeIcons.strokeRoundedCancel01,
                  size: 18,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _FeedbackColors {
  const _FeedbackColors({
    required this.strong,
    required this.onStrong,
    required this.soft,
    required this.border,
    required this.text,
  });

  final Color strong;
  final Color onStrong;
  final Color soft;
  final Color border;
  final Color text;

  static _FeedbackColors forType(
    AppFeedbackType type, {
    bool dark = false,
  }) {
    if (dark) {
      return switch (type) {
        AppFeedbackType.success => const _FeedbackColors(
          strong: Color(0xFF4ADE80),
          onStrong: Colors.white,
          soft: Color(0xFF12352A),
          border: Color(0xFF205D43),
          text: Color(0xFFD1FAE5),
        ),
        AppFeedbackType.error => const _FeedbackColors(
          strong: Color(0xFFFF7B72),
          onStrong: Colors.white,
          soft: Color(0xFF3A1D1D),
          border: Color(0xFF6F2B2B),
          text: Color(0xFFFFE4E1),
        ),
        AppFeedbackType.warning => const _FeedbackColors(
          strong: Color(0xFFFBBF24),
          onStrong: Colors.white,
          soft: Color(0xFF352A12),
          border: Color(0xFF71551F),
          text: Color(0xFFFDE7B0),
        ),
        AppFeedbackType.info => const _FeedbackColors(
          strong: Color(0xFF60A5FA),
          onStrong: Colors.white,
          soft: Color(0xFF182B43),
          border: Color(0xFF2D4F79),
          text: Color(0xFFD6E8FF),
        ),
      };
    }

    return switch (type) {
      AppFeedbackType.success => const _FeedbackColors(
        strong: Color(0xFF16794A),
        onStrong: Colors.white,
        soft: Color(0xFFE9F7F0),
        border: Color(0xFFA9D9C1),
        text: Color(0xFF0F5132),
      ),
      AppFeedbackType.error => const _FeedbackColors(
        strong: Color(0xFFB42318),
        onStrong: Colors.white,
        soft: Color(0xFFFFEEEE),
        border: Color(0xFFF0B4AF),
        text: Color(0xFF842029),
      ),
      AppFeedbackType.warning => const _FeedbackColors(
        strong: Color(0xFF8A5700),
        onStrong: Colors.white,
        soft: Color(0xFFFFF6DF),
        border: Color(0xFFE8CB83),
        text: Color(0xFF664000),
      ),
      AppFeedbackType.info => const _FeedbackColors(
        strong: Color(0xFF175CD3),
        onStrong: Colors.white,
        soft: Color(0xFFEEF4FF),
        border: Color(0xFFB2CCFF),
        text: Color(0xFF1849A9),
      ),
    };
  }
}
