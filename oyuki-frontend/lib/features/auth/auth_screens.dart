import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme.dart';
import '../../core/widgets.dart';
import '../../data/models.dart';
import 'auth_controller.dart';

/// Passed to the OTP screen after registering.
class OtpArgs {
  const OtpArgs({required this.userId, required this.email, this.debugOtp});
  final int userId;
  final String email;
  final String? debugOtp;
}

/// "ad***@gmail.com"
String maskEmail(String email) {
  final at = email.indexOf('@');
  if (at <= 0) return email;
  final name = email.substring(0, at);
  final shown = name.length <= 2 ? name : name.substring(0, 2);
  return '$shown***${email.substring(at)}';
}

/// Shared layout of the Figma auth screens: green back arrow, "Oyuki",
/// a big title and subtitle, then the form.
class _AuthScaffold extends StatelessWidget {
  const _AuthScaffold({
    required this.title,
    required this.subtitle,
    required this.children,
    this.footer,
  });

  final String title;
  final Widget subtitle;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final canPop = context.canPop();
    return Scaffold(
      appBar: canPop ? AppBar() : null,
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(24, canPop ? 8 : 48, 24, 32),
          children: [
            const Text(
              'Oyuki',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColors.greenDark,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              title,
              style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, height: 1.15),
            ),
            const SizedBox(height: 10),
            DefaultTextStyle.merge(
              style: const TextStyle(color: AppColors.muted, fontSize: 14, height: 1.3),
              child: subtitle,
            ),
            const SizedBox(height: 28),
            ...children,
          ],
        ),
      ),
      bottomNavigationBar: footer == null
          ? null
          : Container(
              decoration: const BoxDecoration(
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  child: footer,
                ),
              ),
            ),
    );
  }
}

/// Uppercase field label ("EMAIL ADDRESS").
class _Label extends StatelessWidget {
  const _Label(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 16),
        child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
      );
}

/// "Already have an account? Log in" style line with an underlined link.
class _LinkLine extends StatelessWidget {
  const _LinkLine(this.text, this.link, this.onTap);
  final String text;
  final String link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        style: const TextStyle(fontSize: 14, color: AppColors.ink),
        children: [
          TextSpan(text: '$text '),
          TextSpan(
            text: link,
            style: const TextStyle(
              color: AppColors.greenDark,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
              decorationColor: AppColors.greenDark,
            ),
            recognizer: TapGestureRecognizer()..onTap = onTap,
          ),
        ],
      ),
      textAlign: TextAlign.center,
    );
  }
}

String? _required(String? value) =>
    (value == null || value.trim().isEmpty) ? 'This field is required' : null;

class _PasswordField extends StatefulWidget {
  const _PasswordField({
    required this.controller,
    this.validator,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onSubmitted;
  String get hint => '••••••••••••';

  @override
  State<_PasswordField> createState() => _PasswordFieldState();
}

class _PasswordFieldState extends State<_PasswordField> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: widget.controller,
      obscureText: _hidden,
      onFieldSubmitted: widget.onSubmitted,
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

/// Shows the code in debug builds when the backend runs with DEBUG=True
/// (real email isn't set up yet, so the server returns it).
class _DevCodeHint extends StatelessWidget {
  const _DevCodeHint({required this.code, required this.onUse});
  final String code;
  final VoidCallback onUse;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.only(left: 12),
      decoration: BoxDecoration(
        color: AppColors.amberSoft,
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Row(
        children: [
          const Icon(Icons.bug_report_outlined, color: AppColors.amber, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text('Dev code: $code', style: const TextStyle(fontSize: 13))),
          TextButton(onPressed: onUse, child: const Text('Use it')),
        ],
      ),
    );
  }
}

// -------------------------------------------------------------------- login

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final challenge = await ref.read(authProvider.notifier).login(_username.text, _password.text);
      // Signed in: the router moves to the right home screen automatically.
      // Two-step login: ask for the code first.
      if (challenge != null && mounted) context.push('/login-code', extra: challenge);
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return _AuthScaffold(
      title: 'Welcome back',
      subtitle: const Text('Log in to shop fresh produce, manage your store or your deliveries.'),
      footer: _LinkLine("Don't have an account?", 'Sign up', () => context.push('/register')),
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label('Username'),
              TextFormField(
                controller: _username,
                textInputAction: TextInputAction.next,
                autocorrect: false,
                textCapitalization: TextCapitalization.none,
                decoration: const InputDecoration(hintText: 'johndoe'),
                validator: _required,
              ),
              const _Label('Password'),
              _PasswordField(
                controller: _password,
                validator: _required,
                onSubmitted: (_) => _submit(),
              ),
            ],
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => context.push('/forgot-password'),
            child: const Text('Forgot password?'),
          ),
        ),
        const SizedBox(height: 12),
        PrimaryButton(label: 'Log In', loading: _busy, onPressed: _submit),
      ],
    );
  }
}

