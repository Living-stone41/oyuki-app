import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import '../../data/providers.dart';
import '../auth/auth_controller.dart';

/// Label above a form field, as on the Figma profile screens.
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 18),
        child: Text(text, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
      );
}

/// Password box with a show/hide eye.
class PasswordInput extends StatefulWidget {
  const PasswordInput({super.key, required this.controller, this.validator, this.hint});

  final TextEditingController controller;
  final FormFieldValidator<String>? validator;
  final String? hint;

  @override
  State<PasswordInput> createState() => _PasswordInputState();
}

class _PasswordInputState extends State<PasswordInput> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _hidden,
      validator: widget.validator,
      decoration: InputDecoration(
        hintText: widget.hint,
        suffixIcon: IconButton(
          icon: Icon(
            _hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
            color: AppColors.green,
            size: 20,
          ),
          onPressed: () => setState(() => _hidden = !_hidden),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------- profile details

/// Figma "Profile Details": edit full name, email and phone.
/// The username can't be changed (it's what people log in with).
class ProfileDetailsScreen extends ConsumerStatefulWidget {
  const ProfileDetailsScreen({super.key});

  @override
  ConsumerState<ProfileDetailsScreen> createState() => _ProfileDetailsScreenState();
}

class _ProfileDetailsScreenState extends ConsumerState<ProfileDetailsScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _name.text = user?.fullName ?? '';
    _email.text = user?.email ?? '';
    _phone.text = user?.phone ?? '';
  }

  @override
  void dispose() {
    for (final c in [_name, _email, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final user = ref.read(authProvider).user;
    if (user == null) return;

    final name = _name.text.trim();
    final email = _email.text.trim();
    final phone = _phone.text.trim();
    if (name == user.fullName && email == user.email && phone == (user.phone ?? '')) {
      context.pop();
      return;
    }

    setState(() => _saving = true);
    try {
      await ref.read(authProvider.notifier).updateProfile(
            fullName: name == user.fullName ? null : name,
            email: email == user.email ? null : email,
            phone: phone == (user.phone ?? '') ? null : phone,
          );
      if (!mounted) return;
      showSnack(context, 'Profile updated');
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const Scaffold();

    return Scaffold(
      appBar: AppBar(title: const Text('Profile Details')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const FieldLabel('Username'),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
              decoration: BoxDecoration(
                color: AppColors.field,
                borderRadius: BorderRadius.circular(kRadius),
              ),
              child: Text(user.username, style: const TextStyle(color: AppColors.muted)),
            ),
            const FieldLabel('Full name'),
            TextFormField(
              controller: _name,
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(hintText: 'e.g. Ada Okafor'),
            ),
            const FieldLabel('Email address'),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              textInputAction: TextInputAction.next,
              validator: (v) =>
                  (v == null || !v.contains('@')) ? 'Enter a valid email address' : null,
            ),
            const FieldLabel('Phone number'),
            TextFormField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(hintText: '+234 800 000 0000'),
            ),
            if ((user.phone ?? '').isNotEmpty && user.smsCodesAvailable) ...[
              const SizedBox(height: 6),
              Text(
                user.phoneVerified
                    ? 'Verified'
                    : 'Not verified yet. Verify it under Two-step login to get codes by text.',
                style: TextStyle(
                  fontSize: 12,
                  color: user.phoneVerified ? AppColors.green : AppColors.muted,
                ),
              ),
            ],
            const SizedBox(height: 28),
            PrimaryButton(label: 'Save changes', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

// ----------------------------------------------------------- change password

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _old = TextEditingController();
  final _new = TextEditingController();
  final _confirm = TextEditingController();
  bool _saving = false;

  @override
  void dispose() {
    for (final c in [_old, _new, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      await ref.read(authProvider.notifier).changePassword(_old.text, _new.text);
      if (!mounted) return;
      showSnack(context, 'Password changed');
      context.pop();
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: Form(
        key: _form,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: [
            const FieldLabel('Current password'),
            PasswordInput(
              controller: _old,
              validator: (v) => (v == null || v.isEmpty) ? 'Enter your current password' : null,
            ),
            const FieldLabel('New password'),
            PasswordInput(
              controller: _new,
              validator: (v) => (v == null || v.length < 8) ? 'Use at least 8 characters' : null,
            ),
            const FieldLabel('Confirm new password'),
            PasswordInput(
              controller: _confirm,
              validator: (v) => v != _new.text ? "Passwords don't match" : null,
            ),
            const SizedBox(height: 28),
            PrimaryButton(label: 'Change password', loading: _saving, onPressed: _save),
          ],
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ delete account

/// Asks for the password, then deletes the account and signs out.
Future<void> confirmDeleteAccount(BuildContext context, WidgetRef ref) async {
  final deleted = await showDialog<bool>(
    context: context,
    builder: (_) => const _DeleteAccountDialog(),
  );
  if (deleted == true && context.mounted) {
    showSnack(context, 'Your account has been deleted');
  }
}

class _DeleteAccountDialog extends ConsumerStatefulWidget {
  const _DeleteAccountDialog();

  @override
  ConsumerState<_DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<_DeleteAccountDialog> {
  final _password = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (_password.text.isEmpty) {
      setState(() => _error = 'Enter your password');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authProvider.notifier).deleteAccount(_password.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Delete account?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This permanently closes your Oyuki account. You will be signed out and '
            "won't be able to log in again. Past orders stay on record for the stores.",
            style: TextStyle(color: AppColors.muted, fontSize: 13),
          ),
          const SizedBox(height: 16),
          PasswordInput(controller: _password, hint: 'Your password'),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, style: const TextStyle(color: AppColors.red, fontSize: 13)),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(false),
          style: TextButton.styleFrom(foregroundColor: AppColors.muted),
          child: const Text('Cancel'),
        ),
        TextButton(
          onPressed: _busy ? null : _delete,
          style: TextButton.styleFrom(foregroundColor: AppColors.red),
          child: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Delete'),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------- two-step login

/// Turn two-step login on (code by email or text) or off, and verify the
/// phone number so codes can be texted.
class TwoFactorScreen extends ConsumerStatefulWidget {
  const TwoFactorScreen({super.key});

  @override
  ConsumerState<TwoFactorScreen> createState() => _TwoFactorScreenState();
}

class _TwoFactorScreenState extends ConsumerState<TwoFactorScreen> {
  bool _saving = false;
  bool _sendingCode = false;
  bool _codeSent = false;
  bool _verifying = false;
  String _phoneCode = '';
  String? _devCode;
  final _boxes = GlobalKey<OtpBoxesState>();

  Future<void> _choose(String method) async {
    final user = ref.read(authProvider).user;
    if (user == null || method == user.twoFactorMethod || _saving) return;
    final password = await _askPassword();
    if (password == null || !mounted) return;
    setState(() => _saving = true);
    try {
      final updated = await ref.read(apiProvider).setTwoFactor(method, password);
      ref.read(authProvider.notifier).replaceUser(updated);
      if (mounted) {
        showSnack(context, method == 'NONE' ? 'Two-step login is off' : 'Two-step login is on');
      }
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<String?> _askPassword() {
    final controller = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Confirm your password'),
        content: PasswordInput(controller: controller, hint: 'Your password'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            style: TextButton.styleFrom(foregroundColor: AppColors.muted),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendPhoneCode() async {
    setState(() => _sendingCode = true);
    try {
      final code = await ref.read(apiProvider).sendPhoneCode();
      if (!mounted) return;
      setState(() {
        _codeSent = true;
        _devCode = code;
      });
      showSnack(context, 'We texted you a code');
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _sendingCode = false);
    }
  }

  Future<void> _verifyPhone() async {
    if (_phoneCode.length != 6 || _verifying) return;
    setState(() => _verifying = true);
    try {
      final updated = await ref.read(apiProvider).verifyPhone(_phoneCode);
      ref.read(authProvider.notifier).replaceUser(updated);
      if (!mounted) return;
      setState(() => _codeSent = false);
      showSnack(context, 'Phone number verified');
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(authProvider).user;
    if (user == null) return const Scaffold();

    Widget option(String method, IconData icon, String title, String subtitle,
        {bool enabled = true, bool soon = false}) {
      final selected = user.twoFactorMethod == method;
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: AppCard(
          color: selected ? AppColors.greenSoft : AppColors.card,
          onTap: enabled && !_saving ? () => _choose(method) : null,
          child: Row(
            children: [
              Icon(icon, color: enabled ? AppColors.green : AppColors.faint),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: enabled ? AppColors.ink : AppColors.faint,
                        )),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  ],
                ),
              ),
              if (soon)
                const Pill('Soon', color: AppColors.muted, background: AppColors.field, dot: false)
              else
                Icon(
                  selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                  color: selected ? AppColors.green : AppColors.faint,
                ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Two-step login')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const Text(
            'With two-step login on, logging in also needs a 6-digit code we send you, '
            'so nobody can get in with your password alone.',
            style: TextStyle(color: AppColors.muted, height: 1.4),
          ),
          const SizedBox(height: 18),
          if (_saving) const LinearProgressIndicator(),
          option('NONE', Icons.lock_open_rounded, 'Off', 'Log in with your password only'),
          option('EMAIL', Icons.mail_outline_rounded, 'Code by email', 'Sent to ${user.email}'),
          if (!user.smsCodesAvailable)
            option('SMS', Icons.sms_outlined, 'Code by text message', 'Coming soon',
                enabled: false, soon: true)
          else ...[
            option(
              'SMS',
              Icons.sms_outlined,
              'Code by text message',
              user.phoneVerified ? 'Sent to ${user.phone}' : 'Verify your phone number below first',
              enabled: user.phoneVerified,
            ),
            ..._phoneSection(user),
          ],
        ],
      ),
    );
  }

  List<Widget> _phoneSection(AppUser user) {
    final hasPhone = (user.phone ?? '').isNotEmpty;
    return [
          const SizedBox(height: 18),
          const Text('Phone number', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          if (!hasPhone)
            AppCard(
              onTap: () => context.push('${user.homePath}/profile-details'),
              child: const Row(
                children: [
                  Icon(Icons.add_call, color: AppColors.green),
                  SizedBox(width: 12),
                  Expanded(child: Text('Add your phone number in Profile details')),
                  Icon(Icons.chevron_right_rounded, color: AppColors.green),
                ],
              ),
            )
          else if (user.phoneVerified)
            Row(
              children: [
                const Icon(Icons.verified_rounded, color: AppColors.green),
                const SizedBox(width: 8),
                Text('${user.phone} is verified'),
              ],
            )
          else ...[
            Text('${user.phone} is not verified yet.', style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 10),
            if (!_codeSent)
              SecondaryButton(
                label: _sendingCode ? 'Sending...' : 'Text me a code',
                icon: Icons.sms_outlined,
                onPressed: _sendingCode ? null : _sendPhoneCode,
              )
            else ...[
              OtpBoxes(
                key: _boxes,
                onChanged: (c) => setState(() => _phoneCode = c),
                onCompleted: (_) => _verifyPhone(),
              ),
              if (kDebugMode && _devCode != null)
                TextButton(
                  onPressed: () => _boxes.currentState?.setCode(_devCode!),
                  child: Text('Dev code: $_devCode (tap to use)'),
                ),
              const SizedBox(height: 10),
              PrimaryButton(label: 'Verify phone', loading: _verifying, onPressed: _verifyPhone),
              TextButton(
                onPressed: _sendingCode ? null : _sendPhoneCode,
                child: const Text('Send a new code'),
              ),
            ],
          ],
    ];
  }
}
