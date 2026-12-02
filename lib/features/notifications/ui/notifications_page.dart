import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/network/api_client.dart';
import '../../auth/providers/auth_provider.dart';
import '../../widget/app_backarrow.dart';
import '../services/push_notification_service.dart';

class NotificationsPage extends ConsumerStatefulWidget {
  const NotificationsPage({super.key});

  @override
  ConsumerState<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends ConsumerState<NotificationsPage> {
  final List<_InboxItem> _items = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _pushEnabled = false;
  int _unreadCount = 0;
  int _page = 1;
  int _lastPage = 1;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ── Logic (unchanged) ─────────────────────────────────────────

  Future<void> _load({bool more = false}) async {
    final session = ref.read(authSessionProvider);
    if (!session.isLoggedIn) {
      setState(() {
        _loading = false;
        _error = 'Sign in to view notifications.';
      });
      return;
    }
    if (more) {
      if (_loadingMore || _page >= _lastPage) return;
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
        _page = 1;
      });
    }
    try {
      final response = await ApiClient.getJson(
        '/notifications',
        bearerToken: session.token,
        queryParameters: {'page': more ? _page + 1 : 1},
        tag: 'notifications.inbox',
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Notifications could not be loaded.');
      }
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final rows = (json['data'] as List? ?? [])
          .whereType<Map>()
          .map((row) => _InboxItem.fromJson(row.cast<String, dynamic>()))
          .toList();
      final meta = (json['meta'] as Map?)?.cast<String, dynamic>() ?? {};
      if (!mounted) return;
      setState(() {
        if (more) {
          _items.addAll(rows);
          _page++;
        } else {
          _items
            ..clear()
            ..addAll(rows);
          _page = 1;
        }
        _lastPage = (meta['last_page'] as num?)?.toInt() ?? 1;
        _unreadCount = (meta['unread_count'] as num?)?.toInt() ?? _unreadCount;
        _error = null;
      });
      _pushEnabled = await PushNotificationService.instance.isEnabled(session);
      if (mounted) setState(() {});
    } catch (_) {
      if (mounted && more) {
        _showMessage(
          'More notifications could not be loaded. Scroll to retry.',
        );
      } else if (mounted) {
        setState(
          () => _error =
              'Could not load notifications. Check your connection and retry.',
        );
      }
    } finally {
      if (mounted) {
        setState(() {
          _loading = false;
          _loadingMore = false;
        });
      }
    }
  }

  Future<void> _markRead(_InboxItem item) async {
    if (item.readAt != null) return;
    final session = ref.read(authSessionProvider);
    setState(() {
      item.readAt = DateTime.now().toIso8601String();
      _unreadCount = (_unreadCount - 1).clamp(0, 1 << 30).toInt();
    });
    try {
      final response = await ApiClient.patchJson(
        '/notifications/${item.id}/read',
        body: const {},
        bearerToken: session.token,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Request failed');
      }
    } catch (_) {
      await _load();
    }
  }

  Future<void> _markAllRead() async {
    final session = ref.read(authSessionProvider);
    try {
      final response = await ApiClient.postJsonNoBody(
        '/notifications/read-all',
        bearerToken: session.token,
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception('Request failed');
      }
      if (mounted) {
        setState(() {
          for (final item in _items) {
            item.readAt ??= DateTime.now().toIso8601String();
          }
          _unreadCount = 0;
        });
      }
    } catch (_) {
      if (mounted) _showMessage('Notifications could not be marked as read.');
    }
  }

  Future<void> _setPushEnabled(bool value) async {
    final session = ref.read(authSessionProvider);
    try {
      if (value) {
        final enabled = await PushNotificationService.instance.enable(session);
        if (!enabled && mounted) {
          _showMessage(
            'Push permission was declined. Your inbox will still work.',
          );
        }
        if (mounted) setState(() => _pushEnabled = enabled);
      } else {
        await PushNotificationService.instance.disable(session);
        if (mounted) setState(() => _pushEnabled = false);
      }
    } catch (error) {
      if (mounted) {
        _showMessage(
          error.toString().replaceFirst('PushNotificationException: ', ''),
        );
      }
    }
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  // ── UI helpers ────────────────────────────────────────────────

  String _timeAgo(DateTime date) {
    final diff = DateTime.now().difference(date);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
    if (diff.inHours < 24) return '${diff.inHours} h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return MaterialLocalizations.of(context).formatMediumDate(date);
  }

  Widget _pushCard() {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final available = PushNotificationService.instance.isAvailable;
    return Container(
      margin: EdgeInsets.fromLTRB(16, 16, 16, 4),
      padding: EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: HugeIcon(
              icon: HugeIcons.strokeRoundedNotification01,
              color: accent,
              size: 20,
            ),
          ),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Mobile push notifications',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurface,
                  ),
                ),
                SizedBox(height: 2),
                Text(
                  available
                      ? 'Optional alerts on this device'
                      : 'Push delivery is not configured for this app build',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          Switch.adaptive(
            value: _pushEnabled,
            onChanged: available ? _setPushEnabled : null,
            activeThumbColor: accent,
          ),
        ],
      ),
    );
  }

  Widget _notificationCard(_InboxItem item) {
    final scheme = Theme.of(context).colorScheme;
    final accent = scheme.primary;
    final unread = item.readAt == null;

    return Padding(
      padding: EdgeInsets.only(bottom: 10),
      child: Material(
        color: unread
            ? accent.withValues(alpha: 0.06)
            : scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () async {
            unawaited(_markRead(item));
            await showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              useSafeArea: true,
              backgroundColor: scheme.surface,
              builder: (_) => _NotificationDetailsSheet(item: item),
            );
          },
          child: Padding(
            padding: EdgeInsets.all(14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: unread
                        ? accent.withValues(alpha: 0.10)
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedMegaphone01,
                    color: unread ? accent : scheme.onSurfaceVariant,
                    size: 20,
                  ),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.title,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: unread
                                    ? FontWeight.w500
                                    : FontWeight.w500,
                                color: scheme.onSurface,
                              ),
                            ),
                          ),
                          if (unread) ...[
                            SizedBox(width: 8),
                            Container(
                              width: 8,
                              height: 8,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                          ],
                        ],
                      ),
                      if (item.body.isNotEmpty) ...[
                        SizedBox(height: 4),
                        Text(
                          item.body,
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.4,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                      SizedBox(height: 8),
                      Row(
                        children: [
                          HugeIcon(
                            icon: HugeIcons.strokeRoundedClock01,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                            size: 13,
                          ),
                          SizedBox(width: 5),
                          Text(
                            _timeAgo(item.createdAt),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _content() {
    final scheme = Theme.of(context).colorScheme;
    if (_loading) {
      return Center(child: CircularProgressIndicator(color: scheme.primary));
    }

    if (_error != null) {
      return _StatusView(
        icon: HugeIcons.strokeRoundedWifiOff01,
        message: _error!,
        action: FilledButton.tonal(
          onPressed: () => _load(),
          child: const Text('Retry'),
        ),
      );
    }

    if (_items.isEmpty) {
      return const _StatusView(
        icon: HugeIcons.strokeRoundedNotification01,
        message: 'You are all caught up.',
      );
    }

    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification.metrics.extentAfter < 240 &&
            !_loadingMore &&
            _page < _lastPage) {
          _load(more: true);
        }
        return false;
      },
      child: RefreshIndicator(
        color: scheme.primary,
        onRefresh: () => _load(),
        child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          itemCount: _items.length + (_loadingMore ? 1 : 0),
          itemBuilder: (context, index) {
            if (index == _items.length) {
              return Padding(
                padding: const EdgeInsets.all(16),
                child: Center(
                  child: SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: scheme.primary,
                    ),
                  ),
                ),
              );
            }
            return _notificationCard(_items[index]);
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unread = _unreadCount;
    final accent = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Theme.of(context).colorScheme.surface,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        iconTheme: IconThemeData(
          color: Theme.of(context).colorScheme.onSurface,
        ),
        leading: AppBackButton(),
        centerTitle: true,
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Notifications',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            if (unread > 0) ...[
              SizedBox(width: 8),
              Container(
                padding: EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$unread',
                  style: TextStyle(
                    color: Theme.of(context).colorScheme.onPrimary,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
        actions: [
          if (unread > 0)
            IconButton(
              tooltip: 'Mark all as read',
              onPressed: _markAllRead,
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedCheckmarkCircle02,
                color: Theme.of(context).colorScheme.onSurface,
                size: 22,
              ),
            ),
          IconButton(
            tooltip: 'Refresh',
            onPressed: _loading ? null : () => _load(),
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedRefresh,
              color: Theme.of(context).colorScheme.onSurface,
              size: 22,
            ),
          ),
          SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          _pushCard(),
          Expanded(child: _content()),
        ],
      ),
    );
  }
}

