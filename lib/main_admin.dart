import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'admin/admin_push.dart';
import 'admin/auth.dart';
import 'admin/data.dart';
import 'admin/ui/kit.dart';
import 'admin/ui/login_screen.dart';
import 'admin/ui/scope.dart';
import 'admin/ui/set_password_screen.dart';
import 'admin/ui/shell.dart';
import 'admin/errors.dart';
import 'config.dart';
import 'services/crash_report.dart';
import 'ui/theme.dart';
import 'ui/widgets/lion.dart';

/// Entry point of the Admin app (built with: flutter build apk --flavor admin -t lib/main_admin.dart).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) {
    FileDownloader().configureNotification(
      running: const TaskNotification('Uploading', '{displayName}'),
      complete: const TaskNotification('Upload finished', '{displayName}'),
      error: const TaskNotification('Upload failed', '{displayName}'),
      progressBar: true,
    );
  }
  await CrashReport.init(app: 'admin');
  final auth = AdminAuth();
  final data = AdminData(auth);
  runApp(AdminApp(data: data));
}

final adminNavigator = GlobalKey<NavigatorState>();

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.data});
  final AdminData data;

  @override
  Widget build(BuildContext context) {
    return AdminScope(
      data: data,
      child: MaterialApp(
        title: 'Al-Asad Admin',
        navigatorKey: adminNavigator,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: _Root(data: data),
      ),
    );
  }
}

enum _Stage { splash, login, locked, starting, ready, failed }

class _Root extends StatefulWidget {
  const _Root({required this.data});
  final AdminData data;
  @override
  State<_Root> createState() => _RootState();
}

class _RootState extends State<_Root> {
  _Stage _stage = _Stage.splash;
  bool _splashDone = false;
  bool _restored = false;
  bool _hadSession = false;
  String _error = '';

  AdminData get data => widget.data;

  @override
  void initState() {
    super.initState();
    data.api.onReauth = () async {
      final ctx = context;
      if (!ctx.mounted) return false;
      return askPassword(ctx, data);
    };
    data.api.onSecondStep = () async {
      final ctx = adminNavigator.currentContext ?? context;
      if (!ctx.mounted) return false;
      return askSecondStep(ctx, data);
    };
    data.auth.addListener(_onAuth);
    _links.setMethodCallHandler((call) async {
      if (call.method == 'link') _takeLink();
    });
    data.auth.restore().then((had) {
      _hadSession = had;
      _restored = true;
      _next();
    });
  }

  @override
  void dispose() {
    data.auth.removeListener(_onAuth);
    super.dispose();
  }

  void _onAuth() {
    // Signed out (from More, or the session ended on the server).
    if (!data.auth.signedIn && _stage == _Stage.ready) setState(() => _stage = _Stage.login);
  }

  static const _links = MethodChannel('alasad/links');

  /// A set-password email opened in the app: show the screen over whatever is open.
  Future<void> _takeLink() async {
    final url = await _links.invokeMethod<String>('take').catchError((Object _) => null);
    final link = url == null ? null : SetPasswordScreen.parse(url);
    final nav = adminNavigator.currentState;
    if (link == null || nav == null) return;
    await nav.push(
      MaterialPageRoute<void>(
        builder: (_) => SetPasswordScreen(
          auth: data.auth,
          code: link.code,
          invite: link.invite,
          onDone: (email, password) async {
            if (data.auth.signedIn && data.auth.email.toLowerCase() == email.toLowerCase() && _stage == _Stage.ready) return;
            try {
              await data.auth.signIn(email, password);
              if (mounted) await _start(fresh: true);
            } catch (_) {
              if (mounted) setState(() => _stage = _Stage.login);
            }
          },
        ),
      ),
    );
  }

  void _next() {
    if (!_splashDone || !_restored) return;
    _takeLink();
    if (!AppConfig.isConfigured) {
      setState(() {
        _error = 'This build is missing its Firebase settings.';
        _stage = _Stage.failed;
      });
      return;
    }
    if (!_hadSession) {
      setState(() => _stage = _Stage.login);
    } else if (data.auth.biometricEnabled) {
      setState(() => _stage = _Stage.locked);
      _unlock();
    } else {
      _start();
    }
  }

  Future<void> _unlock() async {
    if (await AdminAuth.unlock()) _start();
  }

  Future<void> _start({bool fresh = false}) async {
    setState(() => _stage = _Stage.starting);
    try {
      await data.startSession(fresh: fresh);
      if (!mounted) return;
      setState(() => _stage = _Stage.ready);
      if (data.secondStepNeeded) {
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          final ctx = adminNavigator.currentContext;
          if (ctx != null && ctx.mounted && await askSecondStep(ctx, data)) data.secondStepNeeded = false;
        });
      }
      // Phone alerts for new messages, comments... (never blocks the app).
      AdminPush.instance.register(data.api);
      if (fresh) _offerBiometric();
    } catch (e) {
      if (!mounted) return;
      if (!data.auth.signedIn || '$e'.contains('administrator access') || '$e'.contains('sign in again')) {
        await data.auth.signOut();
        setState(() {
          _stage = _Stage.login;
        });
        if (mounted) toast(context, plainError(e));
      } else {
        setState(() {
          _error = plainError(e);
          _stage = _Stage.failed;
        });
      }
    }
  }

  Future<void> _offerBiometric() async {
    if (data.auth.biometricEnabled || !await AdminAuth.biometricAvailable() || !mounted) return;
    final yes = await confirm(
      context,
      title: 'Unlock with fingerprint?',
      message: 'Next time, open the Admin app with your fingerprint instead of typing your password. You can change this in More.',
      action: 'Turn on',
    );
    if (yes && await AdminAuth.unlock()) {
      await data.auth.setBiometric(true);
      if (mounted) toast(context, 'Fingerprint unlock is on.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final Widget child = switch (_stage) {
      _Stage.splash => SplashScreen(
        key: const ValueKey('splash'),
        onDone: () {
          _splashDone = true;
          _next();
        },
      ),
      _Stage.login => LoginScreen(key: const ValueKey('login'), auth: data.auth, onSignedIn: () => _start(fresh: true)),
      _Stage.locked => LockScreen(
        key: const ValueKey('lock'),
        onUnlock: _unlock,
        onUsePassword: () async {
          await data.auth.signOut();
          setState(() => _stage = _Stage.login);
        },
      ),
      _Stage.starting => const _Busy(key: ValueKey('busy')),
      _Stage.ready => const AdminShell(key: ValueKey('shell')),
      _Stage.failed => _Failed(key: const ValueKey('failed'), message: _error, onRetry: () => _start()),
    };
    return AnimatedSwitcher(duration: const Duration(milliseconds: 500), child: child);
  }
}

class _Busy extends StatelessWidget {
  const _Busy({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Brand.brownDark,
    body: AdminBackdrop(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(110, 110),
              painter: LionPainter(draw: 1, fill: 1, fillColor: Brand.beige, strokeColor: Brand.beige),
            ),
            const SizedBox(height: 26),
            const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 2.4, color: Brand.gold)),
          ],
        ),
      ),
    ),
  );
}

class _Failed extends StatelessWidget {
  const _Failed({super.key, required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: Brand.sand,
    body: SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(child: ErrorPanel(message, onRetry: onRetry)),
      ),
    ),
  );
}
