import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:hugeicons/hugeicons.dart';

import '../../../core/network/api_client.dart';
import '../../../core/theme/app_tokens.dart';
import '../../auth/providers/auth_provider.dart';
import '../../workspaces/workspace_provider.dart';

class RecordCustomFieldValue {
  const RecordCustomFieldValue({
    required this.name,
    required this.type,
    required this.value,
  });

  final String name;
  final String type;
  final Object? value;

  factory RecordCustomFieldValue.fromJson(Map<String, dynamic> json) {
    return RecordCustomFieldValue(
      name: json['name']?.toString().trim() ?? '',
      type: json['type']?.toString().trim() ?? 'text',
      value: json['value'],
    );
  }

  String get displayValue {
    if (type == 'boolean') {
      return value == true
          ? 'Yes'
          : value == false
          ? 'No'
          : 'Not set';
    }
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? 'Not set' : text;
  }
}

class RecordCustomFieldsSummary extends ConsumerStatefulWidget {
  const RecordCustomFieldsSummary({
    super.key,
    required this.record,
    required this.company,
    this.client,
  });

  final String record;
  final int? company;
  final http.Client? client;

  @override
  ConsumerState<RecordCustomFieldsSummary> createState() =>
      _RecordCustomFieldsSummaryState();
}

class _RecordCustomFieldsSummaryState
    extends ConsumerState<RecordCustomFieldsSummary> {
  late final http.Client client = widget.client ?? http.Client();
  late final String token;
  List<RecordCustomFieldValue> fields = const [];
  bool loading = true;
  String? error;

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
            ApiClient.uri('/lands/${widget.record}/custom-fields'),
            headers: headers,
          )
          .timeout(ApiClient.timeout);
      if (!current) return;
      final decoded = jsonDecode(response.body);
      if (response.statusCode < 200 || response.statusCode >= 300) {
        throw Exception(
          decoded is Map
              ? decoded['message'] ?? 'Custom fields could not be loaded.'
              : 'Custom fields could not be loaded.',
        );
      }
      final data = decoded is Map ? decoded['data'] : null;
      final rawFields = data is Map ? data['fields'] : null;
      if (rawFields is! List) throw Exception('Invalid custom-field response.');
      final loaded = rawFields
          .whereType<Map>()
          .map(
            (field) => RecordCustomFieldValue.fromJson(
              Map<String, dynamic>.from(field),
            ),
          )
          .where((field) => field.name.isNotEmpty)
          .toList();
      setState(() => fields = loaded);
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

  @override
  Widget build(BuildContext context) {
    ref.watch(authSessionProvider);
    ref.watch(workspaceProvider);
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              HugeIcon(
                icon: HugeIcons.strokeRoundedNote01,
                size: 17,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Custom fields',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: colors.onSurface,
                  ),
                ),
              ),
              if (!loading)
                IconButton(
                  tooltip: 'Refresh custom fields',
                  visualDensity: VisualDensity.compact,
                  onPressed: load,
                  icon: HugeIcon(
                    icon: HugeIcons.strokeRoundedRefresh,
                    size: 17,
                    color: colors.primary,
                  ),
                ),
            ],
          ),
          Divider(height: 20, color: colors.outlineVariant),
          if (!current)
            const _SummaryMessage(
              icon: HugeIcons.strokeRoundedAlertCircle,
              text: 'Workspace changed. Reopen this record.',
            )
          else if (loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            )
          else if (error != null)
            _SummaryMessage(
              icon: HugeIcons.strokeRoundedAlertCircle,
              text: error!,
              actionLabel: 'Retry',
              onAction: load,
            )
          else if (fields.isEmpty)
            const _SummaryMessage(
              icon: HugeIcons.strokeRoundedInformationCircle,
              text: 'No custom fields have been added to this record.',
            )
          else
            for (var index = 0; index < fields.length; index++) ...[
              _CustomFieldRow(field: fields[index]),
              if (index != fields.length - 1)
                Divider(height: 20, color: colors.outlineVariant),
            ],
        ],
      ),
    );
  }
}

class _CustomFieldRow extends StatelessWidget {
  const _CustomFieldRow({required this.field});

  final RecordCustomFieldValue field;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final icon = switch (field.type) {
      'number' => HugeIcons.strokeRoundedCalculator01,
      'date' => HugeIcons.strokeRoundedCalendar03,
      'boolean' => HugeIcons.strokeRoundedCheckmarkCircle02,
      _ => HugeIcons.strokeRoundedNote01,
    };
    final unset = field.displayValue == 'Not set';
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Theme.of(
              context,
            ).colorScheme.primary.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(AppRadii.medium),
          ),
          child: HugeIcon(
            icon: icon,
            size: 17,
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                field.name,
                style: TextStyle(
                  fontSize: 11,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                field.displayValue,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: unset ? FontWeight.w400 : FontWeight.w500,
                  color: unset
                      ? colors.onSurfaceVariant
                      : colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SummaryMessage extends StatelessWidget {
  const _SummaryMessage({
    required this.icon,
    required this.text,
    this.actionLabel,
    this.onAction,
  });

  final List<List<dynamic>> icon;
  final String text;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          HugeIcon(icon: icon, size: 18, color: colors.onSurfaceVariant),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(onPressed: onAction, child: Text(actionLabel!)),
        ],
      ),
    );
  }
}
