import 'dart:convert';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../auth/providers/auth_provider.dart';
import '../widget/app_backarrow.dart';
import 'workspace_provider.dart';
import 'workspace_page_style.dart';

final memberSearchProvider = FutureProvider.autoDispose
    .family<Map<String, dynamic>, ({String search, int page})>((
      ref,
      query,
    ) async {
      ref.watch(workspaceProvider);
      final session = ref.watch(authSessionProvider);
      final response = await ApiClient.getJson(
        '/organization/member-options',
        bearerToken: session.token,
        queryParameters: {'search': query.search, 'page': query.page},
      );
      if (response.statusCode != 200) {
        throw Exception('Unable to search company members.');
      }
      return Map<String, dynamic>.from(
        jsonDecode(response.body)['data'] as Map,
      );
    });

class TeamMemberPicker extends ConsumerStatefulWidget {
  const TeamMemberPicker({
    super.key,
    required this.team,
    required this.onAdded,
  });
  final int team;
  final VoidCallback onAdded;
  @override
  ConsumerState<TeamMemberPicker> createState() => _TeamMemberPickerState();
}

class _TeamMemberPickerState extends ConsumerState<TeamMemberPicker> {
  String search = '';
  int page = 1;
  bool busy = false;
  String? error;
  Timer? debounce;
  @override
  void dispose() {
    debounce?.cancel();
    super.dispose();
  }