class _InboxItem {
  final String id;
  final String title;
  final String body;
  final DateTime createdAt;
  String? readAt;
  final Map<String, dynamic> data;

  _InboxItem({
    required this.id,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.readAt,
    required this.data,
  });

  factory _InboxItem.fromJson(Map<String, dynamic> json) {
    final data = (json['data'] as Map?)?.cast<String, dynamic>() ?? {};
    return _InboxItem(
      id: json['id']?.toString() ?? '',
      title: data['title']?.toString() ?? 'TaREF GPS update',
      body: data['body']?.toString() ?? '',
      data: data,
      createdAt:
          DateTime.tryParse(json['created_at']?.toString() ?? '') ??
          DateTime.now(),
      readAt: json['read_at']?.toString(),
    );
  }
}

class _NotificationDetailsSheet extends StatelessWidget {
  const _NotificationDetailsSheet({required this.item});

  final _InboxItem item;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final localizations = MaterialLocalizations.of(context);
    final receivedAt =
        '${localizations.formatMediumDate(item.createdAt)} · '
        '${localizations.formatTimeOfDay(TimeOfDay.fromDateTime(item.createdAt))}';

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: HugeIcon(
                    icon: HugeIcons.strokeRoundedMegaphone01,
                    color: colors.primary,
                    size: 21,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Notification details',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Text(
              item.title,
              style: theme.textTheme.titleLarge?.copyWith(
                fontSize: 18,
                fontWeight: FontWeight.w500,
                color: colors.onSurface,
              ),
            ),
            if (item.body.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                item.body,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 20),
            Divider(color: colors.outlineVariant),
            const SizedBox(height: 12),
            Row(
              children: [
                HugeIcon(
                  icon: HugeIcons.strokeRoundedClock01,
                  color: colors.onSurfaceVariant,
                  size: 16,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Received $receivedAt',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Close'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusView extends StatelessWidget {
  final dynamic icon;
  final String message;
  final Widget? action;
  const _StatusView({required this.icon, required this.message, this.action});

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: Theme.of(
                context,
              ).colorScheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(18),
            ),
            alignment: Alignment.center,
            child: HugeIcon(
              icon: icon,
              color: Theme.of(context).colorScheme.primary,
              size: 30,
            ),
          ),
          SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[SizedBox(height: 12), action!],
        ],
      ),
    ),
  );
}
