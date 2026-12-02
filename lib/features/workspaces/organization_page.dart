import '../widget/plan_access_lock.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../core/network/api_client.dart';
import '../auth/providers/auth_provider.dart';
import '../widget/app_backarrow.dart'; // adjust to your file name/path
import 'workspace_provider.dart';
import 'workspace_page_style.dart';
import '../subscriptions/entitlement_provider.dart';
import 'team_member_picker.dart';
import 'field_jobs_page.dart';
import 'projects_jobs_tabs.dart';

const Color _accent = Color(0xFF001F3F); // company accent

typedef OrganizationQuery = ({
  String kind,
  String search,
  String status,
  int page,
  int? team,
});

final organizationPageProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, OrganizationQuery>((ref, query) async {
      final workspace = ref.watch(workspaceProvider);
      final session = ref.watch(authSessionProvider);
      if (workspace.activeCompanyId == null ||
          workspace.isLoading ||
          !session.isVerified) {
        throw Exception('Select an available company workspace.');
      }
      final response = await ApiClient.getJson(
        query.team == null
            ? '/organization/${query.kind}'
            : '/organization/teams/${query.team}/members',
        bearerToken: session.token,
        queryParameters: {
          'page': query.page,
          if (query.team == null) ...{
            'search': query.search,
            'status': query.status,
          },
        },
        tag: 'organization_read',
      );
      if (response.statusCode == 503) {
        throw Exception(
          'Projects and teams are not available on this server yet.',
        );
      }
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Unable to load company information. Please retry.');
      }
      final body = jsonDecode(response.body);
      if (body is! Map || body['data'] is! Map) {
        throw Exception('Unexpected server response.');
      }
      return Map<String, dynamic>.from(body['data'] as Map);
    });

class OrganizationPage extends ConsumerStatefulWidget {
  const OrganizationPage({
    super.key,
    this.teamId,
    this.teamName,
    this.initialKind = 'projects',
  }) : assert(initialKind == 'projects' || initialKind == 'teams');
  final int? teamId;
  final String? teamName;
  final String initialKind;
  @override
  ConsumerState<OrganizationPage> createState() => _OrganizationPageState();
}

class _OrganizationPageState extends ConsumerState<OrganizationPage> {
  String kind = 'projects';
  String search = '';
  String status = 'active';
  int page = 1;
  Timer? debounce;
  final controller = TextEditingController();
  bool removingMember = false;

  @override
  void initState() {
    super.initState();
    kind = widget.initialKind;
  }

  // ── Logic (unchanged apart from the confirmation UI) ──────────

