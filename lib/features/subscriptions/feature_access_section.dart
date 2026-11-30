import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import 'plans_catalog.dart';
import 'entitlement_provider.dart';
import '../auth/providers/auth_provider.dart';
import '../workspaces/workspace_provider.dart';

class FeatureAccessSection extends ConsumerStatefulWidget {
  const FeatureAccessSection({super.key});

  @override
  ConsumerState<FeatureAccessSection> createState() =>
      _FeatureAccessSectionState();

  static String status(FeatureDecision decision) {
    if (decision.allowed) return 'Available';
    return switch (decision.reason) {
      'company_role_forbidden' => 'Restricted by company role',
      'feature_unavailable' ||
      'feature_not_configured' ||
      'unknown_feature' => 'Not available yet',
      'company_workspace_required' => 'Company workspace required',
      'company_subscription_expired' => 'Company plan ended',
      'company_membership_inactive' => 'Company access inactive',
      _ => 'Plan access required',
    };
  }
}

class _FeatureAccessSectionState extends ConsumerState<FeatureAccessSection> {
  (String?, int?)? _scope;
  Map<String, FeatureDecision>? _lastFeatures;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider);
    final workspace = ref.watch(workspaceProvider);
    final scope = (session.token, workspace.activeCompanyId);
    if (_scope != scope) {
      _scope = scope;
      _lastFeatures = null;
    }

    final access = ref.watch(entitlementProvider);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 24),
        Text('Feature access', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        access.when(
          loading: () => _lastFeatures == null
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      SizedBox(width: 12),
                      Expanded(child: Text('Checking workspace access...')),
                    ],
                  ),
                )
              : _featureRows(context, theme, _lastFeatures!),
          error: (_, _) => Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Access could not be verified. This does not mean your features are locked.',
              ),
              TextButton.icon(
                onPressed: () {
                  ref.invalidate(workspaceAccessSnapshotProvider);
                  ref.invalidate(entitlementProvider);
                },
                icon: const HugeIcon(
                  icon: HugeIcons.strokeRoundedRefresh,
                  size: 18,
                ),
                label: const Text('Retry access check'),
              ),
            ],
          ),
          data: (features) {
            _lastFeatures = features;
            return _featureRows(context, theme, features);
          },
        ),
      ],
    );
  }

  Widget _featureRows(
    BuildContext context,
    ThemeData theme,
    Map<String, FeatureDecision> features,
  ) {
    if (features.isEmpty) {
      return const Text('No feature policies are configured yet.');
    }
    final entries = features.entries.toList()
      ..sort((a, b) => a.value.name.compareTo(b.value.name));
    return Column(
      children: entries.map((entry) {
        final decision = entry.value;
        final label = FeatureAccessSection.status(decision);
        final canViewPlans =
            !decision.allowed &&
            (label == 'Plan access required' || label == 'Company plan ended');
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(vertical: 4),
          leading: HugeIcon(
            icon: decision.allowed
                ? HugeIcons.strokeRoundedCheckmarkCircle02
                : HugeIcons.strokeRoundedLock,
            size: 21,
            color: decision.allowed
                ? theme.colorScheme.primary
                : theme.colorScheme.onSurfaceVariant,
          ),
          title: Text(
            decision.name,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          subtitle: Text(
            label,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          trailing: canViewPlans
              ? TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => const PlansCatalogPage(),
                    ),
                  ),
                  child: const Text('View plans'),
                )
              : null,
        );
      }).toList(),
    );
  }
}
