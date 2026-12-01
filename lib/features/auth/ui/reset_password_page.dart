import 'auth_form_icon.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../providers/auth_provider.dart';
import '../../../core/localization/app_localizations.dart';
import '../../../core/widgets/app_feedback.dart';

class ResetPasswordPage extends ConsumerStatefulWidget {
  final String initialEmail;

  const ResetPasswordPage({super.key, this.initialEmail = ''});

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _tokenController;
  late final TextEditingController _emailController;
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;

  @override
  void initState() {
    super.initState();
    _tokenController = TextEditingController();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _tokenController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    FocusScope.of(context).unfocus();

    final result = await ref
        .read(resetPasswordProvider.notifier)
        .submit(
          token: _tokenController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          passwordConfirmation: _confirmController.text,
        );

    if (!mounted || result == null || !result.success) return;

    AppFeedback.success(context, context.l10n.t(result.message));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final state = ref.watch(resetPasswordProvider);
    final isLoading = state.isLoading;
    final error = state.hasError ? l10n.t(state.error.toString()) : null;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.t('Reset Password'))),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  l10n.t(
                    'Enter the reset token from email and choose a new password.',
                  ),
                  style: GoogleFonts.poppins(
                    fontSize: 15,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),
                if (error != null) ...[
                  AppFeedbackBanner(
                    message: error,
                    type: AppFeedbackType.error,
                  ),
                  const SizedBox(height: 20),
                ],
                TextFormField(
                  controller: _tokenController,
                  decoration: InputDecoration(
                    labelText: l10n.t('Reset token'),
                    prefixIcon: AuthFormIcon(
                      icon: HugeIcons.strokeRoundedPasswordValidation,
                      size: 20,
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.t('Token is required');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: l10n.t('Email address'),
                    prefixIcon: AuthFormIcon(
                      icon: HugeIcons.strokeRoundedMail01,
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return l10n.t('Email is required');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _passwordController,
                  obscureText: _obscurePassword,
                  decoration: InputDecoration(
                    labelText: l10n.t('New password'),
                    prefixIcon: const AuthFormIcon(
                      icon: HugeIcons.strokeRoundedLock,
                      size: 20,
                    ),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                      icon: HugeIcon(
                        icon: _obscurePassword
                            ? HugeIcons.strokeRoundedViewOff
                            : HugeIcons.strokeRoundedView,
                        size: 20,
                      ),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return l10n.t('Password is required');
                    }
                    if (value.length < 8) {
                      return l10n.t('Minimum 8 characters');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _confirmController,
                  obscureText: _obscureConfirm,
                  decoration: InputDecoration(
                    labelText: l10n.t('Confirm password'),
                    prefixIcon: const AuthFormIcon(
                      icon: HugeIcons.strokeRoundedLock,
                      size: 20,
                    ),
                    suffixIcon: IconButton(
                      onPressed: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                      icon: HugeIcon(
                        icon: _obscureConfirm
                            ? HugeIcons.strokeRoundedViewOff
                            : HugeIcons.strokeRoundedView,
                        size: 20,
                      ),
                    ),
                  ),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return l10n.t('Confirm your password');
                    }
                    if (value != _passwordController.text) {
                      return l10n.t('Passwords do not match');
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: isLoading ? null : _submit,
                    child: isLoading
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: Colors.white,
                            ),
                          )
                        : Text(l10n.t('Reset password')),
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
