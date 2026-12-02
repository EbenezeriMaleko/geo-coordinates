import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:hugeicons/hugeicons.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/widgets/app_feedback.dart';
import '../../../core/widgets/app_layout.dart';
import '../../auth/providers/auth_provider.dart';
import '../../workspaces/workspace_page_style.dart';
import '../../workspaces/workspace_provider.dart';

class RecordPointSelfCheck {
  const RecordPointSelfCheck({
    required this.pointId,
    required this.label,
    required this.differenceMeters,
    required this.toleranceMeters,
    required this.deviceAccuracyMeters,
    required this.withinTolerance,
    required this.checkerName,
    required this.createdAt,
  });

  final int pointId;
  final String? label;
  final double differenceMeters;
  final double toleranceMeters;
  final double deviceAccuracyMeters;
  final bool withinTolerance;
  final String? checkerName;
  final DateTime? createdAt;

  factory RecordPointSelfCheck.fromJson(Map<String, dynamic> json) {
    double number(String key) {
      final value = json[key];
      return value is num
          ? value.toDouble()
          : double.tryParse(value?.toString() ?? '') ?? 0;
    }

    final checker = json['checker'];
    return RecordPointSelfCheck(
      pointId: (json['land_point_id'] as num?)?.toInt() ?? 0,
      label: json['point_label']?.toString(),
      differenceMeters: number('difference_meters'),
      toleranceMeters: number('tolerance_meters'),
      deviceAccuracyMeters: number('device_accuracy_meters'),
      withinTolerance: json['within_tolerance'] == true,
      checkerName: checker is Map ? checker['name']?.toString() : null,
      createdAt: DateTime.tryParse(json['created_at']?.toString() ?? ''),
    );
  }
}

class RecordSelfCheckPage extends ConsumerStatefulWidget {
  const RecordSelfCheckPage({
    super.key,
    required this.record,
    required this.company,
    this.pointLabels = const {},
    this.client,
  });

  final String record;
  final int? company;
  final Map<int, String> pointLabels;
  final http.Client? client;

  @override
  ConsumerState<RecordSelfCheckPage> createState() =>
      _RecordSelfCheckPageState();
}

class _RecordSelfCheckPageState extends ConsumerState<RecordSelfCheckPage> {
  late final http.Client client = widget.client ?? http.Client();
  late final String token;
  List<RecordPointSelfCheck> checks = const [];
  String? error;
  bool loading = true;

  bool get current =>
      mounted &&
      ref.read(authSessionProvider).token == token &&
      ref.read(authSessionProvider).isVerified &&
      ref.read(workspaceProvider).activeCompanyId == widget.company &&
      !ref.read(workspaceProvider).isLoading;

  @override
  void initState() {
    super.initState();
    token = ref.read(authSessionProvider).token;
    Future.microtask(load);
  }

  @override
  void dispose() {
    client.close();
    super.dispose();
  }

