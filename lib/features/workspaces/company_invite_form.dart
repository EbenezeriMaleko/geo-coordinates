import '../widget/plan_access_lock.dart';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../core/network/api_client.dart';
import '../auth/providers/auth_provider.dart';
import '../subscriptions/entitlement_provider.dart';
import '../widget/app_backarrow.dart'; // adjust to your file name/path
import 'workspace_provider.dart';
import 'workspace_page_style.dart';


bool validInvitationEmail(String value) {
  final email = value.trim();
  return email.length <= 255 &&
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email);
}

List<String> parseCompanyInvitationRoles(dynamic raw) => raw is List
    ? raw
          .whereType<String>()
          .where(
            [
              'admin',
              'employee',
              'field_operator',
              'reviewer',
              'viewer',
            ].contains,
          )
          .toSet()
          .toList()
    : [];

class CompanyInviteService {
  Future<bool?> inviteEmail(
    String token,
    int company,
    String email,
    String role,
  ) async {
    final response = await ApiClient.postJson(
      '/companies/$company/invitations',
      bearerToken: token,
      body: {'email': email.trim(), 'role': role},
    );
    final body = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final errors = body is Map ? body['errors'] : null;
      final messages = errors is Map
          ? errors.values
                .whereType<List>()
                .expand((v) => v)
                .whereType<String>()
                .toList()
          : <String>[];
      throw Exception(
        messages.isNotEmpty
            ? messages.first
            : body is Map
            ? body['message'] ?? 'Unable to create invitation.'
            : 'Unable to create invitation.',
      );
    }
    final data = body is Map ? body['data'] : null;
    return data is Map && data['email_delivered'] is bool
        ? data['email_delivered'] as bool
        : null;
  }

  Future<Map<String, dynamic>> get(
    String path,
    String token, {
    Map<String, dynamic>? query,
  }) async {
    final response = await ApiClient.getJson(
      path,
      bearerToken: token,
      queryParameters: query,
    );
    final body = jsonDecode(response.body);
    if (response.statusCode != 200 || body is! Map) {
      throw Exception('Unable to load invitation options.');
    }
    return Map<String, dynamic>.from(body);
  }

  Future<List<String>> roles(String token, int company) async =>
      parseCompanyInvitationRoles(
        (await get('/companies/$company/members', token))['assignable_roles'],
      );

  Future<List<Map<String, dynamic>>> search(
    String token,
    int company,
    String query,
  ) async {
    final body = await get(
      '/companies/$company/users',
      token,
      query: {'query': query},
    );
    if (body['data'] is! List) {
      throw Exception('Unexpected account search response.');
    }
    return (body['data'] as List)
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<bool?> invite(String token, int company, int user, String role) async {
    final response = await ApiClient.postJson(
      '/companies/$company/invitations',
      bearerToken: token,
      body: {'user_id': user, 'role': role},
    );
    final body = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        body is Map
            ? body['message'] ?? 'Unable to create invitation.'
            : 'Unable to create invitation.',
      );
    }
    final data = body is Map ? body['data'] : null;
    return data is Map && data['email_delivered'] is bool
        ? data['email_delivered'] as bool
        : null;
  }
}

final companyInviteServiceProvider = Provider<CompanyInviteService>(
  (ref) => CompanyInviteService(),
);
final companyInviteRolesProvider = FutureProvider.autoDispose
    .family<List<String>, int>((ref, company) async {
      final session = ref.watch(authSessionProvider);
      final workspace = ref.watch(workspaceProvider);
      final capabilities = await ref.watch(
        workspaceCapabilitiesProvider.future,
      );
      if (!session.isVerified ||
          !session.isLoggedIn ||
          workspace.activeCompanyId != company ||
          !canViewCompanyDirectory(
            workspace,
            session.user?.role,
            capabilities,
          )) {
        throw Exception('Company access changed.');
      }
      return ref
          .read(companyInviteServiceProvider)
          .roles(session.token, company);
    });