  String _initials(String name) {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length > 1) return (parts.first[0] + parts[1][0]).toUpperCase();
    return parts.first[0].toUpperCase();
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String message,
    Widget? action,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: colors.primary.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 30, color: colors.primary),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: colors.onSurfaceVariant,
              ),
            ),
            if (action != null) ...[const SizedBox(height: 12), action],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final company = ref.watch(workspaceProvider).activeCompanyId;
    final colors = Theme.of(context).colorScheme;
    final query = (search: search, page: page);
    final results = search.length >= 2
        ? ref.watch(memberSearchProvider(query))
        : null;
    return WorkspaceScaffold(
      company: true,
      appBar: AppBar(
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        elevation: 0,
        iconTheme: IconThemeData(color: colors.onSurface),
        leading: const AppBackButton(),
        title: const Text('Add team member'),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Container(
              color: colors.surface,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
              child: TextField(
                enabled: !busy,
                decoration: InputDecoration(
                  labelText: 'Company member',
                  hintText: 'Search name or email',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: colors.onSurfaceVariant,
                  ),
                  filled: true,
                  fillColor: colors.onSurface.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  disabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(color: colors.primary, width: 1.5),
                  ),
                ),
                onSubmitted: (value) => setState(() {
                  search = value.trim();
                  page = 1;
                }),
                onChanged: (value) {
                  debounce?.cancel();
                  debounce = Timer(const Duration(milliseconds: 350), () {
                    if (mounted) {
                      setState(() {
                        search = value.trim();
                        page = 1;
                      });
                    }
                  });
                },
                textInputAction: TextInputAction.search,
              ),
            ),
            if (error != null)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.error.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(Icons.error_outline, size: 18, color: colors.error),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        error!,
                        style: TextStyle(fontSize: 12.5, color: colors.error),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: results == null
                  ? _emptyState(
                      icon: Icons.person_search_outlined,
                      title: 'Find a company member',
                      message:
                          'Search by name or email to add someone to this team.',
                    )
                  : results.when(
                      loading: () =>
                          const Center(child: CircularProgressIndicator()),
                      error: (_, _) => _emptyState(
                        icon: Icons.wifi_off_rounded,
                        title: 'Unable to load members',
                        message: 'Check your connection and try again.',
                        action: TextButton(
                          onPressed: () =>
                              ref.invalidate(memberSearchProvider(query)),
                          child: const Text('Retry member search'),
                        ),
                      ),
                      data: (data) {
                        final members = (data['data'] as List)
                            .whereType<Map>()
                            .toList();
                        final lastPage =
                            (data['last_page'] as num?)?.toInt() ?? 1;
                        return Column(
                          children: [
                            Expanded(
                              child: members.isEmpty
                                  ? _emptyState(
                                      icon: Icons.person_search_outlined,
                                      title: 'No matching members',
                                      message:
                                          'Try another name or email address.',
                                    )
                                  : ListView.builder(
                                      padding: const EdgeInsets.fromLTRB(
                                        16,
                                        12,
                                        16,
                                        20,
                                      ),
                                      itemCount: members.length,
                                      itemBuilder: (context, index) {
                                        final member = members[index];
                                        final name =
                                            member['name']?.toString() ?? '';
                                        final email =
                                            member['email']?.toString() ?? '';
                                        return Padding(
                                          padding: const EdgeInsets.only(
                                            bottom: 10,
                                          ),
                                          child: Material(
                                            color: colors.surfaceContainerLow,
                                            borderRadius: BorderRadius.circular(
                                              16,
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: Padding(
                                              padding: const EdgeInsets.all(12),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    width: 44,
                                                    height: 44,
                                                    decoration: BoxDecoration(
                                                      color: colors.primary
                                                          .withValues(
                                                            alpha: 0.10,
                                                          ),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    alignment: Alignment.center,
                                                    child: Text(
                                                      _initials(name),
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w800,
                                                        color: colors.primary,
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        Text(
                                                          name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                          style: TextStyle(
                                                            fontSize: 14,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            color: colors
                                                                .onSurface,
                                                          ),
                                                        ),
                                                        if (email.isNotEmpty)
                                                          Text(
                                                            email,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontSize: 12.5,
                                                              color: colors
                                                                  .onSurfaceVariant,
                                                            ),
                                                          ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  IconButton.filledTonal(
                                                    tooltip: 'Add member',
                                                    onPressed: busy
                                                        ? null
                                                        : () async {
                                                            setState(() {
                                                              busy = true;
                                                              error = null;
                                                            });
                                                            try {
                                                              final token = ref
                                                                  .read(
                                                                    authSessionProvider,
                                                                  )
                                                                  .token;
                                                              if (company !=
                                                                  ref
                                                                      .read(
                                                                        workspaceProvider,
                                                                      )
                                                                      .activeCompanyId) {
                                                                throw Exception(
                                                                  'Workspace changed.',
                                                                );
                                                              }
                                                              final response =
                                                                  await ApiClient.postJson(
                                                                    '/organization/teams/${widget.team}/members',
                                                                    bearerToken:
                                                                        token,
                                                                    body: {
                                                                      'membership_id':
                                                                          member['id'],
                                                                    },
                                                                  );
                                                              if (response.statusCode <
                                                                      200 ||
                                                                  response.statusCode >=
                                                                      300) {
                                                                throw Exception(
                                                                  'Unable to add this member. Check team access and retry.',
                                                                );
                                                              }
                                                              if (!mounted) {
                                                                return;
                                                              }
                                                              widget.onAdded();
                                                              Navigator.of(
                                                                this.context,
                                                              ).pop();
                                                            } catch (failure) {
                                                              if (mounted) {
                                                                setState(() {
                                                                  busy = false;
                                                                  error = failure
                                                                      .toString()
                                                                      .replaceFirst(
                                                                        'Exception: ',
                                                                        '',
                                                                      );
                                                                });
                                                              }
                                                            }
                                                          },
                                                    icon: const Icon(
                                                      Icons.person_add_alt_1,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                            ),
                            if (lastPage > 1)
                              SafeArea(
                                top: false,
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      IconButton(
                                        tooltip: 'Previous page',
                                        onPressed: page > 1
                                            ? () => setState(() => page--)
                                            : null,
                                        icon: const Icon(
                                          Icons.chevron_left_rounded,
                                        ),
                                      ),
                                      Text(
                                        'Page $page of $lastPage',
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: colors.onSurface,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: 'Next page',
                                        onPressed: page < lastPage
                                            ? () => setState(() => page++)
                                            : null,
                                        icon: const Icon(
                                          Icons.chevron_right_rounded,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
