import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../core/network/api_client.dart';
import '../providers/auth_provider.dart';
import '../../workspaces/workspace_page_style.dart';

class DeviceSessionService {
  Future<Map<String, dynamic>> list(String token, int page) async {
    final response = await ApiClient.getJson(
      '/auth/devices',
      bearerToken: token,
      queryParameters: {'page': page},
    );
    if (response.statusCode != 200) {
      throw Exception('Unable to load device sessions.');
    }
    final body = jsonDecode(response.body);
    if (body is! Map ||
        body['data'] is! Map ||
        body['data']['sessions'] is! List) {
      throw Exception('Unexpected device session response.');
    }
    return Map<String, dynamic>.from(body['data'] as Map);
  }

  Future<void> revokeOthers(String token) async {
    final response = await ApiClient.deleteJson(
      '/auth/devices/others',
      bearerToken: token,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Unable to sign out other devices. Please retry.');
    }
  }

  Future<void> revoke(String token, int id) async {
    final response = await ApiClient.deleteJson(
      '/auth/devices/$id',
      bearerToken: token,
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = jsonDecode(response.body);
      throw Exception(
        body is Map
            ? body['message'] ?? 'Unable to sign out this device.'
            : 'Unable to sign out this device.',
      );
    }
  }
}

final deviceSessionServiceProvider = Provider<DeviceSessionService>(
  (ref) => DeviceSessionService(),
);
final deviceSessionsProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, int>((ref, page) async {
      final session = ref.watch(authSessionProvider);
      if (!session.isLoggedIn) {
        throw Exception('Sign in to manage device sessions.');
      }
      return ref.read(deviceSessionServiceProvider).list(session.token, page);
    });

class DeviceSessionsPage extends ConsumerStatefulWidget {
  const DeviceSessionsPage({super.key});
  @override
  ConsumerState<DeviceSessionsPage> createState() => _DeviceSessionsPageState();
}

class _DeviceSessionsPageState extends ConsumerState<DeviceSessionsPage> {
  int page = 1;
  int? busy;
  bool confirming = false;
  String? error;
  final Set<String> expandedSessions = {};
  late final token = ref.read(authSessionProvider).token;

