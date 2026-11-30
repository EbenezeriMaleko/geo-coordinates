import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../auth/models/auth_models.dart';
import '../../auth/providers/auth_provider.dart';
import '../../auth/ui/account_page.dart';
import '../../auth/ui/device_sessions_page.dart';
import '../../../core/localization/app_localizations.dart';
import '../../notifications/ui/notifications_page.dart';
import '../../subscriptions/entitlement_provider.dart';
import '../../workspaces/company_create_page.dart';
import '../../workspaces/company_invitations_page.dart';
import '../../workspaces/company_members_page.dart';
import '../../workspaces/field_jobs_page.dart';
import '../../workspaces/organization_page.dart';
import '../../workspaces/shared_data_page.dart';
import '../../workspaces/workspace_provider.dart';
import '../../widget/profile_widget.dart';
import '../../widget/plan_summary_cards.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_layout.dart';
import '../../widget/settings_sheet.dart';

class ProfilePage extends ConsumerStatefulWidget {
  const ProfilePage({super.key});

  @override
  ConsumerState<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends ConsumerState<ProfilePage> {
  // One accent per workspace. Everything on this page uses it.
  static const Color _personalAccent = Color(0xFF001F3F);
  static const Color _companyAccent = Color(0xFF001F3F);

  Color _accentFor(bool isCompany) =>
      isCompany ? _companyAccent : _personalAccent;

  void _push(Widget page) {
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: (_) => page));
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider);
    final workspace = ref.watch(workspaceProvider);
    final capabilities = ref.watch(workspaceCapabilitiesProvider).asData?.value;
    final l10n = context.l10n;
    final baseTheme = Theme.of(context);
    final verified = session.isLoggedIn && session.isVerified;
    final platformAdmin = session.user?.role == 'admin';
    final isCompany = workspace.activeCompanyId != null;
    final accent = baseTheme.brightness == Brightness.dark
        ? baseTheme.colorScheme.primary
        : _accentFor(isCompany);

    // Wrapping the page in this Theme makes every child use one accent color.
    return Theme(
      data: baseTheme.copyWith(
        colorScheme: baseTheme.colorScheme.copyWith(primary: accent),
      ),
      child: ColoredBox(
        color: baseTheme.scaffoldBackgroundColor,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            _ProfileHeader(
              session: session,
              workspaceLabel: verified
                  ? platformAdmin && !isCompany
                        ? 'Platform administration'
                        : workspace.label
                  : null,
              isCompany: isCompany,
              onAvatarTap: () => _push(const AccountPage()),
              onWorkspaceTap: _showWorkspaceSelector,
            ),

            if (verified &&
                canUseRecordWorkspace(
                  session.user?.role,
                  workspace.activeCompanyId,
                ))
              const PlanSummaryCard(),

            // ── Account ────────────────────────────────────────
            ProfileSection(
              title: l10n.t('Account'),
              children: [
                ProfileTile(
                  icon: HugeIcons.strokeRoundedUser,
                  title: l10n.t('Account'),
                  subtitle: session.isLoggedIn
                      ? 'Manage your profile and sign-in details'
                      : l10n.t(
                          'Sign in only when you want to sync data to the server.',
                        ),
                  onTap: () => _push(const AccountPage()),
                ),
                if (session.isLoggedIn)
                  ProfileTile(
                    icon: HugeIcons.strokeRoundedSmartPhone01,
                    title: 'Signed-in devices',
                    subtitle: 'Review sessions and sign out other devices',
                    onTap: () => _push(const DeviceSessionsPage()),
                  ),
                if (verified)
                  ProfileTile(
                    icon: HugeIcons.strokeRoundedNotification01,
                    title: 'Notifications',
                    subtitle: 'View announcements and manage mobile alerts',
                    onTap: () => _push(const NotificationsPage()),
                  ),
              ],
            ),

            // ── Companies ──────────────────────────────────────
            if (verified)
              ProfileSection(
                title: l10n.t('Companies'),
                children: [
                  ProfileTile(
                    icon: HugeIcons.strokeRoundedMail01,
                    title: 'Company invitations',
                    subtitle: 'Review invitations to join a company',
                    onTap: () => _push(const CompanyInvitationsPage()),
                  ),
                  ProfileTile(
                    icon: HugeIcons.strokeRoundedAddCircle,
                    title: 'Create company',
                    subtitle: 'Create a company workspace you own',
                    onTap: _createCompany,
                  ),
                ],
              ),

            // ── Active company ─────────────────────────────────
            if (verified && isCompany)
              ProfileSection(
                title: workspace.activeCompany?.name ?? 'Company',
                children: [
                  if (canViewCompanyDirectory(
                    workspace,
                    session.user?.role,
                    capabilities,
                  ))
                    ProfileTile(
                      icon: HugeIcons.strokeRoundedUserGroup,
                      title: 'Company members',
                      subtitle: 'Members and pending invitations',
                      onTap: () => _push(const CompanyMembersPage()),
                    ),
                  ProfileTile(
                    icon: HugeIcons.strokeRoundedFolder01,
                    title: 'Projects & Teams',
                    subtitle: 'Company projects and team members',
                    onTap: () => _push(const OrganizationPage()),
                  ),
                  ProfileTile(
                    icon: HugeIcons.strokeRoundedTask01,
                    title: 'Field jobs',
                    subtitle: 'Company assignments and progress',
                    onTap: () => _push(const FieldJobsPage()),
                  ),
                  ProfileTile(
                    icon: HugeIcons.strokeRoundedLink01,
                    title: 'Shared Data',
                    subtitle: 'Team shares and company data exchange',
                    onTap: () => _push(const SharedDataPage()),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _createCompany() async {
    final token = ref.read(authSessionProvider).token;
    final company = await Navigator.of(context).push<CompanyWorkspace>(
      MaterialPageRoute(builder: (_) => const CompanyCreatePage()),
    );
    if (!mounted ||
        company == null ||
        token != ref.read(authSessionProvider).token) {
      return;
    }
    final error = ref.read(workspaceProvider).error;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          error == null
              ? 'Company created. Select it from Workspace when ready.'
              : 'Company created. Refresh your workspace list to see it.',
        ),
      ),
    );
  }

  Widget _workspaceOption({
    required BuildContext context,
    required bool selected,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    // Same accent as the page, not the app theme primary.
    final scheme = Theme.of(context).colorScheme;
    final accent = Theme.of(context).brightness == Brightness.dark
        ? scheme.primary
        : _accentFor(ref.read(workspaceProvider).activeCompanyId != null);
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: selected
              ? accent.withValues(alpha: 0.1)
              : scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(12),
        ),
        child: HugeIcon(
          size: 20,
          icon: title == context.l10n.t('Personal workspace')
              ? HugeIcons.strokeRoundedUser
              : HugeIcons.strokeRoundedBuilding03,
          color: selected ? accent : scheme.onSurfaceVariant,
        ),
      ),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text(
        subtitle,
        style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
      ),
      trailing: selected
          ? HugeIcon(
              icon: HugeIcons.strokeRoundedCheckmarkCircle02,
              color: accent,
              size: 20,
            )
          : null,
      onTap: onTap,
    );
  }

  Future<void> _showWorkspaceSelector() async {
    ref.read(workspaceProvider.notifier).refresh();
    if (!mounted) return;

    await showPreferenceSheet<void>(
      context,
      (sheetContext) => Consumer(
        builder: (context, ref, _) {
          final workspace = ref.watch(workspaceProvider);
          final platformAdmin =
              ref.watch(authSessionProvider).user?.role == 'admin';
          final theme = Theme.of(context);
          return SheetFrame(
            accent: theme.colorScheme.primary,
            icon: HugeIcons.strokeRoundedBuilding03,
            title: context.l10n.t('Choose workspace'),
            subtitle: context.l10n.t(
              'Personal records and each company workspace stay separate.',
            ),
            height: MediaQuery.sizeOf(context).height * 0.72,
            child: Column(
              children: [
                Align(
                  alignment: Alignment.centerRight,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: IconButton(
                      tooltip: context.l10n.t('Refresh'),
                      onPressed: workspace.isLoading
                          ? null
                          : () =>
                                ref.read(workspaceProvider.notifier).refresh(),
                      icon: const HugeIcon(
                        icon: HugeIcons.strokeRoundedRefresh,
                        size: 18,
                      ),
                    ),
                  ),
                ),
                if (workspace.isLoading)
                  AppLoadingState(label: context.l10n.t('Loading...')),
                if (workspace.error != null)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: AppFeedbackBanner(
                      type: AppFeedbackType.error,
                      message:
                          'Unable to refresh workspace access. Check your connection and retry.',
                    ),
                  ),
                if (!workspace.isLoading)
                  Flexible(
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        if (!platformAdmin)
                          _workspaceOption(
                            context: context,
                            selected: workspace.activeCompanyId == null,
                            title: context.l10n.t('Personal workspace'),
                            subtitle: context.l10n.t('Your individual records'),
                            onTap: () async {
                              await ref
                                  .read(workspaceProvider.notifier)
                                  .selectCompany(null);
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                            },
                          ),
                        ...workspace.companies.map(
                          (company) => _workspaceOption(
                            context: context,
                            selected: workspace.activeCompanyId == company.id,
                            title: company.name,
                            subtitle: companyRoleLabel(company.role),
                            onTap: () async {
                              await ref
                                  .read(workspaceProvider.notifier)
                                  .selectCompany(company.id);
                              if (sheetContext.mounted) {
                                Navigator.of(sheetContext).pop();
                              }
                            },
                          ),
                        ),
                        if (workspace.companies.isEmpty)
                          AppEmptyState(
                            icon: HugeIcons.strokeRoundedBuilding03,
                            title: context.l10n.t('No company workspace'),
                            message: context.l10n.t(
                              'No company workspace is available for this account.',
                            ),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Centered avatar, name below it, email, and a workspace chip.
class _ProfileHeader extends StatelessWidget {
  final AuthSession session;
  final String? workspaceLabel;
  final bool isCompany;
  final VoidCallback onAvatarTap;
  final VoidCallback onWorkspaceTap;

  const _ProfileHeader({
    required this.session,
    required this.workspaceLabel,
    required this.isCompany,
    required this.onAvatarTap,
    required this.onWorkspaceTap,
  });

  String _initials(String name, String email) {
    final source = name.trim().isNotEmpty ? name.trim() : email.trim();
    if (source.isEmpty) return '?';
    final parts = source.split(RegExp(r'\s+'));
    if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
    return source[0].toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final user = session.user;
    final name = user?.name.trim() ?? '';
    final email = user?.email.trim() ?? '';
    final signedIn = session.isLoggedIn;

    return Container(
      color: scheme.surface,
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 28, 20, 22),
      child: Column(
        children: [
          GestureDetector(
            onTap: onAvatarTap,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                CircleAvatar(
                  radius: 46,
                  backgroundColor: accent.withValues(alpha: 0.12),
                  child: signedIn
                      ? Text(
                          _initials(name, email),
                          style: TextStyle(
                            color: accent,
                            fontSize: 30,
                            fontWeight: FontWeight.w700,
                          ),
                        )
                      : HugeIcon(
                          icon: HugeIcons.strokeRoundedUser,
                          color: accent,
                          size: 38,
                        ),
                ),
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: accent,
                      shape: BoxShape.circle,
                      border: Border.all(color: scheme.surface, width: 2),
                    ),
                    child: const HugeIcon(
                      icon: HugeIcons.strokeRoundedPencilEdit02,
                      size: 13,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            signedIn ? (name.isNotEmpty ? name : email) : 'Not signed in',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            signedIn
                ? (name.isNotEmpty ? email : 'Signed in')
                : 'Tap the picture to sign in and sync your data',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
          ),
          if (workspaceLabel != null) ...[
            const SizedBox(height: 14),
            InkWell(
              onTap: onWorkspaceTap,
              borderRadius: BorderRadius.circular(20),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    HugeIcon(
                      icon: isCompany
                          ? HugeIcons.strokeRoundedBuilding03
                          : HugeIcons.strokeRoundedUser,
                      size: 15,
                      color: accent,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        workspaceLabel!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: accent,
                        ),
                      ),
                    ),
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedArrowDown01,
                      size: 18,
                      color: accent,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
