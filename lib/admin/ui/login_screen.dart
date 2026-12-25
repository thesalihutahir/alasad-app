import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../../ui/widgets/lion.dart';
import '../auth.dart';
import '../errors.dart';

/// Dark brand background with the website's admin-login photo faintly behind it.
class AdminBackdrop extends StatelessWidget {
  const AdminBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF5A3F20), Brand.brownDark, Color(0xFF2B1D0D)], stops: [0, 0.45, 1]),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Same picture as the website's /admin/login page, kept subtle.
          Opacity(
            opacity: 0.16,
            child: Image.asset('assets/images/sheikh1.webp', fit: BoxFit.cover, alignment: const Alignment(0, -0.3)),
          ),
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x00432E16), Color(0x66432E16), Color(0xE62B1D0D)], stops: [0, 0.5, 1]),
            ),
          ),
          child,
        ],
      ),
    );
  }
}

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.auth, required this.onSignedIn});
  final AdminAuth auth;
  final Future<void> Function() onSignedIn;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late final _email = TextEditingController(text: widget.auth.email);
  final _password = TextEditingController();
  bool _hide = true;
  bool _busy = false;
  String? _error;
  String? _notice;

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (_email.text.trim().isEmpty || _password.text.isEmpty) {
      setState(() => _error = 'Enter your email and password.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await widget.auth.signIn(_email.text, _password.text);
      await widget.onSignedIn();
    } catch (e) {
      if (mounted) setState(() => _error = plainError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    if (_email.text.trim().isEmpty) {
      setState(() => _error = 'Enter your email address above first, then choose "Forgot password".');
      return;
    }
    await widget.auth.sendPasswordReset(_email.text);
    if (mounted) {
      setState(() {
        _error = null;
        _notice = 'If that address belongs to an administrator, a password reset link has been sent.';
      });
    }
  }

  InputDecoration _deco(String label, {Widget? suffix}) => InputDecoration(
    labelText: label.toUpperCase(),
    labelStyle: const TextStyle(fontSize: 11, color: Brand.muted, fontWeight: FontWeight.w700, letterSpacing: 0.4),
    floatingLabelBehavior: FloatingLabelBehavior.always,
    filled: true,
    fillColor: Colors.white,
    suffixIcon: suffix,
    contentPadding: const EdgeInsets.fromLTRB(16, 18, 16, 14),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Brand.line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: const BorderSide(color: Brand.gold, width: 1.5),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.brownDark,
      body: AdminBackdrop(
        child: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 40, 24, 24),
            children: [
              Center(
                child: CustomPaint(
                  size: const Size(140, 140),
                  painter: LionPainter(draw: 1, fill: 1, fillColor: Brand.beige, strokeColor: Brand.beige),
                ),
              ),
              const SizedBox(height: 18),
              Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  decoration: BoxDecoration(color: Brand.gold.withValues(alpha: 0.18), borderRadius: BorderRadius.circular(14)),
                  child: const Text(
                    'ADMIN',
                    style: TextStyle(color: Brand.gold, fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 2.4),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Welcome back',
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'Agency', fontSize: 34, color: Brand.sand),
              ),
              const SizedBox(height: 6),
              Text(
                'Sign in with your administrator account',
                textAlign: TextAlign.center,
                style: TextStyle(color: Brand.sand.withValues(alpha: 0.65), fontSize: 13.5),
              ),
              const SizedBox(height: 32),
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(28)),
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_error != null) _Banner(_error!, error: true),
                      if (_notice != null) _Banner(_notice!),
                      TextField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: _deco('Email'),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _password,
                        obscureText: _hide,
                        autofillHints: const [AutofillHints.password],
                        onSubmitted: (_) => _submit(),
                        decoration: _deco(
                          'Password',
                          suffix: IconButton(
                            tooltip: _hide ? 'Show password' : 'Hide password',
                            icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined, color: Brand.muted),
                            onPressed: () => setState(() => _hide = !_hide),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 52,
                        child: FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder()),
                          onPressed: _busy ? null : _submit,
                          child: _busy
                              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                              : const Text('Sign in', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: _forgot,
                          child: const Text(
                            'Forgot password?',
                            style: TextStyle(color: Brand.muted, fontWeight: FontWeight.w700, fontSize: 12.5),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(
                'Same account as the website Admin · every action is logged',
                textAlign: TextAlign.center,
                style: TextStyle(color: Brand.sand.withValues(alpha: 0.45), fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner(this.text, {this.error = false});
  final String text;
  final bool error;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: error ? const Color(0xFFFBE9E4) : const Color(0xFFE8F3EA), borderRadius: BorderRadius.circular(14)),
    child: Text(
      text,
      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: error ? const Color(0xFFB54A2A) : const Color(0xFF2F7A45)),
    ),
  );
}

/// Shown when fingerprint unlock is on and the app is opened again.
class LockScreen extends StatelessWidget {
  const LockScreen({super.key, required this.onUnlock, required this.onUsePassword});
  final VoidCallback onUnlock;
  final VoidCallback onUsePassword;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Brand.brownDark,
      body: AdminBackdrop(
        child: SafeArea(
          child: Column(
            children: [
              const Spacer(flex: 2),
              CustomPaint(
                size: const Size(130, 130),
                painter: LionPainter(draw: 1, fill: 1, fillColor: Brand.beige, strokeColor: Brand.beige),
              ),
              const SizedBox(height: 22),
              const Text(
                'Al-Asad Admin',
                style: TextStyle(fontFamily: 'Agency', fontSize: 32, color: Brand.sand),
              ),
              const SizedBox(height: 6),
              Text('Locked', style: TextStyle(color: Brand.sand.withValues(alpha: 0.6))),
              const Spacer(flex: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 40),
                child: SizedBox(
                  width: double.infinity,
                  height: 54,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: Brand.gold, shape: const StadiumBorder()),
                    onPressed: onUnlock,
                    icon: const Icon(Icons.fingerprint_rounded),
                    label: const Text('Unlock', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15.5)),
                  ),
                ),
              ),
              TextButton(
                onPressed: onUsePassword,
                child: Text('Sign in with password', style: TextStyle(color: Brand.sand.withValues(alpha: 0.7))),
              ),
              const SizedBox(height: 30),
            ],
          ),
        ),
      ),
    );
  }
}
