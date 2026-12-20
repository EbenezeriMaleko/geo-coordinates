import 'auth_form_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/auth_provider.dart';
import 'forgot_password_page.dart';
import 'login_page.dart';
import 'register_page.dart';
import 'package:hugeicons/hugeicons.dart';
import '../../../core/localization/app_localizations.dart';
import '../../widget/settings_sheet.dart';

class AccountPage extends ConsumerStatefulWidget {
  const AccountPage({super.key});

  @override
  ConsumerState<AccountPage> createState() => _AccountPageState();
}

class _AccountPageState extends ConsumerState<AccountPage> {
  bool _loggingOut = false;

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider);
    final user = session.user;
    final l10n = context.l10n;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        leading: IconButton(
          icon: HugeIcon(
            icon: HugeIcons.strokeRoundedArrowLeft01,
            color: Theme.of(context).colorScheme.onSurface,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        centerTitle: true,
        title: Text(
          l10n.t('Account'),
          style: GoogleFonts.inter(
            color: scheme.onSurface,
            fontSize: 17,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: scheme.surface,
        elevation: 0,
        actions: [
          if (session.isLoggedIn)
            IconButton(
              onPressed: () async {
                await ref
                    .read(authSessionProvider.notifier)
                    .refreshCurrentUser();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.t('Account refreshed'))),
                  );
                }
              },
              icon: HugeIcon(
                icon: HugeIcons.strokeRoundedRefresh,
                color: Theme.of(context).colorScheme.onSurface,
                size: 20,
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          if (!session.isLoggedIn) ...[
            const SizedBox(height: 16),
            _PanelCard(
              child: Column(
                children: [
                  _ActionTile(
                    title: l10n.t('Sign In'),
                    subtitle: l10n.t(
                      'Connect this device to your cloud account',
                    ),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              const LoginPage(returnToPreviousPage: true),
                        ),
                      );
                    },
                  ),
                  _divider(),
                  _ActionTile(
                    title: l10n.t('Create account'),
                    subtitle: l10n.t('Register a new account for sync access'),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const RegisterPage(),
                        ),
                      );
                    },
                  ),
                  _divider(),
                  _ActionTile(
                    title: l10n.t('Forgot password'),
                    subtitle: l10n.t('Request password reset by email'),
                    onTap: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => const ForgotPasswordPage(),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ] else ...[
            _ProfileCard(
              name: user?.name.isNotEmpty == true
                  ? user!.name
                  : l10n.t('Account'),
              email: user?.email ?? '',
              phone: user?.phone,
              isVerified: session.isVerified,
            ),
            const SizedBox(height: 16),
            _SectionLabel(l10n.t('Profile')),
            _PanelCard(
              child: Column(
                children: [
                  _ActionTile(
                    title: l10n.t('Update profile'),
                    subtitle: l10n.t('Edit name, email and phone number'),
                    onTap: () => _showUpdateProfileSheet(context),
                  ),
                  _divider(),
                  _ActionTile(
                    title: l10n.t('Change password'),
                    subtitle: l10n.t('Update your account password'),
                    onTap: () => _showChangePasswordSheet(context),
                  ),
                  _divider(),
                  _ActionTile(
                    title: l10n.t('Open TaREF web app'),
                    subtitle: l10n.t('Manage your data at ardhi.co.tz'),
                    onTap: () => _openArdhiWebApp(context),
                    trailing: HugeIcon(
                      icon: HugeIcons.strokeRoundedGlobe02,
                      color: scheme.primary,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
            if (!session.isVerified) ...[
              const SizedBox(height: 16),
              _SectionLabel(l10n.t('Verification')),
              _PanelCard(
                child: _ActionTile(
                  title: l10n.t('Resend verification email'),
                  subtitle: l10n.t(
                    'Send a new verification email to {email}',
                    params: {'email': user?.email ?? ''},
                  ),
                  onTap: () async {
                    final result = await ref
                        .read(resendVerificationProvider.notifier)
                        .send();
                    if (!context.mounted || result == null) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(context.l10n.t(result.message))),
                    );
                  },
                  trailing: HugeIcon(
                    icon: HugeIcons.strokeRoundedArrowRight01,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            _SectionLabel(l10n.t('Session')),
            _PanelCard(
              child: _ActionTile(
                title: _loggingOut ? 'Signing out...' : l10n.t('Logout'),
                subtitle: l10n.t(
                  'Stop cloud sync on this device and keep local data',
                ),
                onTap: _loggingOut
                    ? null
                    : () async {
                        setState(() => _loggingOut = true);
                        try {
                          final confirmed = await ref
                              .read(authSessionProvider.notifier)
                              .logout();
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                confirmed
                                    ? l10n.t('Logged out successfully')
                                    : 'Signed out on this device. Server sign-out could not be confirmed. Revoke the session from another signed-in device if needed.',
                              ),
                            ),
                          );
                        } finally {
                          if (mounted) setState(() => _loggingOut = false);
                        }
                      },
                titleColor: scheme.error,
                trailing: _loggingOut
                    ? const SizedBox.square(
                        dimension: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : HugeIcon(
                        icon: HugeIcons.strokeRoundedLogout01,
                        color: scheme.error,
                        size: 20,
                      ),
              ),
            ),
            const SizedBox(height: 16),
            _SectionLabel(l10n.t('Danger zone')),
            _PanelCard(
              child: _ActionTile(
                title: l10n.t('Delete account'),
                subtitle: l10n.t(
                  'Permanently delete your account. You will need your password and email access to confirm.',
                ),
                onTap: () => _showDeleteAccountSheet(context),
                titleColor: scheme.error,
                trailing: HugeIcon(
                  icon: HugeIcons.strokeRoundedDelete02,
                  color: scheme.error,
                  size: 20,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _showUpdateProfileSheet(BuildContext context) =>
      showPreferenceSheet<void>(context, (_) => const _UpdateProfileSheet());

  Future<void> _showChangePasswordSheet(BuildContext context) =>
      showPreferenceSheet<void>(context, (_) => const _ChangePasswordSheet());

  Future<void> _showDeleteAccountSheet(BuildContext context) =>
      showPreferenceSheet<void>(context, (_) => const _DeleteAccountSheet());

  Future<void> _openArdhiWebApp(BuildContext context) async {
    final uri = Uri.parse('https://ardhi.co.tz');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (ok) return;
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.t('Could not open Ardhi web app'))),
    );
  }

  static Widget _divider() =>
      const Divider(height: 1, indent: 16, endIndent: 16);
}

class _ProfileCard extends StatelessWidget {
  final String name;
  final String email;
  final String? phone;
  final bool isVerified;

  const _ProfileCard({
    required this.name,
    required this.email,
    required this.phone,
    required this.isVerified,
  });

  @override
  Widget build(BuildContext context) {
    return _PanelCard(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 24,
                  backgroundColor: Theme.of(context).colorScheme.primary,
                  child: Text(
                    name.isEmpty
                        ? '?'
                        : name.trim().characters.first.toUpperCase(),
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                          if (isVerified)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: HugeIcon(
                                icon: HugeIcons.strokeRoundedCheckmarkCircle01,
                                color:
                                    Theme.of(context).brightness ==
                                        Brightness.dark
                                    ? const Color(0xFF81D9A7)
                                    : const Color(0xFF1B7F46),
                                size: 18,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      if ((phone ?? '').trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Text(
                            phone!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (!isVerified) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: Theme.of(context).brightness == Brightness.dark
                      ? const Color(0xFFB26A00).withValues(alpha: 0.18)
                      : const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  context.l10n.t('Email not verified'),
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? const Color(0xFFFFC36A)
                        : const Color(0xFFB26A00),
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  final String text;

  const _SectionLabel(this.text);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Text(
        text,
        style: TextStyle(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w500,
          fontSize: 14,
        ),
      ),
    );
  }
}

class _PanelCard extends StatelessWidget {
  final Widget child;

  const _PanelCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      elevation: 0,
      shadowColor: Theme.of(context).colorScheme.shadow.withValues(alpha: 0.05),
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: child,
    );
  }
}

class _ActionTile extends StatelessWidget {
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final Color? titleColor;
  final Widget? trailing;

  const _ActionTile({
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.titleColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 15,
                      height: 1.2,
                      fontWeight: FontWeight.w500,
                      color: titleColor ?? scheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 24,
              child: Center(
                child:
                    trailing ??
                    HugeIcon(
                      icon: HugeIcons.strokeRoundedArrowRight01,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UpdateProfileSheet extends ConsumerStatefulWidget {
  const _UpdateProfileSheet();

  @override
  ConsumerState<_UpdateProfileSheet> createState() =>
      _UpdateProfileSheetState();
}

class _UpdateProfileSheetState extends ConsumerState<_UpdateProfileSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authSessionProvider).user;
    _nameController = TextEditingController(text: user?.name ?? '');
    _emailController = TextEditingController(text: user?.email ?? '');
    _phoneController = TextEditingController(text: user?.phone ?? '');
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final user = await ref
        .read(updateProfileProvider.notifier)
        .submit(
          name: _nameController.text.trim(),
          email: _emailController.text.trim(),
          phone: _phoneController.text.trim(),
        );
    if (!mounted || user == null) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.t('Profile updated successfully'))),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(updateProfileProvider);
    final isLoading = state.isLoading;
    final error = state.hasError
        ? context.l10n.t(state.error.toString())
        : null;

    return _SheetFrame(
      title: context.l10n.t('Update profile'),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) ...[
              _SheetError(message: error),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: context.l10n.t('Full name'),
                prefixIcon: AuthFormIcon(icon: HugeIcons.strokeRoundedUser),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? context.l10n.t('Name is required')
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: InputDecoration(
                labelText: context.l10n.t('Email address'),
                prefixIcon: AuthFormIcon(icon: HugeIcons.strokeRoundedMail01),
              ),
              validator: (value) => value == null || value.trim().isEmpty
                  ? context.l10n.t('Email is required')
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: context.l10n.t('Phone number'),
                prefixIcon: AuthFormIcon(icon: HugeIcons.strokeRoundedCall),
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: isLoading ? null : _submit,
                child: isLoading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : Text(context.l10n.t('Save changes')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ChangePasswordSheet extends ConsumerStatefulWidget {
  const _ChangePasswordSheet();

  @override
  ConsumerState<_ChangePasswordSheet> createState() =>
      _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<_ChangePasswordSheet> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscureCurrent = true;
  bool _obscureNew = true;
  bool _obscureConfirm = true;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    final result = await ref
        .read(changePasswordProvider.notifier)
        .submit(
          currentPassword: _currentController.text,
          password: _newController.text,
          passwordConfirmation: _confirmController.text,
        );
    if (!mounted || result == null || !result.success) return;
    Navigator.of(context).pop();
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(context.l10n.t(result.message))));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(changePasswordProvider);
    final isLoading = state.isLoading;
    final error = state.hasError
        ? context.l10n.t(state.error.toString())
        : null;

    return _SheetFrame(
      title: context.l10n.t('Change password'),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (error != null) ...[
              _SheetError(message: error),
              const SizedBox(height: 16),
            ],
            TextFormField(
              controller: _currentController,
              obscureText: _obscureCurrent,
              decoration: _passwordDecoration(
                context.l10n.t('Current password'),
                _obscureCurrent,
                () => setState(() => _obscureCurrent = !_obscureCurrent),
              ),
              validator: (value) => value == null || value.isEmpty
                  ? context.l10n.t('Current password is required')
                  : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _newController,
              obscureText: _obscureNew,
              decoration: _passwordDecoration(
                context.l10n.t('New password'),
                _obscureNew,
                () => setState(() => _obscureNew = !_obscureNew),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return context.l10n.t('New password is required');
                }
                if (value.length < 8) {
                  return context.l10n.t('Minimum 8 characters');
                }
                return null;
              },
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _confirmController,
              obscureText: _obscureConfirm,
              decoration: _passwordDecoration(
                context.l10n.t('Confirm new password'),
                _obscureConfirm,
                () => setState(() => _obscureConfirm = !_obscureConfirm),
              ),
              validator: (value) {
                if (value == null || value.isEmpty) {
                  return context.l10n.t('Confirm your new password');
                }
                if (value != _newController.text) {
                  return context.l10n.t('Passwords do not match');
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 52,
              child: ElevatedButton(
                onPressed: isLoading ? null : _submit,
                child: isLoading
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.5,
                          color: Theme.of(context).colorScheme.onPrimary,
                        ),
                      )
                    : Text(context.l10n.t('Update password')),
              ),
            ),
          ],
        ),
      ),
    );
  }

  InputDecoration _passwordDecoration(
    String label,
    bool obscure,
    VoidCallback toggle,
  ) {
    return InputDecoration(
      labelText: label,
      prefixIcon: const AuthFormIcon(icon: HugeIcons.strokeRoundedLock),
      suffixIcon: IconButton(
        onPressed: toggle,
        icon: HugeIcon(
          icon: obscure
              ? HugeIcons.strokeRoundedViewOff
              : HugeIcons.strokeRoundedView,
          size: 20,
        ),
      ),
    );
  }
}

enum _AccountDeletionStage { request, confirm }

class _DeleteAccountSheet extends ConsumerStatefulWidget {
  const _DeleteAccountSheet();

  @override
  ConsumerState<_DeleteAccountSheet> createState() =>
      _DeleteAccountSheetState();
}

class _DeleteAccountSheetState extends ConsumerState<_DeleteAccountSheet> {
  final _requestFormKey = GlobalKey<FormState>();
  final _confirmFormKey = GlobalKey<FormState>();
  late final TextEditingController _passwordController;
  late final TextEditingController _codeController;
  bool _obscurePassword = true;
  _AccountDeletionStage _stage = _AccountDeletionStage.request;
  String? _bannerMessage;
  bool _bannerIsError = false;

  @override
  void initState() {
    super.initState();
    _passwordController = TextEditingController();
    _codeController = TextEditingController();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(accountDeletionProvider.notifier).reset();
    });
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _requestCode() async {
    if (!(_requestFormKey.currentState?.validate() ?? false)) return;

    final response = await ref
        .read(accountDeletionProvider.notifier)
        .requestDeletion(password: _passwordController.text);

    if (!mounted || response == null) return;

    setState(() {
      _bannerMessage = response.message;
      _bannerIsError = !response.success;
    });

    if (response.success) {
      setState(() {
        _stage = _AccountDeletionStage.confirm;
      });
      _passwordController.clear();
      _codeController.clear();
      return;
    }
  }

  Future<void> _confirmDeletion() async {
    if (!(_confirmFormKey.currentState?.validate() ?? false)) return;

    final response = await ref
        .read(accountDeletionProvider.notifier)
        .confirmDeletion(code: _codeController.text);

    if (!mounted || response == null) return;

    setState(() {
      _bannerMessage = response.message;
      _bannerIsError = !response.success;
    });

    if (!response.success) return;

    final messenger = ScaffoldMessenger.of(context);
    await ref.read(authSessionProvider.notifier).clearLocalSession();
    ref.read(accountDeletionProvider.notifier).reset();
    if (!mounted) return;
    final message = context.l10n.t(response.message);
    Navigator.of(context).pop();
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(accountDeletionProvider);
    final isLoading = state.isLoading;
    final providerError = state.hasError ? state.error.toString() : null;
    final session = ref.watch(authSessionProvider);
    final email = session.user?.email ?? '';
    final bannerText = _bannerIsError
        ? (providerError ?? _bannerMessage)
        : (_bannerMessage ?? providerError);

    return _SheetFrame(
      title: context.l10n.t('Delete account'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.errorContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: Theme.of(
                  context,
                ).colorScheme.error.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                HugeIcon(
                  icon: HugeIcons.strokeRoundedAlert02,
                  color: Theme.of(context).colorScheme.error,
                  size: 24,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    context.l10n.t(
                      'This action is irreversible. All tokens will be revoked and your account data will be deleted after code confirmation.',
                    ),
                    style: GoogleFonts.inter(
                      fontSize: 13,
                      height: 1.45,
                      color: Theme.of(context).colorScheme.onErrorContainer,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _StepChip(
                  label: context.l10n.t('1 Request code'),
                  active: _stage == _AccountDeletionStage.request,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _StepChip(
                  label: context.l10n.t('2 Confirm deletion'),
                  active: _stage == _AccountDeletionStage.confirm,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (bannerText != null) ...[
            _SheetError(message: context.l10n.t(bannerText)),
            const SizedBox(height: 14),
          ],
          Text(
            context.l10n.t('Email address'),
            style: GoogleFonts.inter(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: Theme.of(context).colorScheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Theme.of(context).colorScheme.outline),
            ),
            child: Text(
              email.isEmpty ? context.l10n.t('No email found') : email,
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: _stage == _AccountDeletionStage.request
                ? Form(
                    key: _requestFormKey,
                    child: Column(
                      key: const ValueKey('request-stage'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          autofillHints: const [AutofillHints.password],
                          decoration: InputDecoration(
                            labelText: context.l10n.t('Current password'),
                            prefixIcon: const AuthFormIcon(
                              icon: HugeIcons.strokeRoundedLock,
                              size: 20,
                            ),
                            suffixIcon: IconButton(
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                              icon: HugeIcon(
                                icon: _obscurePassword
                                    ? HugeIcons.strokeRoundedViewOff
                                    : HugeIcons.strokeRoundedView,
                                size: 20,
                              ),
                            ),
                          ),
                          validator: (value) => value == null || value.isEmpty
                              ? context.l10n.t('Current password is required')
                              : null,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          context.l10n.t(
                            'A verification code will be sent to your email address. The request is throttled to 3 times per minute.',
                          ),
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            height: 1.45,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : _requestCode,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFB42318),
                              foregroundColor: Colors.white,
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(
                                    context.l10n.t('Send verification code'),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Form(
                    key: _confirmFormKey,
                    child: Column(
                      key: const ValueKey('confirm-stage'),
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _codeController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            LengthLimitingTextInputFormatter(6),
                          ],
                          decoration: InputDecoration(
                            labelText: context.l10n.t('Verification code'),
                            prefixIcon: AuthFormIcon(
                              icon: HugeIcons.strokeRoundedPinCode,
                              size: 20,
                            ),
                            helperText: context.l10n.t(
                              'Enter the 6-digit code sent to your email.',
                            ),
                          ),
                          validator: (value) =>
                              value == null || value.trim().length != 6
                              ? context.l10n.t(
                                  'Enter the 6-digit verification code',
                                )
                              : null,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          context.l10n.t(
                            'The confirm request is throttled to 6 times per minute.',
                          ),
                          style: GoogleFonts.inter(
                            fontSize: 12,
                            height: 1.45,
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 18),
                        SizedBox(
                          height: 52,
                          child: ElevatedButton(
                            onPressed: isLoading ? null : _confirmDeletion,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFB42318),
                              foregroundColor: Colors.white,
                            ),
                            child: isLoading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: Colors.white,
                                    ),
                                  )
                                : Text(context.l10n.t('Delete my account')),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: isLoading
                              ? null
                              : () {
                                  setState(() {
                                    _stage = _AccountDeletionStage.request;
                                    _bannerMessage = null;
                                    _bannerIsError = false;
                                  });
                                  _codeController.clear();
                                },
                          child: Text(context.l10n.t('Back to password step')),
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _StepChip extends StatelessWidget {
  final String label;
  final bool active;

  const _StepChip({required this.label, required this.active});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: active
            ? Theme.of(context).colorScheme.errorContainer
            : Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: active
              ? Theme.of(context).colorScheme.error.withValues(alpha: 0.35)
              : Theme.of(context).colorScheme.outline,
        ),
      ),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: GoogleFonts.inter(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: active
              ? Theme.of(context).colorScheme.error
              : Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _SheetFrame extends StatelessWidget {
  final String title;
  final Widget child;

  const _SheetFrame({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return SheetFrame(
      accent: Theme.of(context).colorScheme.primary,
      icon: HugeIcons.strokeRoundedUser,
      title: title,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.viewInsetsOf(context).bottom + 4,
        ),
        child: child,
      ),
    );
  }
}

class _SheetError extends StatelessWidget {
  final String message;

  const _SheetError({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: Theme.of(context).colorScheme.error.withValues(alpha: 0.35),
        ),
      ),
      child: Text(
        message,
        style: TextStyle(
          fontSize: 13,
          color: Theme.of(context).colorScheme.onErrorContainer,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }
}