  Future<void> setTeamLeader(OrganizationQuery query, int? membershipId) async {
    final company = ref.read(workspaceProvider).activeCompanyId;
    final token = ref.read(authSessionProvider).token;
    if (company == null || widget.teamId == null || removingMember) return;
    setState(() => removingMember = true);
    try {
      if (company != ref.read(workspaceProvider).activeCompanyId ||
          token != ref.read(authSessionProvider).token) {
        throw Exception('Workspace or session changed. Please retry.');
      }
      final response = await ApiClient.patchJson(
        '/organization/teams/${widget.teamId}',
        bearerToken: token,
        body: {'leader_membership_id': membershipId},
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        final body = jsonDecode(response.body);
        throw Exception(
          body is Map
              ? body['message'] ?? 'Unable to update team lead.'
              : 'Unable to update team lead.',
        );
      }
      if (!mounted ||
          company != ref.read(workspaceProvider).activeCompanyId ||
          token != ref.read(authSessionProvider).token) {
        return;
      }
      ref.invalidate(organizationPageProvider(query));
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Team lead updated.')));
    } catch (failure) {
      if (mounted &&
          company == ref.read(workspaceProvider).activeCompanyId &&
          token == ref.read(authSessionProvider).token) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failure.toString().replaceFirst('Exception: ', '')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => removingMember = false);
    }
  }

  Future<void> removeMember(OrganizationQuery query, Map member) async {
    final company = ref.read(workspaceProvider).activeCompanyId;
    final token = ref.read(authSessionProvider).token;
    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _ConfirmSheet(
        icon: HugeIcons.strokeRoundedUserRemove01,
        destructive: true,
        title: 'Remove team member?',
        body:
            '${member['name'] ?? 'This member'} will leave this team. Their company membership and records stay unchanged.',
        confirmLabel: 'Remove from team',
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => removingMember = true);
    try {
      if (company != ref.read(workspaceProvider).activeCompanyId ||
          token != ref.read(authSessionProvider).token) {
        throw Exception('Workspace or session changed. Please retry.');
      }
      final response = await ApiClient.deleteJson(
        '/organization/teams/${widget.teamId}/members/${member['id']}',
        bearerToken: token,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          'Unable to remove this member. Refresh and check company access.',
        );
      }
      if (!mounted) return;
      ref.invalidate(organizationPageProvider(query));
      setState(() => page = 1);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Member removed from team.')));
    } catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(failure.toString().replaceFirst('Exception: ', '')),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => removingMember = false);
    }
  }

  InputDecoration _fieldDecoration(String label) {
    OutlineInputBorder border([BorderSide side = BorderSide.none]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: side,
        );
    final colors = Theme.of(context).colorScheme;
    return InputDecoration(
      labelText: label,
      filled: true,
      fillColor: colors.onSurface.withValues(alpha: 0.06),
      labelStyle: TextStyle(fontSize: 14, color: colors.onSurfaceVariant),
      floatingLabelStyle: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: colors.primary,
      ),
      border: border(),
      enabledBorder: border(),
      focusedBorder: border(BorderSide(color: colors.primary, width: 1.6)),
      errorBorder: border(BorderSide(color: colors.error)),
      focusedErrorBorder: border(BorderSide(color: colors.error, width: 1.6)),
    );
  }

  Future<void> editItem(
    OrganizationQuery query, {
    Map? item,
    bool? archive,
  }) async {
    final company = ref.read(workspaceProvider).activeCompanyId;
    final token = ref.read(authSessionProvider).token;
    final name = TextEditingController(text: item?['name']?.toString() ?? '');
    final description = TextEditingController(
      text: item?['description']?.toString() ?? '',
    );
    var busy = false;
    String? error;
    final form = GlobalKey<FormState>();
    final navigator = Navigator.of(context, rootNavigator: true);
    final isProject = query.kind == 'projects';
    final route = DialogRoute<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, update) {
          final title = archive != null
              ? (archive ? 'Archive item?' : 'Reactivate item?')
              : '${item == null ? 'Create' : 'Edit'} ${isProject ? 'project' : 'team'}';
          final dynamic icon = archive != null
              ? (archive
                    ? HugeIcons.strokeRoundedArchive
                    : HugeIcons.strokeRoundedRefresh)
              : (isProject
                    ? HugeIcons.strokeRoundedFolder01
                    : HugeIcons.strokeRoundedUserGroup);
          return PopScope(
            canPop: !busy,
            child: Dialog(
              backgroundColor: Theme.of(context).colorScheme.surface,
              surfaceTintColor: Colors.transparent,
              insetPadding: EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              child: SingleChildScrollView(
                padding: EdgeInsets.all(20),
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.primary.withValues(alpha: 0.10),
                          shape: BoxShape.circle,
                        ),
                        alignment: Alignment.center,
                        child: HugeIcon(
                          icon: icon,
                          color: Theme.of(context).colorScheme.primary,
                          size: 24,
                        ),
                      ),
                      SizedBox(height: 12),
                      Text(
                        title,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Theme.of(context).colorScheme.onSurface,
                        ),
                      ),
                      SizedBox(height: 16),
                      if (archive == null) ...[
                        TextFormField(
                          controller: name,
                          autofocus: true,
                          maxLength: 150,
                          decoration: _fieldDecoration(
                            'Name',
                          ).copyWith(counterText: ''),
                          validator: (value) =>
                              value == null || value.trim().isEmpty
                              ? 'Enter a name'
                              : null,
                        ),
                        SizedBox(height: 12),
                        TextFormField(
                          controller: description,
                          maxLength: 5000,
                          minLines: 2,
                          maxLines: 5,
                          decoration: _fieldDecoration(
                            'Description (optional)',
                          ).copyWith(counterText: ''),
                        ),
                      ] else
                        Text(
                          archive
                              ? 'Existing records will remain unchanged.'
                              : 'Reactivation is subject to the current plan allowance.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13.5,
                            height: 1.45,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      if (error != null)
                        Container(
                          width: double.infinity,
                          margin: EdgeInsets.only(top: 14),
                          padding: EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: Theme.of(
                              context,
                            ).colorScheme.error.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            error!,
                            style: TextStyle(
                              fontSize: 12.5,
                              height: 1.4,
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      SizedBox(height: 18),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary,
                            padding: EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          onPressed: busy
                              ? null
                              : () async {
                                  if (!form.currentState!.validate()) return;
                                  update(() {
                                    busy = true;
                                    error = null;
                                  });
                                  try {
                                    if (company !=
                                            ref
                                                .read(workspaceProvider)
                                                .activeCompanyId ||
                                        token !=
                                            ref
                                                .read(authSessionProvider)
                                                .token) {
                                      throw Exception(
                                        'Workspace or session changed. Close and try again.',
                                      );
                                    }
                                    final payload = archive == null
                                        ? <String, dynamic>{
                                            'name': name.text.trim(),
                                            'description': description.text
                                                .trim(),
                                          }
                                        : <String, dynamic>{
                                            'archived': archive,
                                          };
                                    final response = item == null
                                        ? await ApiClient.postJson(
                                            '/organization/${query.kind}',
                                            body: payload,
                                            bearerToken: token,
                                          )
                                        : await ApiClient.patchJson(
                                            '/organization/${query.kind}/${item['id']}',
                                            body: payload,
                                            bearerToken: token,
                                          );
                                    if (response.statusCode < 200 ||
                                        response.statusCode >= 300) {
                                      final body = jsonDecode(response.body);
                                      throw Exception(
                                        body is Map
                                            ? body['message'] ??
                                                  'Unable to save.'
                                            : 'Unable to save.',
                                      );
                                    }
                                    if (!mounted || !dialogContext.mounted) {
                                      return;
                                    }
                                    ref.invalidate(
                                      organizationPageProvider(query),
                                    );
                                    Navigator.pop(dialogContext);
                                  } catch (failure) {
                                    if (dialogContext.mounted) {
                                      update(() {
                                        error = failure.toString().replaceFirst(
                                          'Exception: ',
                                          '',
                                        );
                                        busy = false;
                                      });
                                    }
                                  }
                                },
                          child: Text(
                            busy
                                ? 'Saving...'
                                : archive != null
                                ? 'Confirm'
                                : 'Save',
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(height: 4),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton(
                          onPressed: busy
                              ? null
                              : () => Navigator.pop(dialogContext),
                          child: Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    await navigator.push(route);
    // A pop resolves before the closing animation removes the form's fields.
    await route.completed;
    name.dispose();
    description.dispose();
  }

  @override
  void dispose() {
    debounce?.cancel();
    controller.dispose();
    super.dispose();
  }

  // ── UI helpers ────────────────────────────────────────────────

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
    return parts[0][0].toUpperCase();
  }

  Widget _chip(String text, Color fg, Color bg, {dynamic icon}) => Container(
    padding: EdgeInsets.symmetric(horizontal: 9, vertical: 3),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (icon != null) ...[
          HugeIcon(icon: icon, color: fg, size: 12),
          SizedBox(width: 4),
        ],
        Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
      ],
    ),
  );

  Widget _filterChip(String label, String value) {
    final selected = status == value;
    return Padding(
      padding: EdgeInsets.only(right: 8),
      child: GestureDetector(
        onTap: () => setState(() {
          status = value;
          page = 1;
        }),
        child: AnimatedContainer(
          duration: Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? Theme.of(context).colorScheme.primary
                : Theme.of(context).colorScheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected
                  ? Theme.of(context).colorScheme.onPrimary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _iconAction({
    required dynamic icon,
    required String tooltip,
    required VoidCallback? onPressed,
    Color color = _accent,
  }) {
    final enabled = onPressed != null;
    return Padding(
      padding: EdgeInsets.only(left: 6),
      child: Material(
        color:
            (enabled ? color : Theme.of(context).colorScheme.onSurfaceVariant)
                .withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onPressed,
          child: Tooltip(
            message: tooltip,
            child: SizedBox(
              width: 38,
              height: 38,
              child: Center(
                child: HugeIcon(
                  icon: icon,
                  color: enabled
                      ? color
                      : Theme.of(context).colorScheme.onSurfaceVariant,
                  size: 18,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _cardShell({required Widget child, VoidCallback? onTap}) {
    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Material(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: Theme.of(context).colorScheme.surfaceContainerLow,
            ),
            child: child,
          ),
        ),
      ),
    );
  }

  /// Project or team row (when not viewing a single team's members).
  Widget _listItemCard(
    Map item,
    Map<String, dynamic> data,
    OrganizationQuery query,
    bool mayWrite,
    bool mayReduce,
  ) {
    final archived = item['archived_at'] != null;
    final isTeam = kind == 'teams';
    final canWrite = data['can_write'] == true && mayWrite;
    final canManage = data['can_manage'] == true && mayReduce;
    final description = item['description']?.toString();
    final colors = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final activeStatusColor = dark
        ? const Color(0xFF81D9A7)
        : const Color(0xFF1B7F4B);
    final activeStatusBackground = dark
        ? const Color(0xFF1B7F4B).withValues(alpha: 0.22)
        : const Color(0xFFE6F5EC);
    final statusColor = archived ? colors.onSurfaceVariant : activeStatusColor;
    final statusBackground = archived
        ? colors.surfaceContainerHighest
        : activeStatusBackground;

    Widget? trailing;
    if (canManage) {
      trailing = PopupMenuButton<String>(
        tooltip: 'Manage item',
        icon: HugeIcon(
          icon: HugeIcons.strokeRoundedMoreVertical,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          size: 22,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        onSelected: (action) => editItem(
          query,
          item: item,
          archive: action == 'edit' ? null : !archived,
        ),
        itemBuilder: (_) => [
          if (canWrite)
            PopupMenuItem(
              value: 'edit',
              child: Row(
                children: [
                  HugeIcon(
                    icon: HugeIcons.strokeRoundedEdit02,
                    color: Theme.of(context).colorScheme.onSurface,
                    size: 20,
                  ),
                  SizedBox(width: 12),
                  Text('Edit'),
                ],
              ),
            ),
          if (!archived || canWrite)
            PopupMenuItem(
              value: 'archive',
              child: Row(
                children: [
                  HugeIcon(
                    icon: archived
                        ? HugeIcons.strokeRoundedRefresh
                        : HugeIcons.strokeRoundedArchive,
                    color: Theme.of(context).colorScheme.onSurface,
                    size: 20,
                  ),
                  SizedBox(width: 12),
                  Text(archived ? 'Reactivate' : 'Archive'),
                ],
              ),
            ),
        ],
      );
    } else if (isTeam) {
      trailing = Icon(
        Icons.chevron_right_rounded,
        size: 22,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      );
    }

    return _cardShell(
      onTap: isTeam
          ? () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => OrganizationPage(
                  teamId: (item['id'] as num).toInt(),
                  teamName: item['name']?.toString(),
                ),
              ),
            )
          : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: archived ? 0.05 : 0.10),
              borderRadius: BorderRadius.circular(13),
            ),
            alignment: Alignment.center,
            child: HugeIcon(
              icon: isTeam
                  ? HugeIcons.strokeRoundedUserGroup
                  : HugeIcons.strokeRoundedFolder01,
              color: archived
                  ? Theme.of(context).colorScheme.onSurfaceVariant
                  : Theme.of(context).colorScheme.primary,
              size: 22,
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        item['name']?.toString() ?? 'Unnamed',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w700,
                          color: archived
                              ? colors.onSurfaceVariant
                              : colors.onSurface,
                        ),
                      ),
                    ),
                    SizedBox(width: 8),
                    _chip(
                      archived ? 'Archived' : 'Active',
                      statusColor,
                      statusBackground,
                    ),
                  ],
                ),
                if (isTeam) ...[
                  SizedBox(height: 6),
                  _chip(
                    '${item['members_count'] ?? 0} members',
                    colors.primary,
                    colors.primary.withValues(alpha: 0.10),
                    icon: HugeIcons.strokeRoundedUser,
                  ),
                ],
                if (description != null && description.trim().isNotEmpty) ...[
                  SizedBox(height: 8),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.4,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  /// A member of the team currently being viewed.
  Widget _teamMemberCard(
    Map item,
    Map<String, dynamic> data,
    OrganizationQuery query,
    bool mayWrite,
    bool mayReduce,
  ) {
    final name = item['name']?.toString() ?? 'Unnamed';
    final email = item['email']?.toString() ?? '';
    final leaderId = (data['team'] as Map?)?['leader_membership_id'];
    final isLead = leaderId == item['id'];
    final inactive = item['active'] == false;
    final canWrite = data['can_write'] == true && mayWrite;
    final canManage = data['can_manage'] == true && mayReduce;

    return _cardShell(
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: isLead
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(
                      context,
                    ).colorScheme.primary.withValues(alpha: 0.10),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              _initials(name),
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: isLead
                    ? Theme.of(context).colorScheme.onPrimary
                    : Theme.of(context).colorScheme.primary,
              ),
            ),
          ),
          SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
                if (email.isNotEmpty) ...[
                  SizedBox(height: 2),
                  Text(
                    email,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
                if (isLead || inactive) ...[
                  SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      if (isLead)
                        _chip(
                          'Team lead',
                          Theme.of(context).colorScheme.onTertiaryContainer,
                          Theme.of(context).colorScheme.tertiaryContainer,
                          icon: HugeIcons.strokeRoundedStar,
                        ),
                      if (inactive)
                        _chip(
                          'Inactive',
                          Theme.of(context).colorScheme.onSurfaceVariant,
                          Theme.of(context).colorScheme.surfaceContainerHighest,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (canManage) ...[
            if (canWrite)
              _iconAction(
                icon: HugeIcons.strokeRoundedStar,
                tooltip: isLead ? 'Remove team lead' : 'Set team lead',
                color: isLead
                    ? Theme.of(context).colorScheme.onTertiaryContainer
                    : Theme.of(context).colorScheme.primary,
                onPressed: removingMember || (inactive && !isLead)
                    ? null
                    : () => setTeamLeader(
                        query,
                        isLead ? null : (item['id'] as num).toInt(),
                      ),
              ),
            _iconAction(
              icon: HugeIcons.strokeRoundedUserRemove01,
              tooltip: 'Remove from team',
              color: Theme.of(context).colorScheme.error,
              onPressed: removingMember
                  ? null
                  : () => removeMember(query, item),
            ),
          ],
        ],
      ),
    );
  }

  Widget _emptyState() {
    final searching = widget.teamId == null && search.isNotEmpty;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: 56),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.08),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: HugeIcon(
              icon: searching
                  ? HugeIcons.strokeRoundedSearch01
                  : widget.teamId != null || kind == 'teams'
                  ? HugeIcons.strokeRoundedUserGroup
                  : HugeIcons.strokeRoundedFolder01,
              color: Theme.of(context).colorScheme.primary,
              size: 32,
            ),
          ),
          SizedBox(height: 16),
          Text(
            'No results found',
            style: TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }

  Widget _pager(int last) {
    return Container(
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Previous page',
                onPressed: page > 1 ? () => setState(() => page--) : null,
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedArrowLeft01,
                  color: Theme.of(context).colorScheme.onSurface,
                  size: 22,
                ),
              ),
              Flexible(
                child: Text(
                  'Page $page of $last',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
              IconButton(
                tooltip: 'Next page',
                onPressed: page < last ? () => setState(() => page++) : null,
                icon: HugeIcon(
                  icon: HugeIcons.strokeRoundedArrowRight01,
                  color: Theme.of(context).colorScheme.onSurface,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(workspaceProvider);
    final baseTheme = Theme.of(context);
    final permissionState = ref.watch(workspacePermissionsProvider);
    final permissions = permissionState.asData?.value ?? <String, bool>{};
    final managePermission = permissionState.isLoading
        ? null
        : permissionState.asData?.value['organization.manage'] == true;
    final mayWrite = managePermission == true;
    final mayReduce = permissions['organization.reduce'] == true;
    ref.listen(workspaceProvider.select((s) => s.activeCompanyId), (_, _) {
      debounce?.cancel();
      controller.clear();
      setState(() {
        page = 1;
        search = '';
      });
      if (widget.teamId != null && Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    });
    final query = (
      kind: kind,
      search: search,
      status: status,
      page: page,
      team: widget.teamId,
    );
    final response = workspace.activeCompanyId == null
        ? null
        : ref.watch(organizationPageProvider(query));
    Future<void> refresh() async {
      ref.invalidate(organizationPageProvider(query));
      try {
        await ref.read(organizationPageProvider(query).future);
      } catch (_) {}
    }

    return Theme(
      data: baseTheme.copyWith(
        colorScheme: baseTheme.colorScheme.copyWith(
          primary: baseTheme.brightness == Brightness.dark
              ? baseTheme.colorScheme.primary
              : Theme.of(context).colorScheme.primary,
        ),
      ),
      child: WorkspaceScaffold(
        company: workspace.activeCompanyId != null,
        appBar: AppBar(
          backgroundColor: baseTheme.colorScheme.surface,
          surfaceTintColor: Colors.transparent,
          scrolledUnderElevation: 0,
          elevation: 0,
          iconTheme: IconThemeData(color: baseTheme.colorScheme.onSurface),
          leading: AppBackButton(),
          title: Text(
            widget.teamName ?? (kind == 'teams' ? 'Teams' : 'Projects & Jobs'),
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: workspace.activeCompanyId == null ? null : refresh,
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedRefresh,
                color: workspace.activeCompanyId == null
                    ? baseTheme.colorScheme.onSurfaceVariant
                    : baseTheme.colorScheme.onSurface,
                size: 22,
              ),
            ),
            SizedBox(width: 4),
          ],
        ),
        body: ColoredBox(
          color: baseTheme.scaffoldBackgroundColor,
          child: SafeArea(
            child: workspace.activeCompanyId == null
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HugeIcon(
                            icon: HugeIcons.strokeRoundedFolder01,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            size: 40,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Select a company from your Profile to view projects and teams.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      // Header
                      Container(
                        color: baseTheme.colorScheme.surface,
                        padding: EdgeInsets.fromLTRB(16, 12, 16, 14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.business_outlined,
                                  size: 16,
                                  color: baseTheme.colorScheme.primary,
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    workspace.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: baseTheme.colorScheme.primary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (widget.teamId == null) ...[
                              SizedBox(height: 12),
                              if (kind == 'projects') ...[
                                ProjectsJobsTabs(
                                  jobsSelected: false,
                                  onProjects: () {},
                                  onJobs: () =>
                                      Navigator.of(context).pushReplacement(
                                        MaterialPageRoute<void>(
                                          builder: (_) => FieldJobsPage(),
                                        ),
                                      ),
                                ),
                                SizedBox(height: 12),
                              ],
                              TextField(
                                controller: controller,
                                decoration: InputDecoration(
                                  hintText: 'Search $kind',
                                  hintStyle: TextStyle(
                                    fontSize: 14,
                                    color:
                                        baseTheme.colorScheme.onSurfaceVariant,
                                  ),
                                  filled: true,
                                  fillColor: baseTheme.colorScheme.onSurface
                                      .withValues(alpha: 0.06),
                                  contentPadding: EdgeInsets.symmetric(
                                    vertical: 14,
                                  ),
                                  prefixIcon: Padding(
                                    padding: EdgeInsets.all(14),
                                    child: HugeIcon(
                                      icon: HugeIcons.strokeRoundedSearch01,
                                      color: baseTheme
                                          .colorScheme
                                          .onSurfaceVariant,
                                      size: 20,
                                    ),
                                  ),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide.none,
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(14),
                                    borderSide: BorderSide(
                                      color: baseTheme.colorScheme.primary,
                                      width: 1.5,
                                    ),
                                  ),
                                ),
                                onChanged: (value) {
                                  debounce?.cancel();
                                  debounce = Timer(
                                    Duration(milliseconds: 350),
                                    () {
                                      if (mounted) {
                                        setState(() {
                                          search = value.trim();
                                          page = 1;
                                        });
                                      }
                                    },
                                  );
                                },
                              ),
                              SizedBox(height: 12),
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _filterChip('Active', 'active'),
                                    _filterChip('Archived', 'archived'),
                                    _filterChip('All statuses', 'all'),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      Expanded(
                        child: response!.when(
                          loading: () =>
                              Center(child: CircularProgressIndicator()),
                          error: (error, _) => Center(
                            child: SingleChildScrollView(
                              padding: EdgeInsets.all(24),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  HugeIcon(
                                    icon: HugeIcons.strokeRoundedWifiOff01,
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                    size: 40,
                                  ),
                                  SizedBox(height: 12),
                                  Text(
                                    error.toString().replaceFirst(
                                      'Exception: ',
                                      '',
                                    ),
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.4,
                                      color: Theme.of(
                                        context,
                                      ).colorScheme.onSurface,
                                    ),
                                  ),
                                  SizedBox(height: 12),
                                  FilledButton.tonal(
                                    onPressed: refresh,
                                    child: Text('Retry'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          data: (data) {
                            final pagination =
                                data[widget.teamId == null
                                        ? 'items'
                                        : 'members']
                                    as Map? ??
                                {};
                            final items = (pagination['data'] as List? ?? [])
                                .whereType<Map>()
                                .toList();
                            final last =
                                (pagination['last_page'] as num?)?.toInt() ?? 1;
                            final canWrite =
                                data['can_write'] == true && mayWrite;
                            final total =
                                (pagination['total'] as num?)?.toInt() ??
                                items.length;
                            final noun = widget.teamId != null
                                ? (total == 1 ? 'member' : 'members')
                                : kind == 'teams'
                                ? (total == 1 ? 'team' : 'teams')
                                : (total == 1 ? 'project' : 'projects');

                            return Column(
                              children: [
                                Padding(
                                  padding: EdgeInsets.fromLTRB(20, 12, 16, 0),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          '$total $noun',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ),
                                      WorkspaceActionLock(
                                        roleAllowed: managePermission,
                                        actionAllowed: canWrite,
                                        child: FilledButton.icon(
                                          onPressed: widget.teamId != null
                                              ? () => Navigator.of(context).push(
                                                  MaterialPageRoute<void>(
                                                    builder: (_) =>
                                                        TeamMemberPicker(
                                                          team: widget.teamId!,
                                                          onAdded: () =>
                                                              ref.invalidate(
                                                                organizationPageProvider(
                                                                  query,
                                                                ),
                                                              ),
                                                        ),
                                                  ),
                                                )
                                              : () => editItem(query),
                                          style: FilledButton.styleFrom(
                                            backgroundColor: Theme.of(
                                              context,
                                            ).colorScheme.primary,
                                            padding: EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 10,
                                            ),
                                            shape: RoundedRectangleBorder(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                            ),
                                          ),
                                          icon: HugeIcon(
                                            icon: widget.teamId != null
                                                ? HugeIcons
                                                      .strokeRoundedUserAdd01
                                                : HugeIcons
                                                      .strokeRoundedAddCircle,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onPrimary,
                                            size: 18,
                                          ),
                                          label: Text(
                                            widget.teamId != null
                                                ? 'Add member'
                                                : kind == 'projects'
                                                ? 'New project'
                                                : 'New team',
                                            style: TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Expanded(
                                  child: RefreshIndicator(
                                    onRefresh: refresh,
                                    child: ListView(
                                      physics: AlwaysScrollableScrollPhysics(),
                                      padding: EdgeInsets.fromLTRB(
                                        16,
                                        12,
                                        16,
                                        24,
                                      ),
                                      children: [
                                        if (items.isEmpty)
                                          _emptyState()
                                        else
                                          for (final item in items)
                                            widget.teamId != null
                                                ? _teamMemberCard(
                                                    item,
                                                    data,
                                                    query,
                                                    mayWrite,
                                                    mayReduce,
                                                  )
                                                : _listItemCard(
                                                    item,
                                                    data,
                                                    query,
                                                    mayWrite,
                                                    mayReduce,
                                                  ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (last > 1) _pager(last),
                              ],
                            );
                          },
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

// ── Confirmation sheet ─────────────────────────────────────────────

class _ConfirmSheet extends StatelessWidget {
  const _ConfirmSheet({
    required this.icon,
    required this.title,
    required this.body,
    required this.confirmLabel,
    this.destructive = false,
  });

  final dynamic icon;
  final String title;
  final String body;
  final String confirmLabel;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 10, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            SizedBox(height: 20),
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
            SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 19,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            SizedBox(height: 8),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            SizedBox(height: 22),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.pop(context, true),
                style: FilledButton.styleFrom(
                  backgroundColor: color,
                  padding: EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(
                  confirmLabel,
                  style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(
                  'Cancel',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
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