typedef InviteSearchQuery = ({int company, String search});
final companyInviteSearchProvider = FutureProvider.autoDispose
    .family<List<Map<String, dynamic>>, InviteSearchQuery>((ref, query) async {
      final session = ref.watch(authSessionProvider);
      final workspace = ref.watch(workspaceProvider);
      final capabilities = await ref.watch(
        workspaceCapabilitiesProvider.future,
      );
      if (!session.isVerified ||
          !session.isLoggedIn ||
          workspace.activeCompanyId != query.company ||
          !canViewCompanyDirectory(
            workspace,
            session.user?.role,
            capabilities,
          )) {
        throw Exception('Company access changed.');
      }
      if (query.search.length < 2) return [];
      await Future<void>.delayed(Duration(milliseconds: 350));
      if (!ref.mounted) return [];
      return ref
          .read(companyInviteServiceProvider)
          .search(session.token, query.company, query.search);
    });

class CompanyInviteForm extends ConsumerStatefulWidget {
  const CompanyInviteForm({super.key, required this.company});
  final int company;
  @override
  ConsumerState<CompanyInviteForm> createState() => _CompanyInviteFormState();
}

class _CompanyInviteFormState extends ConsumerState<CompanyInviteForm> {
  String search = '';
  Map<String, dynamic>? selected;
  String? role;
  String? error;
  bool busy = false;

  // ── Logic (unchanged) ─────────────────────────────────────────

