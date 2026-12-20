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

  bool _isDesktop(String name) {
    final n = name.toLowerCase();
    if (n.contains('iphone') || n.contains('android') || n.contains('ipad')) {
      return false;
    }
    return n.contains('linux') ||
        n.contains('windows') ||
        n.contains('mac') ||
        n.contains('firefox') ||
        n.contains('chrome') ||
        n.contains('safari') ||
        n.contains('edge') ||
        n.contains('browser');
  }

  Widget _sectionLabel(String text) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(top: 4, bottom: 10, left: 4),
      child: Text(
        text.toUpperCase(),
        style: TextStyle(
          fontSize: 11.5,
          letterSpacing: 0.8,
          fontWeight: FontWeight.w600,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }

  Widget _header(int total) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 0, 4, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '$total signed-in ${total == 1 ? 'session' : 'sessions'}',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Review where your account is signed in. Sign out any session you do not recognise.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _notice({required dynamic icon, required String text}) {
    final scheme = Theme.of(context).colorScheme;
    final color = scheme.error;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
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
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _signOutAllButton() {
    final scheme = Theme.of(context).colorScheme;
    final disabled = busy != null || confirming;
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: FilledButton.tonalIcon(
        onPressed: disabled
            ? null
            : () => revoke({'id': 0, 'current': false}, allOthers: true),
        style: FilledButton.styleFrom(
          backgroundColor: scheme.error.withValues(alpha: 0.08),
          foregroundColor: scheme.error,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
        icon: busy == 0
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
                color: disabled ? scheme.outline : scheme.error,
                size: 18,
              ),
        label: Text(
          busy == 0
              ? 'Signing out other devices...'
              : 'Sign out all other devices',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  Widget _infoRow(dynamic icon, String label, String value) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          HugeIcon(icon: icon, color: scheme.onSurfaceVariant, size: 16),
          const SizedBox(width: 10),
          SizedBox(
            width: 112,
            child: Text(
              label,
              style: TextStyle(fontSize: 12.5, color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: scheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _currentChip(Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              'This device',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: accent,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _deviceCard(Map item) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final isCurrent = item['current'] == true;
    final isBusy = busy?.toString() == item['id'].toString();
    final sessionId = _detailValue(item['id']);
    final expanded = isCurrent || expandedSessions.contains(sessionId);
    final name = item['name']?.toString() ?? 'Existing session';
    final signedIn = date(context, item['created_at']);
    final lastUsed = date(context, item['last_used_at']);

    final rows = <(dynamic, String, String?)>[
      (
        HugeIcons.strokeRoundedInformationCircle,
        'Session',
        sessionId == null ? null : '#$sessionId',
      ),
      (
        HugeIcons.strokeRoundedInformationCircle,
        'Sign-in IP',
        _detailValue(item['ip_address']),
      ),
      (
        HugeIcons.strokeRoundedInformationCircle,
        'Browser / app',
        _detailValue(item['browser'] ?? item['client']),
      ),
      (
        HugeIcons.strokeRoundedInformationCircle,
        'Operating system',
        _detailValue(item['operating_system']),
      ),
      (
        HugeIcons.strokeRoundedInformationCircle,
        'Location',
        _detailValue(item['location']),
      ),
      (HugeIcons.strokeRoundedCalendar03, 'Signed in', signedIn),
      (HugeIcons.strokeRoundedClock01, 'Last used', lastUsed),
    ].where((r) => r.$3 != null).toList();

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: scheme.surface,
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              onTap: isCurrent || sessionId == null
                  ? null
                  : () => setState(() {
                      expanded
                          ? expandedSessions.remove(sessionId)
                          : expandedSessions.add(sessionId);
                    }),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: LayoutBuilder(
                  builder: (context, constraints) => Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: isCurrent
                              ? accent.withValues(alpha: 0.10)
                              : scheme.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: HugeIcon(
                          icon: _isDesktop(name)
                              ? HugeIcons.strokeRoundedComputer
                              : HugeIcons.strokeRoundedSmartPhone01,
                          color: isCurrent ? accent : scheme.onSurfaceVariant,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w600,
                                color: scheme.onSurface,
                              ),
                            ),
                            if (lastUsed != null) ...[
                              const SizedBox(height: 3),
                              Text(
                                'Last used $lastUsed',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 10),
                      if (isCurrent)
                        ConstrainedBox(
                          constraints: BoxConstraints(
                            maxWidth: constraints.maxWidth * 0.42,
                          ),
                          child: _currentChip(accent),
                        )
                      else
                        HugeIcon(
                          icon: expanded
                              ? HugeIcons.strokeRoundedArrowUp01
                              : HugeIcons.strokeRoundedArrowDown01,
                          color: scheme.onSurfaceVariant,
                          size: 20,
                        ),
                    ],
                  ),
                ),
              ),
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              alignment: Alignment.topCenter,
              child: expanded
                  ? Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const SizedBox(height: 6),
                          for (final r in rows) _infoRow(r.$1, r.$2, r.$3!),
                          if (!isCurrent) ...[
                            const SizedBox(height: 12),
                            SizedBox(
                              height: 44,
                              child: FilledButton.tonalIcon(
                                onPressed: busy == null
                                    ? () => revoke(item)
                                    : null,
                                style: FilledButton.styleFrom(
                                  backgroundColor: scheme.error.withValues(
                                    alpha: 0.08,
                                  ),
                                  foregroundColor: scheme.error,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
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
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    )
                  : const SizedBox(width: double.infinity),
            ),
          ],
        ),
      ),
    );
  }

  Widget _pagination(int last) {
    final scheme = Theme.of(context).colorScheme;
    final arrowStyle = IconButton.styleFrom(
      backgroundColor: scheme.primary.withValues(alpha: 0.10),
      disabledBackgroundColor: scheme.onSurface.withValues(alpha: 0.06),
    );
    final canGoBack = busy == null && page > 1;
    final canGoForward = busy == null && page < last;
    return Container(
      color: scheme.surface,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton.filledTonal(
            tooltip: 'Previous devices page',
            style: arrowStyle,
            onPressed: canGoBack ? () => setState(() => page--) : null,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowLeft01,
              color: canGoBack ? scheme.primary : scheme.onSurfaceVariant,
              size: 20,
            ),
          ),
          Flexible(
            child: Text(
              'Page $page of $last',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
          ),
          IconButton.filledTonal(
            tooltip: 'Next devices page',
            style: arrowStyle,
            onPressed: canGoForward ? () => setState(() => page++) : null,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedArrowRight01,
              color: canGoForward ? scheme.primary : scheme.onSurfaceVariant,
              size: 20,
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
                    final current = items
                        .where((i) => i['current'] == true)
                        .toList();
                    final others = items
                        .where((i) => i['current'] != true)
                        .toList();
                    final total =
                        (data['total'] as num?)?.toInt() ?? items.length;
                    final last = (data['last_page'] as num?)?.toInt() ?? 1;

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
                                  20,
                                  16,
                                  16,
                                ),
                                children: [
                                  _header(total),
                                  if (error != null) ...[
                                    _notice(
                                      icon: HugeIcons.strokeRoundedAlert02,
                                      text: error!,
                                    ),
                                    const SizedBox(height: 16),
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
                                          const SizedBox(height: 10),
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
                                  if (current.isNotEmpty) ...[
                                    _sectionLabel('This device'),
                                    for (final item in current)
                                      _deviceCard(item),
                                    const SizedBox(height: 8),
                                  ],
                                  if (others.isNotEmpty) ...[
                                    _sectionLabel('Other sessions'),
                                    for (final item in others)
                                      _deviceCard(item),
                                  ],
                                  if (total > 1) ...[
                                    const SizedBox(height: 4),
                                    _signOutAllButton(),
                                  ],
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
