import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../auth.dart';
import '../errors.dart';
import 'kit.dart';

/// Opened from an invite or reset email (https://www.alasadfoundation.org/admin/set-password?…)
/// when the Admin app is installed. Same steps as the website's page: check the link, then set
/// the password; [onDone] then signs in with it.
class SetPasswordScreen extends StatefulWidget {
  const SetPasswordScreen({super.key, required this.auth, required this.code, this.invite = false, this.onDone});
  final AdminAuth auth;
  final String code;
  final bool invite;
  final Future<void> Function(String email, String password)? onDone;

  /// The link's code and kind, or null when [url] is not a set-password link.
  static ({String code, bool invite})? parse(String url) {
    final u = Uri.tryParse(url);
    if (u == null || u.host != 'www.alasadfoundation.org' || !u.path.startsWith('/admin/set-password')) return null;
    final code = u.queryParameters['oobCode'] ?? '';
    if (code.isEmpty) return null;
    return (code: code, invite: u.queryParameters['mode'] == 'invite');
  }

  @override
  State<SetPasswordScreen> createState() => _SetPasswordScreenState();
}

class _SetPasswordScreenState extends State<SetPasswordScreen> {
  final _pw = TextEditingController();
  final _again = TextEditingController();
  String? _email;
  String? _error;
  bool _busy = false;
  bool _show = false;

  @override
  void initState() {
    super.initState();
    widget.auth
        .checkPasswordCode(widget.code)
        .then((e) {
          if (mounted) setState(() => _email = e);
        })
        .catchError((Object e) {
          if (mounted) setState(() => _error = e is AuthException ? e.message : plainError(e));
        });
  }

  @override
  void dispose() {
    _pw.dispose();
    _again.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final p = _pw.text;
    if (p.length < 8) return toast(context, 'Use at least 8 characters.');
    if (p != _again.text) return toast(context, 'The two passwords are not the same.');
    setState(() => _busy = true);
    try {
      await widget.auth.setPasswordWithCode(widget.code, p);
      if (!mounted) return;
      toast(context, 'Your password is set.');
      final email = _email ?? '';
      Navigator.of(context).pop();
      if (email.isNotEmpty) await widget.onDone?.call(email, p);
    } catch (e) {
      if (mounted) toast(context, e is AuthException ? e.message : plainError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.invite ? 'Welcome to Al-Asad Admin' : 'Choose a new password';
    return AdminPage(
      title: widget.invite ? 'Set your password' : 'New password',
      padBottom: 40,
      children: [
        Text(
          title,
          style: const TextStyle(fontFamily: 'Agency', fontSize: 28, color: Brand.brownDark),
        ),
        const SizedBox(height: 6),
        if (_error != null)
          ErrorPanel(_error!)
        else if (_email == null)
          const SkeletonCard(rows: 2)
        else ...[
          Text(widget.invite ? 'Your account is $_email. Choose the password you will sign in with.' : 'For $_email.', style: const TextStyle(fontSize: 14, color: Brand.muted)),
          const SizedBox(height: 16),
          FormSection(
            title: 'Password',
            note: 'At least 8 characters. A short sentence is easy to remember and hard to guess.',
            children: [
              TextField(
                controller: _pw,
                obscureText: !_show,
                autofillHints: const [AutofillHints.newPassword],
                decoration: InputDecoration(
                  labelText: 'New password',
                  suffixIcon: IconButton(icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined), onPressed: () => setState(() => _show = !_show)),
                ),
              ),
              TextField(
                controller: _again,
                obscureText: !_show,
                decoration: const InputDecoration(labelText: 'Type it again'),
              ),
            ],
          ),
          GoldButton(widget.invite ? 'Set password and sign in' : 'Save and sign in', icon: Icons.lock_outline_rounded, busy: _busy, onTap: _busy ? null : _save),
        ],
      ],
    );
  }
}
