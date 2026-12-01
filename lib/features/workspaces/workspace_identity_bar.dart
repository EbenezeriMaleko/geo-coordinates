import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../auth/providers/auth_provider.dart';
import '../subscriptions/entitlement_provider.dart';
import 'workspace_provider.dart';
import 'organization_page.dart';
import 'company_members_page.dart';
import 'shared_data_page.dart';

class WorkspaceIdentityBar extends ConsumerWidget {
  const WorkspaceIdentityBar({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authSessionProvider);
    if (!session.isLoggedIn || !session.isVerified) {
      return const SizedBox.shrink();
    }
    final workspace = ref.watch(workspaceProvider);
    final platformAdmin = session.user?.role == 'admin';
    final capabilities = ref.watch(workspaceCapabilitiesProvider).asData?.value;
    final company = workspace.activeCompanyId != null;
    final colors = Theme.of(context).colorScheme;
    final accent = colors.primary;
    return Material(
      color: colors.surfaceContainerLow,
      child: Container(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: accent.withValues(alpha: .18)),
            left: BorderSide(color: accent, width: 3),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
        child: Row(
          children: [
            Expanded(
              child: PopupMenuButton<int>(
                enabled: !workspace.isLoading,
                tooltip: 'Switch workspace',
                onSelected: (id) async {
                  try {
                    await ref
                        .read(workspaceProvider.notifier)
                        .selectCompany(id == 0 ? null : id);
                  } catch (_) {
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Unable to switch workspace. Please retry.',
                          ),
                        ),
                      );
                    }
                  }
                },
                itemBuilder: (_) => [
                  if (!platformAdmin)
                    CheckedPopupMenuItem(
                      value: 0,
                      checked: !company,
                      child: const Text('Personal workspace'),
                    ),
                  for (final item in workspace.companies)
                    CheckedPopupMenuItem(
                      value: item.id,
                      checked: workspace.activeCompanyId == item.id,
                      child: Text(item.name),
                    ),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Icon(
                        company
                            ? Icons.business_outlined
                            : Icons.person_outline_rounded,
                        color: accent,
                        size: 22,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              company
                                  ? workspace.activeCompany?.name ??
                                        'Company workspace'
                                  : platformAdmin
                                  ? 'Platform administration'
                                  : 'My workspace',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(
                                    color: accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            Text(
                              company
                                  ? 'Company · ${companyRoleLabel(workspace.activeCompany?.role)}'
                                  : platformAdmin
                                  ? 'Select a company workspace'
                                  : 'Personal workspace',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                      if (workspace.isLoading)
                        const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      else
                        const Icon(Icons.expand_more_rounded, size: 20),
                    ],
                  ),
                ),
              ),
            ),
            if (company)
              PopupMenuButton<String>(
                tooltip: 'Company tools',
                enabled: !workspace.isLoading,
                icon: Icon(Icons.apps_rounded, color: accent, size: 22),
                onSelected: (value) => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => value == 'members'
                        ? const CompanyMembersPage()
                        : value == 'shared'
                        ? const SharedDataPage()
                        : value == 'teams'
                        ? const OrganizationPage(initialKind: 'teams')
                        : value == 'projects'
                        ? const OrganizationPage()
                        : const OrganizationPage(),
                  ),
                ),
                itemBuilder: (_) => [
                  if (canViewCompanyDirectory(
                    workspace,
                    session.user?.role,
                    capabilities,
                  ))
                    const PopupMenuItem(
                      value: 'members',
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.people_outline, size: 20),
                        title: Text('Company members'),
                      ),
                    ),
                  PopupMenuItem(
                    value: 'projects',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.folder_outlined, size: 20),
                      title: Text('Projects & Jobs'),
                    ),
                  ),
                  PopupMenuItem(
                    value: 'teams',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.groups_outlined, size: 20),
                      title: Text('Teams'),
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'shared',
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(Icons.link_outlined, size: 20),
                      title: Text('Shared Data'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