// ----------------------------------------------------------------- register

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  String _role = 'CUSTOMER';
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_username, _email, _phone, _password, _confirm]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      final result = await ref.read(authProvider.notifier).register(
            username: _username.text,
            email: _email.text,
            phone: _phone.text,
            password: _password.text,
            role: _role,
          );
      if (!mounted) return;
      context.push(
        '/verify-otp',
        extra: OtpArgs(
          userId: result.userId,
          email: _email.text.trim(),
          debugOtp: result.debugOtp,
        ),
      );
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final (title, subtitle) = switch (_role) {
      'SELLER' => ('Sell on Oyuki', 'Create a vendor account to list your products and receive orders.'),
      'RIDER' => ('Deliver with Oyuki', 'Create a rider account to receive and complete deliveries.'),
      _ => ('Create Account', 'Join us today. Enter your details below to set up your profile'),
    };

    return _AuthScaffold(
      title: title,
      subtitle: Text(subtitle),
      footer: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _LinkLine('Already have an account?', 'Log in', () => context.go('/login')),
          const SizedBox(height: 8),
          if (_role == 'CUSTOMER')
            _LinkLine('Want to sell on oyuki?', 'Join here', () => setState(() => _role = 'SELLER'))
          else
            _LinkLine('Want to shop instead?', 'Join here', () => setState(() => _role = 'CUSTOMER')),
          if (_role != 'RIDER') ...[
            const SizedBox(height: 8),
            _LinkLine('Delivery partner?', 'Join here', () => setState(() => _role = 'RIDER')),
          ],
        ],
      ),
      children: [
        Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _Label('Username'),
              TextFormField(
                controller: _username,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: 'johndoe'),
                validator: _required,
              ),
              const _Label('Email address'),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: 'johndoe1819@gmail.com'),
                validator: (v) {
                  if (_required(v) != null) return _required(v);
                  return v!.contains('@') ? null : 'Enter a valid email';
                },
              ),
              const _Label('Phone number (optional)'),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(hintText: '+234 800 000 0000'),
              ),
              const _Label('Password'),
              _PasswordField(
                controller: _password,
                validator: (v) => (v == null || v.length < 8) ? 'Use at least 8 characters' : null,
              ),
              const _Label('Confirm password'),
              _PasswordField(
                controller: _confirm,
                validator: (v) => v != _password.text ? "Passwords don't match" : null,
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        PrimaryButton(label: 'Sign Up', loading: _busy, onPressed: _submit),
      ],
    );
  }
}

// ---------------------------------------------------------------------- otp

class OtpScreen extends ConsumerStatefulWidget {
  const OtpScreen({super.key, required this.args});
  final OtpArgs? args;

