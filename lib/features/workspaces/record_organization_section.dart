import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../core/network/api_client.dart';
import '../auth/providers/auth_provider.dart';
import '../land_map/providers/land_cloud_provider.dart';
import '../subscriptions/entitlement_provider.dart';
import '../widget/plan_access_lock.dart';
import 'field_job_link_picker.dart';
import 'workspace_provider.dart';

typedef RecordAssignmentQuery = ({int company, String record});

final recordAssignmentProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, RecordAssignmentQuery>((ref, query) async {
      final workspace = ref.watch(workspaceProvider);
      final session = ref.watch(authSessionProvider);
      if (workspace.activeCompanyId != query.company ||
          workspace.isLoading ||
          !session.isVerified) {
        throw Exception('Workspace changed. Reopen the record.');
      }
      final response = await ApiClient.getJson(
        '/organization/records/${query.record}/assignment',
        bearerToken: session.token,
      );
      if (response.statusCode != 200) {
        throw Exception('Record organization is unavailable.');
      }
      final body = jsonDecode(response.body) as Map;
      return Map<String, dynamic>.from(body['data'] as Map? ?? {});
    });

class RecordAssignmentService {
  const RecordAssignmentService();

  Future<void> save(
    String token,
    String record, {
    required bool team,
    required int? id,
  }) async {
    final response = await ApiClient.patchJson(
      '/organization/records/$record/assignment',
      bearerToken: token,
      body: {team ? 'company_team_id' : 'company_project_id': id},
    );
    if (response.statusCode >= 200 && response.statusCode < 300) return;

    final decoded = jsonDecode(response.body);
    throw Exception(
      decoded is Map
          ? decoded['message'] ?? 'Unable to save assignment.'
          : 'Unable to save assignment.',
    );
  }
}

final recordAssignmentServiceProvider = Provider<RecordAssignmentService>(
  (ref) => const RecordAssignmentService(),
);

class RecordOrganizationSection extends ConsumerStatefulWidget {
  const RecordOrganizationSection({
    super.key,
    required this.company,
    required this.record,
    required this.canManage,
    this.onChanged,
  });
  final int company;
  final String record;
  final bool canManage;
  final Future<void> Function()? onChanged;

  @override
  ConsumerState<RecordOrganizationSection> createState() =>
      _RecordOrganizationSectionState();
}

class _RecordOrganizationSectionState
    extends ConsumerState<RecordOrganizationSection> {
  bool busy = false;
  String? error;

  Future<void> change(bool team, {bool clear = false}) async {
    if (busy) return;
    final token = ref.read(authSessionProvider).token;
    int? id;
    if (!clear) {
      final selected = await Navigator.of(context).push<Map<String, dynamic>>(
        MaterialPageRoute(
          builder: (_) => FieldJobLinkPicker(
            company: widget.company,
            project: !team,
            team: team,
          ),
        ),
      );
      if (!mounted || selected == null) return;
      id = int.tryParse(selected['id'].toString());
      if (id == null) return;
    }
    if (!mounted ||
        widget.company != ref.read(workspaceProvider).activeCompanyId ||
        token != ref.read(authSessionProvider).token) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await ref
          .read(recordAssignmentServiceProvider)
          .save(token, widget.record, team: team, id: id);
      if (!mounted ||
          widget.company != ref.read(workspaceProvider).activeCompanyId ||
          token != ref.read(authSessionProvider).token) {
        return;
      }
      ref.invalidate(
        recordAssignmentProvider((
          company: widget.company,
          record: widget.record,
        )),
      );
      await widget.onChanged?.call();
    } catch (failure) {
      if (mounted) {
        setState(
          () => error = failure.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    if (workspace.activeCompanyId != widget.company || workspace.isLoading) {
      return const SizedBox.shrink();
    }
    final query = (company: widget.company, record: widget.record);
    final assignment = ref.watch(recordAssignmentProvider(query));
    final permissions = ref.watch(workspacePermissionsProvider).asData?.value;
    final features = ref.watch(entitlementProvider).asData?.value;
    final remoteManage = ref
        .watch(remoteLandDetailProvider(widget.record))
        .asData
        ?.value
        .canManage;
    final recordManage = widget.canManage && remoteManage == true;
    final organizationManage = permissions?['organization.manage'];
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              HugeIcon(
                icon: HugeIcons.strokeRoundedFolder01,
                size: 17,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Project and team',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                IconButton(
                  tooltip: 'Refresh assignment',
                  visualDensity: VisualDensity.compact,
                  onPressed: () =>
                      ref.invalidate(recordAssignmentProvider(query)),
                  icon: HugeIcon(
                    icon: HugeIcons.strokeRoundedRefresh,
                    size: 17,
                    color: colors.primary,
                  ),
                ),
            ],
          ),
          const Divider(height: 20),
          assignment.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 14),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (_, _) => _OrganizationMessage(
              message: 'Project and team assignments are unavailable.',
              actionLabel: 'Retry',
              onAction: () => ref.invalidate(recordAssignmentProvider(query)),
            ),
            data: (data) => Column(
              children: [
                for (final team in [false, true]) ...[
                  Builder(
                    builder: (context) {
                      final kind = team ? 'team' : 'project';
                      final assigned = data['company_${kind}_id'] != null;
                      final organizationFeature =
                          features?['company.${team ? 'teams' : 'projects'}'];
                      final recordFeature = features?['land.view_and_edit'];
                      final writable =
                          recordManage &&
                          organizationManage == true &&
                          organizationFeature?.allowed == true &&
                          recordFeature?.allowed == true;
                      final planRestricted =
                          recordManage &&
                          organizationManage == true &&
                          (organizationFeature?.allowed == false ||
                              recordFeature?.allowed == false);
                      return _AssignmentRow(
                        team: team,
                        name:
                            data['${kind}_name']?.toString() ??
                            (assigned
                                ? 'Unavailable $kind'
                                : 'No $kind assigned'),
                        archived: data['${kind}_archived'] == true,
                        assigned: assigned,
                        writable: writable,
                        planRestricted: planRestricted,
                        busy: busy,
                        onAssign: () => change(team),
                        onClear: () => change(team, clear: true),
                      );
                    },
                  ),
                  if (!team) Divider(height: 20, color: colors.outlineVariant),
                ],
              ],
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            _OrganizationMessage(message: error!, error: true),
          ],
        ],
      ),
    );
  }
}