  Future<void> send(List<String> roles, String selectedRole) async {
    if (busy || selected == null || !roles.contains(selectedRole)) return;
    final user = int.tryParse(selected!['id'].toString());
    final email = selected!['email']?.toString().trim() ?? '';
    if (user == null && !validInvitationEmail(email)) return;
    final session = ref.read(authSessionProvider);
    final workspace = ref.read(workspaceProvider);
    final capabilities = ref.read(workspaceCapabilitiesProvider).asData?.value;
    if (!session.isLoggedIn ||
        !session.isVerified ||
        workspace.activeCompanyId != widget.company ||
        !canViewCompanyDirectory(workspace, session.user?.role, capabilities) ||
        ref
                .read(entitlementProvider)
                .asData
                ?.value['company.employee_management']
                ?.allowed !=
            true) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final delivered = user == null
          ? await ref
                .read(companyInviteServiceProvider)
                .inviteEmail(session.token, widget.company, email, selectedRole)
          : await ref
                .read(companyInviteServiceProvider)
                .invite(session.token, widget.company, user, selectedRole);
      if (!mounted ||
          session.token != ref.read(authSessionProvider).token ||
          widget.company != ref.read(workspaceProvider).activeCompanyId) {
        return;
      }
      Navigator.pop(
        context,
        delivered == true
            ? 'Invitation created and email delivered.'
            : delivered == false
            ? 'Invitation created. Email delivery failed; ask the recipient to register or sign in with the invited email and check invitations.'
            : 'Invitation created. Email delivery is not confirmed.',
      );
    } catch (failure) {
      if (mounted &&
          session.token == ref.read(authSessionProvider).token &&
          widget.company == ref.read(workspaceProvider).activeCompanyId) {
        setState(
          () => error = failure.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  // ── UI helpers ────────────────────────────────────────────────

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length >= 2) return (parts[0][0] + parts[1][0]).toUpperCase();
    return parts[0][0].toUpperCase();
  }

  Widget _sectionLabel(String text) => Padding(
    padding: EdgeInsets.fromLTRB(8, 20, 8, 8),
    child: Text(
      text,
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.6,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _card(Widget child, {Color? border, double borderWidth = 1}) =>
      Container(
        padding: EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: border ?? Theme.of(context).colorScheme.outlineVariant, width: borderWidth),
        ),
        child: child,
      );

  Widget _avatar(String name, {double size = 42}) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
      shape: BoxShape.circle,
    ),
    alignment: Alignment.center,
    child: Text(
      _initials(name),
      style: TextStyle(
        fontSize: size * 0.36,
        fontWeight: FontWeight.w800,
        color: Theme.of(context).colorScheme.primary,
      ),
    ),
  );

  Widget _notice({
    required dynamic icon,
    required String text,
    bool isError = false,
    Widget? action,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final color = isError ? scheme.error : Theme.of(context).colorScheme.onTertiaryContainer;
    return Container(
      width: double.infinity,
      margin: EdgeInsets.only(top: 16),
      padding: EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isError ? scheme.error.withValues(alpha: 0.08) : Theme.of(context).colorScheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              HugeIcon(icon: icon, color: color, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  text,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.4,
                    fontWeight: FontWeight.w500,
                    color: isError ? scheme.error : Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          if (action != null) ...[SizedBox(height: 8), action],
        ],
      ),
    );
  }

  OutlineInputBorder _border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: color, width: width),
      );

  Widget _userRow(Map<String, dynamic> user, {required VoidCallback? onTap}) {
    final name = user['name']?.toString() ?? 'Account';
    final email = user['email']?.toString() ?? '';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: 8, horizontal: 2),
        child: Row(
          children: [
            _avatar(name),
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
                ],
              ),
            ),
            HugeIcon(
              icon: HugeIcons.strokeRoundedAddCircle,
              color: Theme.of(context).colorScheme.primary,
              size: 22,
            ),
          ],
        ),
      ),
    );
  }

  Widget _roleOption(String value, String? current, bool enabled) {
    final isSelected = value == current;
    return Padding(
      padding: EdgeInsets.only(bottom: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? () => setState(() => role = value) : null,
        child: AnimatedContainer(
          duration: Duration(milliseconds: 150),
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            color: isSelected
                ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.06)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isSelected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.outlineVariant,
              width: isSelected ? 1.6 : 1,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? Theme.of(context).colorScheme.primary : Theme.of(context).colorScheme.onSurfaceVariant,
                    width: 2,
                  ),
                ),
                alignment: Alignment.center,
                child: isSelected
                    ? Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.primary,
                          shape: BoxShape.circle,
                        ),
                      )
                    : null,
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  companyRoleLabel(value),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: enabled ? Theme.of(context).colorScheme.onSurface : Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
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
    final session = ref.watch(authSessionProvider);
    final capabilities = ref.watch(workspaceCapabilitiesProvider).asData?.value;
    final baseTheme = Theme.of(context);
    final available =
        session.isLoggedIn &&
        session.isVerified &&
        workspace.activeCompanyId == widget.company &&
        canViewCompanyDirectory(workspace, session.user?.role, capabilities);
    final access = ref.watch(entitlementProvider);
    final allowed =
        available &&
        access.asData?.value['company.employee_management']?.allowed == true;
    final options = available
        ? ref.watch(companyInviteRolesProvider(widget.company))
        : null;
    final roles = options?.asData?.value ?? <String>[];
    final selectedRole = roles.contains(role) ? role : roles.firstOrNull;
    final query = (company: widget.company, search: search);
    final results = allowed && search.length >= 2 && selected == null
        ? ref.watch(companyInviteSearchProvider(query))
        : null;
    final canSend =
        allowed && !busy && selected != null && selectedRole != null;

    return Theme(
      data: baseTheme.copyWith(
        colorScheme: baseTheme.colorScheme.copyWith(primary: Theme.of(context).colorScheme.primary),
      ),
      child: PopScope(
        canPop: !busy,
        child: WorkspaceScaffold(
          company: true,
          appBar: AppBar(
            backgroundColor: Theme.of(context).colorScheme.surface,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            elevation: 0,
            leading: AppBackButton(),
            title: Text(
              'Invite company member',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            centerTitle: true,
          ),
          body: ColoredBox(
            color: Theme.of(context).scaffoldBackgroundColor,
            child: !available
                ? Center(
                    child: Padding(
                      padding: EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          HugeIcon(
                            icon: HugeIcons.strokeRoundedShield01,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                            size: 40,
                          ),
                          SizedBox(height: 12),
                          Text(
                            'Company or session changed. Reopen the invitation form.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13.5,
                              height: 1.45,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: EdgeInsets.fromLTRB(16, 16, 16, 24),
                          children: [
                            // Workspace chip
                            Align(
                              alignment: Alignment.centerLeft,
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.business_outlined,
                                      size: 15,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                    SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        workspace.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),

                            if (!allowed)
                              _notice(
                                icon: HugeIcons.strokeRoundedAlert02,
                                text: access.isLoading
                                    ? 'Checking invitation access...'
                                    : access.hasError
                                    ? 'Unable to verify invitation access.'
                                    : 'Invitations are not available with your current company access.',
                                action: TextButton(
                                  style: TextButton.styleFrom(
                                    padding: EdgeInsets.zero,
                                    minimumSize: Size(0, 32),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  onPressed: () {
                                    ref.invalidate(entitlementProvider);
                                    ref.invalidate(
                                      workspaceAccessSnapshotProvider,
                                    );
                                  },
                                  child: Text(
                                    'Refresh access',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: Theme.of(context).colorScheme.onTertiaryContainer,
                                    ),
                                  ),
                                ),
                              ),

                            // Step 1: account
                            _sectionLabel('ACCOUNT OR EMAIL'),
                            _card(
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextField(
                                    enabled: allowed && !busy,
                                    maxLength: 100,
                                    decoration: InputDecoration(
                                      labelText: 'Find account',
                                      hintText: 'Name or email',
                                      counterText: '',
                                      filled: true,
                                      fillColor: Theme.of(context).colorScheme.surfaceContainerLow,
                                      labelStyle: TextStyle(
                                        fontSize: 14,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                      floatingLabelStyle: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Theme.of(context).colorScheme.primary,
                                      ),
                                      prefixIcon: Padding(
                                        padding: EdgeInsets.all(14),
                                        child: HugeIcon(
                                          icon: HugeIcons.strokeRoundedSearch01,
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                                          size: 20,
                                        ),
                                      ),
                                      border: _border(Theme.of(context).colorScheme.outlineVariant),
                                      enabledBorder: _border(Theme.of(context).colorScheme.outlineVariant),
                                      disabledBorder: _border(Theme.of(context).colorScheme.outlineVariant),
                                      focusedBorder: _border(Theme.of(context).colorScheme.primary, 1.6),
                                    ),
                                    onChanged: (value) => setState(() {
                                      search = value.trim();
                                      selected = null;
                                      error = null;
                                    }),
                                  ),
                                  if (selected == null &&
                                      validInvitationEmail(search))
                                    Material(
                                      color: Theme.of(context).colorScheme.onPrimary,
                                      child: ListTile(
                                        contentPadding: EdgeInsets.zero,
                                        leading: Icon(
                                          Icons.mail_outline,
                                          color: Theme.of(context).colorScheme.primary,
                                        ),
                                        title: Text('Invite by email'),
                                        subtitle: Text(search),
                                        onTap: allowed && !busy
                                            ? () => setState(
                                                () => selected = {
                                                  'name': search,
                                                  'email': search,
                                                },
                                              )
                                            : null,
                                      ),
                                    ),
                                  if (selected == null && search.length < 2)
                                    Padding(
                                      padding: EdgeInsets.fromLTRB(4, 10, 4, 0),
                                      child: Text(
                                        'Enter an email address or search for an existing account.',
                                        style: TextStyle(
                                          fontSize: 12.5,
                                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                  if (results != null)
                                    results.when(
                                      loading: () => Padding(
                                        padding: EdgeInsets.all(16),
                                        child: Center(
                                          child: SizedBox.square(
                                            dimension: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.4,
                                            ),
                                          ),
                                        ),
                                      ),
                                      error: (_, _) => Padding(
                                        padding: EdgeInsets.only(top: 8),
                                        child: TextButton(
                                          onPressed: () => ref.invalidate(
                                            companyInviteSearchProvider(query),
                                          ),
                                          child: Text(
                                            'Unable to find accounts. Retry',
                                          ),
                                        ),
                                      ),
                                      data: (users) => Padding(
                                        padding: EdgeInsets.only(top: 8),
                                        child: users.isEmpty
                                            ? Padding(
                                                padding: EdgeInsets.all(12),
                                                child: Text(
                                                  'No matching accounts.',
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                                  ),
                                                ),
                                              )
                                            : Column(
                                                children: [
                                                  for (final user in users)
                                                    _userRow(
                                                      user,
                                                      onTap: busy
                                                          ? null
                                                          : () => setState(
                                                              () => selected =
                                                                  user,
                                                            ),
                                                    ),
                                                ],
                                              ),
                                      ),
                                    ),
                                ],
                              ),
                            ),

                            if (selected != null && selected!['id'] == null)
                              _notice(
                                icon: HugeIcons.strokeRoundedMail01,
                                text:
                                    'The recipient must register or sign in with ${selected!['email']} to accept the invitation.',
                              ),
                            if (selected != null) ...[
                              SizedBox(height: 12),
                              _card(
                                Row(
                                  children: [
                                    _avatar(
                                      selected!['name']?.toString() ??
                                          'Selected account',
                                    ),
                                    SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'SELECTED',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w700,
                                              letterSpacing: 0.7,
                                              color: Theme.of(context).colorScheme.primary,
                                            ),
                                          ),
                                          SizedBox(height: 2),
                                          Text(
                                            selected!['name']?.toString() ??
                                                'Selected account',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w700,
                                              color: Theme.of(context).colorScheme.onSurface,
                                            ),
                                          ),
                                          if ((selected!['email']?.toString() ??
                                                  '')
                                              .isNotEmpty)
                                            Text(
                                              selected!['email'].toString(),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                color: Theme.of(context).colorScheme.onSurfaceVariant,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Clear selected account',
                                      onPressed: busy
                                          ? null
                                          : () =>
                                                setState(() => selected = null),
                                      icon: HugeIcon(
                                        icon: HugeIcons.strokeRoundedCancel01,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                        size: 20,
                                      ),
                                    ),
                                  ],
                                ),
                                border: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
                                borderWidth: 1.4,
                              ),
                            ],

                            // Step 2: role
                            _sectionLabel('COMPANY ROLE'),
                            if (options?.isLoading == true)
                              Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            else if (options?.hasError == true)
                              _card(
                                Center(
                                  child: TextButton(
                                    onPressed: () => ref.invalidate(
                                      companyInviteRolesProvider(
                                        widget.company,
                                      ),
                                    ),
                                    child: Text(
                                      'Unable to load roles. Retry',
                                    ),
                                  ),
                                ),
                              )
                            else if (roles.isEmpty)
                              _card(
                                Text(
                                  'No invitation roles are enabled in the company plan.',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    height: 1.4,
                                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              )
                            else
                              _card(
                                Column(
                                  children: [
                                    for (final value in roles)
                                      _roleOption(
                                        value,
                                        selectedRole,
                                        allowed && !busy,
                                      ),
                                  ],
                                ),
                              ),

                            if (error != null)
                              _notice(
                                icon: HugeIcons.strokeRoundedAlert02,
                                text: error!,
                                isError: true,
                              ),
                          ],
                        ),
                      ),

                      // Sticky send bar
                      Container(
                        decoration: BoxDecoration(
                          color: Theme.of(context).colorScheme.surface,
                          border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant)),
                        ),
                        child: SafeArea(
                          top: false,
                          child: Padding(
                            padding: EdgeInsets.fromLTRB(16, 12, 16, 12),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (selected != null && selectedRole != null)
                                  Padding(
                                    padding: EdgeInsets.only(bottom: 10),
                                    child: Text(
                                      'Invite ${selected!['name'] ?? 'this account'} as ${companyRoleLabel(selectedRole)}',
                                      textAlign: TextAlign.center,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                SizedBox(
                                  width: double.infinity,
                                  child: PlanAccessLock(
                                    locked:
                                        !busy &&
                                        access
                                                .asData
                                                ?.value['company.employee_management']
                                                ?.allowed ==
                                            false,
                                    child: FilledButton.icon(
                                      onPressed: canSend
                                          ? () => send(roles, selectedRole)
                                          : null,
                                      style: FilledButton.styleFrom(
                                        backgroundColor: Theme.of(context).colorScheme.primary,
                                        padding: EdgeInsets.symmetric(
                                          vertical: 14,
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                        ),
                                      ),
                                      icon: busy
                                          ? SizedBox(
                                              width: 16,
                                              height: 16,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Theme.of(context).colorScheme.onPrimary,
                                              ),
                                            )
                                          : HugeIcon(
                                              icon: HugeIcons
                                                  .strokeRoundedUserAdd01,
                                              color: canSend
                                                  ? Theme.of(context).colorScheme.onPrimary
                                                  : Theme.of(context).colorScheme.onSurfaceVariant,
                                              size: 18,
                                            ),
                                      label: Text(
                                        busy ? 'Sending...' : 'Send invitation',
                                        style: TextStyle(
                                          fontSize: 14.5,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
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
  }
}