  @override
  ConsumerState<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends ConsumerState<OtpScreen> {
  final _boxes = GlobalKey<OtpBoxesState>();
  String _code = '';
  bool _busy = false;

  /// The server makes you wait 30 seconds between codes.
  static const _wait = 30;
  int _secondsLeft = _wait;
  Timer? _timer;
  bool _resending = false;
  late String? _devCode = widget.args?.debugOtp;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsLeft = _wait);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _resend() async {
    final args = widget.args;
    if (args == null || _resending || _secondsLeft > 0) return;
    setState(() => _resending = true);
    try {
      final code = await ref.read(authProvider.notifier).resendOtp(args.userId);
      if (!mounted) return;
      setState(() => _devCode = code ?? _devCode);
      showSnack(context, 'We sent you a new code');
      _startCountdown();
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  Future<void> _submit() async {
    final args = widget.args;
    if (args == null || _busy) return;
    if (_code.length != 6) {
      showSnack(context, 'Enter the 6-digit code', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).verifyOtp(args.userId, _code);
      // Signed in: the router opens the home screen.
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    if (args == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.mark_email_unread_outlined,
          title: 'Start from sign up',
          message: 'Create your account first and we will send you a code.',
          actionLabel: 'Go to sign up',
          onAction: () => context.go('/register'),
        ),
      );
    }
    return _AuthScaffold(
      title: 'OTP Verification',
      subtitle: Text.rich(TextSpan(children: [
        const TextSpan(text: 'We sent a six-digit code to\n'),
        TextSpan(
          text: maskEmail(args.email),
          style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600),
        ),
      ])),
      children: [
        OtpBoxes(
          key: _boxes,
          onChanged: (c) => setState(() => _code = c),
          onCompleted: (_) => _submit(),
        ),
        if (kDebugMode && _devCode != null)
          _DevCodeHint(code: _devCode!, onUse: () => _boxes.currentState?.setCode(_devCode!)),
        const SizedBox(height: 16),
        Row(
          children: [
            const Expanded(
              child: Text(
                "Didn't get it? Check your spam folder.",
                style: TextStyle(color: AppColors.muted, fontSize: 14),
              ),
            ),
            TextButton(
              onPressed: _secondsLeft > 0 || _resending ? null : _resend,
              child: Text(_secondsLeft > 0 ? 'Resend in ${_secondsLeft}s' : 'Resend code'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        GestureDetector(
          onTap: () => context.go('/login'),
          child: const Text(
            'Already have an account? Log in',
            style: TextStyle(color: AppColors.greenDark, fontSize: 14),
          ),
        ),
        const SizedBox(height: 28),
        PrimaryButton(label: 'Sign Up', loading: _busy, onPressed: _submit),
      ],
    );
  }
}

// ---------------------------------------------------------- forgot password

enum _ResetStep { email, code, password }

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  final _boxes = GlobalKey<OtpBoxesState>();
  _ResetStep _step = _ResetStep.email;
  String _code = '';
  bool _busy = false;
  String? _debugOtp;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _sendCode({bool resend = false}) async {
    if (!_email.text.contains('@')) {
      showSnack(context, 'Enter the email on your account', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      _debugOtp = await ref.read(authProvider.notifier).forgotPassword(_email.text);
      if (!mounted) return;
      setState(() => _step = _ResetStep.code);
      if (resend) showSnack(context, 'A new code is on its way');
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _verifyCode() {
    if (_code.length != 6) {
      showSnack(context, 'Enter the 6-digit code', error: true);
      return;
    }
    // The backend checks the code together with the new password.
    setState(() => _step = _ResetStep.password);
  }

  Future<void> _reset() async {
    if (_password.text.length < 8) {
      showSnack(context, 'Use at least 8 characters', error: true);
      return;
    }
    if (_password.text != _confirm.text) {
      showSnack(context, "Passwords don't match", error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).resetPassword(
            email: _email.text,
            code: _code,
            newPassword: _password.text,
          );
      if (!mounted) return;
      showSnack(context, 'Password changed. You can log in now.');
      context.go('/login');
    } catch (e) {
      // Usually a wrong or expired code: let them enter it again.
      if (mounted) {
        showSnack(context, e, error: true);
        setState(() => _step = _ResetStep.code);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    switch (_step) {
      case _ResetStep.email:
        return _AuthScaffold(
          title: 'Forgot your password?',
          subtitle: const Text("Enter the email on your account and we'll send you a reset code."),
          children: [
            const _Label('Email address'),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autocorrect: false,
              decoration: const InputDecoration(hintText: 'johndoe1819@gmail.com'),
              onSubmitted: (_) => _sendCode(),
            ),
            const SizedBox(height: 28),
            PrimaryButton(label: 'Send code', loading: _busy, onPressed: _sendCode),
          ],
        );
      case _ResetStep.code:
        return _AuthScaffold(
          title: 'Forgot your password?',
          subtitle: Text('Enter reset code sent to ${maskEmail(_email.text.trim())}'),
          children: [
            OtpBoxes(key: _boxes, onChanged: (c) => setState(() => _code = c)),
            if (kDebugMode && _debugOtp != null)
              _DevCodeHint(code: _debugOtp!, onUse: () => _boxes.currentState?.setCode(_debugOtp!)),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                style: TextButton.styleFrom(padding: EdgeInsets.zero, foregroundColor: AppColors.greenDark),
                onPressed: _busy ? null : () => _sendCode(resend: true),
                child: const Text('Resend code'),
              ),
            ),
            const SizedBox(height: 20),
            PrimaryButton(label: 'Verify', onPressed: _verifyCode),
          ],
        );
      case _ResetStep.password:
        return _AuthScaffold(
          title: 'Create a new password',
          subtitle: const Text('Choose a password you have not used before.'),
          children: [
            const _Label('New password'),
            _PasswordField(controller: _password),
            const _Label('Confirm password'),
            _PasswordField(controller: _confirm, onSubmitted: (_) => _reset()),
            const SizedBox(height: 28),
            PrimaryButton(label: 'Reset password', loading: _busy, onPressed: _reset),
          ],
        );
    }
  }
}

// --------------------------------------------------------- two-step login

/// Second step of login: the code we emailed or texted.
class LoginCodeScreen extends ConsumerStatefulWidget {
  const LoginCodeScreen({super.key, required this.challenge});
  final LoginChallenge? challenge;

  @override
  ConsumerState<LoginCodeScreen> createState() => _LoginCodeScreenState();
}

class _LoginCodeScreenState extends ConsumerState<LoginCodeScreen> {
  final _boxes = GlobalKey<OtpBoxesState>();
  late LoginChallenge? _challenge = widget.challenge;
  String _code = '';
  bool _busy = false;
  bool _resending = false;
  int _secondsLeft = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _timer?.cancel();
    setState(() => _secondsLeft = 30);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() => _secondsLeft--);
      if (_secondsLeft <= 0) t.cancel();
    });
  }

  Future<void> _submit() async {
    final challenge = _challenge;
    if (challenge == null || _busy) return;
    if (_code.length != 6) {
      showSnack(context, 'Enter the 6-digit code', error: true);
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(authProvider.notifier).verifyLoginCode(challenge.challenge, _code);
      // Signed in: the router opens the home screen.
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resend() async {
    final challenge = _challenge;
    if (challenge == null || _resending || _secondsLeft > 0) return;
    setState(() => _resending = true);
    try {
      final next = await ref.read(authProvider.notifier).resendLoginCode(challenge.challenge);
      if (!mounted) return;
      setState(() => _challenge = next);
      showSnack(context, 'We sent you a new code');
      _startCountdown();
    } catch (e) {
      if (mounted) showSnack(context, e, error: true);
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final challenge = _challenge;
    if (challenge == null) {
      return Scaffold(
        appBar: AppBar(),
        body: EmptyState(
          icon: Icons.lock_clock_outlined,
          title: 'Log in again',
          message: 'Your login code has expired.',
          actionLabel: 'Go to log in',
          onAction: () => context.go('/login'),
        ),
      );
    }
    final bySms = challenge.method == 'SMS';
    return _AuthScaffold(
      title: 'Enter your code',
      subtitle: Text.rich(TextSpan(children: [
        TextSpan(text: bySms ? 'We texted a six-digit code to\n' : 'We emailed a six-digit code to\n'),
        TextSpan(
          text: challenge.sentTo,
          style: const TextStyle(color: AppColors.ink, fontWeight: FontWeight.w600),
        ),
      ])),
      children: [
        OtpBoxes(
          key: _boxes,
          onChanged: (c) => setState(() => _code = c),
          onCompleted: (_) => _submit(),
        ),
        if (kDebugMode && challenge.debugCode != null)
          _DevCodeHint(
            code: challenge.debugCode!,
            onUse: () => _boxes.currentState?.setCode(challenge.debugCode!),
          ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                bySms ? "Didn't get it? It can take a minute." : "Didn't get it? Check your spam folder.",
                style: const TextStyle(color: AppColors.muted, fontSize: 14),
              ),
            ),
            TextButton(
              onPressed: _secondsLeft > 0 || _resending ? null : _resend,
              child: Text(_secondsLeft > 0 ? 'Resend in ${_secondsLeft}s' : 'Resend code'),
            ),
          ],
        ),
        const SizedBox(height: 28),
        PrimaryButton(label: 'Log In', loading: _busy, onPressed: _submit),
      ],
    );
  }
}
