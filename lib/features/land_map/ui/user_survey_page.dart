import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:hive/hive.dart';

import '../services/survey_queue.dart';
import '../services/survey_sync_service.dart';
import '../../../core/localization/app_localizations.dart';

class UserSurveyPage extends StatefulWidget {
  const UserSurveyPage({super.key});

  @override
  State<UserSurveyPage> createState() => _UserSurveyPageState();
}

class _UserSurveyPageState extends State<UserSurveyPage> {
  static const _roles = [
    'Surveyor',
    'Engineer',
    'Land professional',
    'Researcher',
    'Other',
  ];
  static const _difficulties = [
    'GPS accuracy',
    'Saving or editing records',
    'Offline use or syncing',
    'Navigation',
    'Coordinates or datums',
    'Finding features',
    'Nothing is difficult',
    'Other',
  ];

  final _commentController = TextEditingController();
  String? _role;
  String? _difficulty;
  int? _satisfaction;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_role == null || _difficulty == null || _satisfaction == null) {
      setState(
        () => _error = context.l10n.t(
          'Please answer the three required questions.',
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await SurveyQueue(Hive.box('landbox')).enqueue(
        role: _role!,
        difficulty: _difficulty!,
        satisfaction: _satisfaction!,
        comment: _commentController.text,
      );
      unawaited(SurveySyncService(Hive.box('landbox')).syncPending());
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (_) {
      if (!mounted) return;
      setState(
        () =>
            _error = context.l10n.t('Could not save your response. Try again.'),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final primary = colors.primary;
    final l10n = context.l10n;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: Icon(Icons.arrow_back_rounded, color: colors.onSurface),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          l10n.t('Share your experience'),
          style: GoogleFonts.poppins(
            color: colors.onSurface,
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: colors.surface,
        elevation: 0.5,
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.chat_bubble_outline_rounded,
                    color: colors.onPrimaryContainer,
                    size: 28,
                  ),
                  const SizedBox(height: 14),
                  Text(
                    l10n.t('Help us improve TaREF'),
                    style: GoogleFonts.poppins(
                      color: colors.onPrimaryContainer,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    l10n.t(
                      'A few quick answers will help us understand what works and what needs attention.',
                    ),
                    style: GoogleFonts.poppins(
                      color: colors.onPrimaryContainer,
                      fontSize: 13,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            _sectionCard(
              children: [
                _label(l10n.t('What is your role? *')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _role,
                  isExpanded: true,
                  decoration: _fieldDecoration(
                    hint: l10n.t('Select your role'),
                    icon: Icons.work_outline_rounded,
                  ),
                  items: _roles
                      .map(
                        (role) => DropdownMenuItem(
                          value: role,
                          child: Text(l10n.t(role)),
                        ),
                      )
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _role = value),
                ),
                const SizedBox(height: 20),
                _label(l10n.t('What is most difficult? *')),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: _difficulty,
                  isExpanded: true,
                  decoration: _fieldDecoration(
                    hint: l10n.t('Choose one area'),
                    icon: Icons.help_outline_rounded,
                  ),
                  items: _difficulties
                      .map(
                        (difficulty) => DropdownMenuItem(
                          value: difficulty,
                          child: Text(l10n.t(difficulty)),
                        ),
                      )
                      .toList(),
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _difficulty = value),
                ),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              children: [
                _label(l10n.t('Overall, how satisfied are you? *')),
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (var score = 1; score <= 5; score++) ...[
                      if (score > 1) const SizedBox(width: 8),
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: _satisfaction == score,
                          label: l10n.satisfaction(score),
                          child: InkWell(
                            onTap: _saving
                                ? null
                                : () => setState(() => _satisfaction = score),
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 160),
                              height: 48,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _satisfaction == score
                                    ? primary
                                    : colors.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: _satisfaction == score
                                      ? primary
                                      : colors.outlineVariant,
                                ),
                              ),
                              child: Text(
                                '$score',
                                style: GoogleFonts.poppins(
                                  color: _satisfaction == score
                                      ? colors.onPrimary
                                      : colors.onSurface,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _hint(l10n.t('Very dissatisfied')),
                    _hint(l10n.t('Very satisfied')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            _sectionCard(
              children: [
                _label(l10n.t('Anything else? (optional)')),
                const SizedBox(height: 8),
                TextField(
                  controller: _commentController,
                  enabled: !_saving,
                  maxLength: 1000,
                  minLines: 3,
                  maxLines: 5,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _fieldDecoration(
                    hint: l10n.t('Tell us more about your experience'),
                    icon: Icons.notes_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    color: colors.onPrimaryContainer,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      l10n.t(
                        'Optional survey. No coordinates or saved records are collected. Your response stays on this device until it can be sent. We will retry automatically when the server is available.',
                      ),
                      style: GoogleFonts.poppins(
                        color: colors.onPrimaryContainer,
                        fontSize: 12,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.errorContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _error!,
                  style: GoogleFonts.poppins(
                    color: colors.onErrorContainer,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          decoration: BoxDecoration(
            color: colors.surface,
            border: Border(top: BorderSide(color: colors.outlineVariant)),
          ),
          child: SizedBox(
            height: 52,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: colors.onPrimary,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                _saving ? l10n.t('Saving…') : l10n.t('Save response'),
                style: GoogleFonts.poppins(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({required List<Widget> children}) {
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
        children: children,
      ),
    );
  }

  Widget _label(String text) => Text(
    text,
    style: GoogleFonts.poppins(
      color: Theme.of(context).colorScheme.onSurface,
      fontSize: 13,
      fontWeight: FontWeight.w600,
    ),
  );

  Widget _hint(String text) => Text(
    text,
    style: GoogleFonts.poppins(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      fontSize: 11,
    ),
  );

  InputDecoration _fieldDecoration({
    required String hint,
    required IconData icon,
  }) {
    final colors = Theme.of(context).colorScheme;
    return InputDecoration(
      hintText: hint,
      hintStyle: GoogleFonts.poppins(
        color: colors.onSurfaceVariant,
        fontSize: 14,
      ),
      prefixIcon: Icon(icon, color: colors.onSurfaceVariant, size: 20),
      filled: true,
      fillColor: colors.surfaceContainerLow,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: colors.primary, width: 1.8),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    );
  }
}