class _AssignmentRow extends StatelessWidget {
  const _AssignmentRow({
    required this.team,
    required this.name,
    required this.archived,
    required this.assigned,
    required this.writable,
    required this.planRestricted,
    required this.busy,
    required this.onAssign,
    required this.onClear,
  });

  final bool team;
  final String name;
  final bool archived;
  final bool assigned;
  final bool writable;
  final bool planRestricted;
  final bool busy;
  final VoidCallback onAssign;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final kind = team ? 'team' : 'project';
    final colors = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(9),
          ),
          child: HugeIcon(
            icon: team
                ? HugeIcons.strokeRoundedUserGroup
                : HugeIcons.strokeRoundedFolder01,
            size: 18,
            color: colors.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                team ? 'Team' : 'Project',
                style: TextStyle(fontSize: 11, color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 2),
              Text(
                name,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: assigned ? FontWeight.w600 : FontWeight.w400,
                  color: assigned ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
              if (archived)
                Text(
                  'Archived $kind',
                  style: const TextStyle(
                    fontSize: 10,
                    color: Color(0xFFB45309),
                  ),
                ),
            ],
          ),
        ),
        if (writable)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (assigned)
                IconButton(
                  tooltip: 'Unassign $kind',
                  visualDensity: VisualDensity.compact,
                  onPressed: busy ? null : onClear,
                  icon: const HugeIcon(
                    icon: HugeIcons.strokeRoundedCancel01,
                    size: 17,
                  ),
                ),
              IconButton(
                tooltip: 'Assign $kind',
                visualDensity: VisualDensity.compact,
                onPressed: busy ? null : onAssign,
                icon: const HugeIcon(
                  icon: HugeIcons.strokeRoundedEdit02,
                  size: 17,
                ),
              ),
            ],
          )
        else if (planRestricted)
          PlanAccessLock(
            locked: true,
            child: IconButton(
              tooltip: 'Assignment requires plan access',
              onPressed: () {},
              icon: const HugeIcon(
                icon: HugeIcons.strokeRoundedEdit02,
                size: 17,
              ),
            ),
          ),
      ],
    );
  }
}

class _OrganizationMessage extends StatelessWidget {
  const _OrganizationMessage({
    required this.message,
    this.actionLabel,
    this.onAction,
    this.error = false,
  });

  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final color = error
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.onSurfaceVariant;
    return Row(
      children: [
        HugeIcon(
          icon: error
              ? HugeIcons.strokeRoundedAlertCircle
              : HugeIcons.strokeRoundedInformationCircle,
          size: 18,
          color: color,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(message, style: TextStyle(fontSize: 12, color: color)),
        ),
        if (actionLabel != null && onAction != null)
          TextButton(onPressed: onAction, child: Text(actionLabel!)),
      ],
    );
  }
}