  Future<void> revoke(Map session, {bool allOthers = false}) async {
    if (busy != null || confirming || session['current'] != false) return;
    final id = int.tryParse(session['id'].toString());
    if (id == null || token != ref.read(authSessionProvider).token) return;
    bool? confirmed;
    confirming = true;
    try {
      confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(
            allOthers ? 'Sign out all other devices?' : 'Sign out this device?',
          ),
          content: Text(
            allOthers
                ? 'Other devices will lose cloud access until they sign in again. This device stays signed in. Local records will not be deleted.'
                : '${session['name'] ?? 'This device'} will lose cloud access until it signs in again. Local records will not be deleted.',
          ),
          actions: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: Text(
                    allOthers ? 'Sign out other devices' : 'Sign out device',
                  ),
                ),
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ],
        ),
      );
    } finally {
      confirming = false;
    }
    if (!mounted ||
        confirmed != true ||
        token != ref.read(authSessionProvider).token) {
      return;
    }
    setState(() {
      busy = id;
      error = null;
    });
    try {
      if (allOthers) {
        await ref.read(deviceSessionServiceProvider).revokeOthers(token);
      } else {
        await ref.read(deviceSessionServiceProvider).revoke(token, id);
      }
      if (!mounted || token != ref.read(authSessionProvider).token) return;
      ref.invalidate(deviceSessionsProvider);
      setState(() => page = 1);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            allOthers ? 'Other devices signed out.' : 'Device signed out.',
          ),
        ),
      );
    } catch (failure) {
      if (mounted && token == ref.read(authSessionProvider).token) {
        setState(
          () => error = failure.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => busy = null);
    }
  }

  String? _detailValue(dynamic raw) {
    final value = raw?.toString().trim();
    if (value == null ||
        value.isEmpty ||
        value.toLowerCase() == 'not available' ||
        value.toLowerCase() == 'unavailable') {
      return null;
    }
    return value;
  }

  String? date(BuildContext context, dynamic raw) {
    final value = DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
    return value == null
        ? null
        : MaterialLocalizations.of(context).formatMediumDate(value);
  }

  // ── UI helpers ────────────────────────────────────────────────

  /// Small banner for allowance / server notices / errors.
  Widget _notice({
    required dynamic icon,
    required String text,
    bool isError = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final color = isError ? scheme.error : scheme.primary;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HugeIcon(icon: icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w500,
                color: isError ? scheme.error : scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _infoRow(dynamic icon, String label, String value) {
    return Row(
      children: [
        HugeIcon(
          icon: icon,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
          size: 16,
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: 110,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
        ),
      ],
    );
  }

  Widget _deviceCard(Map item) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final isCurrent = item['current'] == true;
    final isBusy = busy?.toString() == item['id'].toString();
    final sessionId = _detailValue(item['id']);
    final expanded = isCurrent || expandedSessions.contains(sessionId);
    final details = <(String, String?)>[
      ('Session', sessionId == null ? null : '#$sessionId'),
      ('Sign-in IP', _detailValue(item['ip_address'])),
      ('Browser / app', _detailValue(item['browser'] ?? item['client'])),
      ('Operating system', _detailValue(item['operating_system'])),
      ('Approximate location', _detailValue(item['location'])),
    ];
    final signedIn = date(context, item['created_at']);
    final lastUsed = date(context, item['last_used_at']);

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: isCurrent
              ? accent.withValues(alpha: 0.35)
              : scheme.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: isCurrent
                      ? accent.withValues(alpha: 0.10)
                      : scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: HugeIcon(
                  icon: HugeIcons.strokeRoundedSmartPhone01,
                  color: isCurrent ? accent : scheme.onSurfaceVariant,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item['name']?.toString() ?? 'Existing session',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: isCurrent
                          ? accent.withValues(alpha: 0.10)
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      isCurrent ? 'Current device' : 'Other signed-in session',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: isCurrent ? accent : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          if (!expanded && lastUsed != null) ...[
            const SizedBox(height: 10),
            Text(
              'Last used $lastUsed',
              style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
            ),
          ],
          if (expanded) ...[
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Divider(height: 1),
            ),
            for (final detail in details)
              if (detail.$2 != null) ...[
                const SizedBox(height: 8),
                _infoRow(
                  HugeIcons.strokeRoundedInformationCircle,
                  detail.$1,
                  detail.$2!,
                ),
              ],
            if (signedIn != null) ...[
              const SizedBox(height: 8),
              _infoRow(
                HugeIcons.strokeRoundedCalendar03,
                'Signed in',
                signedIn,
              ),
            ],
            if (lastUsed != null) ...[
              const SizedBox(height: 8),
              _infoRow(HugeIcons.strokeRoundedClock01, 'Last used', lastUsed),
            ],
          ],
          if (item['current'] == false) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton.icon(
                  onPressed: () => setState(() {
                    if (expanded) {
                      expandedSessions.remove(sessionId);
                    } else if (sessionId != null) {
                      expandedSessions.add(sessionId);
                    }
                  }),
                  icon: HugeIcon(
                    icon: expanded
                        ? HugeIcons.strokeRoundedArrowUp01
                        : HugeIcons.strokeRoundedArrowDown01,
                    size: 16,
                    color: scheme.primary,
                  ),
                  label: Text(expanded ? 'Hide details' : 'View details'),
                ),
                TextButton.icon(
                  onPressed: busy == null ? () => revoke(item) : null,
                  style: TextButton.styleFrom(foregroundColor: scheme.error),
                  icon: isBusy
                      ? SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: scheme.error,
                          ),
                        )
                      : HugeIcon(
                          icon: HugeIcons.strokeRoundedLogout01,
                          color: scheme.error,
                          size: 18,
                        ),
                  label: Text(
                    isBusy ? 'Signing out...' : 'Sign out device',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _pagination(int last) {
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(
          top: BorderSide(color: Theme.of(context).colorScheme.outline),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            tooltip: 'Previous devices page',
            onPressed: busy == null && page > 1
                ? () => setState(() => page--)
                : null,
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
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          IconButton(
            tooltip: 'Next devices page',
            onPressed: busy == null && page < last
                ? () => setState(() => page++)
                : null,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowRight01,
              color: Theme.of(context).colorScheme.onSurface,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider);
    final available = session.isLoggedIn && session.token == token;
    final devices = available ? ref.watch(deviceSessionsProvider(page)) : null;
    Future<void> refresh() async {
      ref.invalidate(deviceSessionsProvider(page));
      try {
        await ref.read(deviceSessionsProvider(page).future);
      } catch (_) {}
    }

    return PopScope(
      canPop: busy == null,
      child: WorkspaceScaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back',
            onPressed: busy == null
                ? () => Navigator.of(context).maybePop()
                : null,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: Theme.of(context).colorScheme.onSurface,
              size: 29,
            ),
          ),
          title: const Text(
            'Signed-in devices',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
          ),
          centerTitle: true,
          actions: [
            IconButton(
              tooltip: 'Refresh devices',
              onPressed: available && busy == null ? refresh : null,
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedRefresh,
                color: Theme.of(context).colorScheme.onSurface,
                size: 22,
              ),
            ),
          ],
        ),
        body: ColoredBox(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: !available
              ? const Center(
                  child: Text('Account changed. Reopen signed-in devices.'),
                )
              : devices!.when(
                  loading: () =>
                      const Center(child: CircularProgressIndicator()),
                  error: (_, _) => Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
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
                          const SizedBox(height: 12),
                          const Text(
                            'Unable to load devices',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 12),
                          FilledButton.tonal(
                            onPressed: refresh,
                            child: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  data: (data) {
                    final items = (data['sessions'] as List? ?? [])
                        .whereType<Map>()
                        .toList();
                    final orderedItems = [
                      ...items.where((item) => item['current'] == true),
                      ...items.where((item) => item['current'] != true),
                    ];
                    final last = (data['last_page'] as num?)?.toInt() ?? 1;
                    final limit = data['login_limit'];
                    final allowanceText = data['enforced'] != true
                        ? 'Device limits are not enforced on this server.'
                        : limit == -1
                        ? 'Device allowance: unlimited'
                        : limit == null
                        ? 'No device allowance configured.'
                        : 'Device allowance: $limit';

                    return SafeArea(
                      child: Column(
                        children: [
                          Expanded(
                            child: RefreshIndicator(
                              onRefresh: refresh,
                              child: ListView(
                                physics: const AlwaysScrollableScrollPhysics(),
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  16,
                                  16,
                                  8,
                                ),
                                children: [
                                  Text(
                                    '${data['total'] ?? items.length} signed-in sessions',
                                    style: const TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  _notice(
                                    icon: HugeIcons.strokeRoundedShield01,
                                    text: allowanceText,
                                  ),
                                  if (error != null) ...[
                                    const SizedBox(height: 10),
                                    _notice(
                                      icon: HugeIcons.strokeRoundedAlert02,
                                      text: error!,
                                      isError: true,
                                    ),
                                  ],
                                  const SizedBox(height: 16),
                                  const Text(
                                    'Sessions expire up to 30 days after sign-in.',
                                    style: TextStyle(fontSize: 12, height: 1.5),
                                  ),
                                  if ((data['total'] as num? ?? items.length) >
                                      1) ...[
                                    const SizedBox(height: 12),
                                    OutlinedButton.icon(
                                      onPressed: busy != null || confirming
                                          ? null
                                          : () => revoke({
                                              'id': 0,
                                              'current': false,
                                            }, allOthers: true),
                                      icon: const HugeIcon(
                                        icon: HugeIcons.strokeRoundedLogout01,
                                        size: 18,
                                      ),
                                      label: Text(
                                        busy == 0
                                            ? 'Signing out other devices...'
                                            : 'Sign out all other devices',
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                  ],
                                  if (items.isEmpty)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        vertical: 40,
                                      ),
                                      child: Column(
                                        children: [
                                          HugeIcon(
                                            icon: HugeIcons
                                                .strokeRoundedSmartPhone01,
                                            color: Theme.of(
                                              context,
                                            ).colorScheme.onSurfaceVariant,
                                            size: 40,
                                          ),
                                          SizedBox(height: 10),
                                          Text(
                                            'No active sessions found.',
                                            style: TextStyle(
                                              color: Theme.of(
                                                context,
                                              ).colorScheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  for (final item in orderedItems)
                                    _deviceCard(item),
                                ],
                              ),
                            ),
                          ),
                          if (last > 1) _pagination(last),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