  Future<void> load() async {
    if (!current) return;
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final headers = ApiClient.jsonHeaders(bearerToken: token)
        ..remove('X-Company-Id');
      if (widget.company != null) headers['X-Company-Id'] = '${widget.company}';
      final response = await client
          .get(
            ApiClient.uri('/lands/${widget.record}/point-checks'),
            headers: headers,
          )
          .timeout(ApiClient.timeout);
      if (!current) return;
      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          decoded is Map
              ? decoded['message'] ?? 'Self-check results could not be loaded.'
              : 'Self-check results could not be loaded.',
        );
      }
      final data = decoded is Map ? decoded['data'] : null;
      if (data is! List) throw Exception('Invalid self-check response.');
      setState(() {
        checks = data
            .whereType<Map>()
            .map(
              (item) => RecordPointSelfCheck.fromJson(
                Map<String, dynamic>.from(item),
              ),
            )
            .toList();
      });
    } catch (failure) {
      if (current) {
        setState(
          () => error = failure.toString().replaceFirst('Exception: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String formatDate(DateTime? value) {
    if (value == null) return 'Date unavailable';
    final local = value.toLocal();
    return '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')}/${local.year} '
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(authSessionProvider);
    ref.watch(workspaceProvider);
    final accent = Theme.of(context).colorScheme.primary;
    return WorkspaceScaffold(
      company: widget.company != null,
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            size: 22,
            color: accent,
          ),
        ),
        title: const Text('Self-check results'),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: loading ? null : load,
            icon: HugeIcon(
              icon: HugeIcons.strokeRoundedRefresh,
              size: 20,
              color: accent,
            ),
          ),
        ],
      ),
      body: !current
          ? const Center(
              child: Text('Workspace or account changed. Reopen this record.'),
            )
          : loading
          ? const AppLoadingState(label: 'Loading self-check results')
          : error != null
          ? ListView(
              padding: const EdgeInsets.all(AppSpacing.md),
              children: [
                AppFeedbackBanner(
                  title: 'Self-check results could not be loaded',
                  message: error!,
                  type: AppFeedbackType.error,
                  actionLabel: 'Retry',
                  onAction: load,
                ),
              ],
            )
          : checks.isEmpty
          ? const AppEmptyState(
              icon: HugeIcons.strokeRoundedCheckmarkCircle02,
              title: 'No self-check results',
              message:
                  'No point verification has been recorded for this record.',
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              children: [
                AppFeedbackBanner(
                  title: checks.every((check) => check.withinTolerance)
                      ? 'All checked points are within tolerance'
                      : 'Some points require attention',
                  message: checks.every((check) => check.withinTolerance)
                      ? '${checks.length} latest point checks passed.'
                      : 'Review points marked outside the allowed tolerance.',
                  type: checks.every((check) => check.withinTolerance)
                      ? AppFeedbackType.success
                      : AppFeedbackType.warning,
                ),
                const SizedBox(height: 16),
                for (var index = 0; index < checks.length; index++)
                  _SelfCheckCard(
                    check: checks[index],
                    fallbackLabel:
                        widget.pointLabels[checks[index].pointId] ??
                        (checks[index].pointId > 0
                            ? 'Point #${checks[index].pointId}'
                            : 'Point ${index + 1}'),
                    dateLabel: formatDate(checks[index].createdAt),
                  ),
              ],
            ),
    );
  }
}

class _SelfCheckCard extends StatelessWidget {
  const _SelfCheckCard({
    required this.check,
    required this.fallbackLabel,
    required this.dateLabel,
  });

  final RecordPointSelfCheck check;
  final String fallbackLabel;
  final String dateLabel;

  @override
  Widget build(BuildContext context) {
    final color = check.withinTolerance
        ? const Color(0xFF15803D)
        : const Color(0xFFB45309);
    final label = check.label?.trim().isNotEmpty == true
        ? check.label!.trim()
        : fallbackLabel;
    return AppSurface(
      margin: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadii.large),
                ),
                child: HugeIcon(
                  icon: check.withinTolerance
                      ? HugeIcons.strokeRoundedCheckmarkCircle02
                      : HugeIcons.strokeRoundedAlertCircle,
                  size: 21,
                  color: color,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      check.withinTolerance
                          ? 'Within tolerance'
                          : 'Outside tolerance',
                      style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 24),
          _metric(
            context,
            'Difference',
            '${check.differenceMeters.toStringAsFixed(2)} m',
          ),
          _metric(
            context,
            'Allowed tolerance',
            '${check.toleranceMeters.toStringAsFixed(2)} m',
          ),
          _metric(
            context,
            'Device accuracy',
            '${check.deviceAccuracyMeters.toStringAsFixed(2)} m',
          ),
          _metric(context, 'Checked by', check.checkerName ?? 'Unknown user'),
          _metric(context, 'Checked at', dateLabel, last: true),
        ],
      ),
    );
  }

  Widget _metric(
    BuildContext context,
    String label,
    String value, {
    bool last = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 10),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: colors.onSurfaceVariant),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: colors.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
