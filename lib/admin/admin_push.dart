import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../config.dart';
import 'api.dart';

/// Alerts on the admin's phone, even with the app closed: new messages, partnership
/// requests, comments, and (Super Admins) volunteers and donations. The website sends
/// them (lib/push/adminAlerts.js) only to admins allowed to see each kind.
class AdminPush {
  AdminPush._();
  static final instance = AdminPush._();

  /// The Admin app's own Firebase Android app id when it has one; otherwise the public app's.
  static const _adminAppId = String.fromEnvironment('FIREBASE_ADMIN_ANDROID_APP_ID');
  static const _channel = AndroidNotificationChannel(
    'aef_admin_alerts',
    'Admin alerts',
    description: 'New messages, comments, partnership requests, volunteers and donations.',
    importance: Importance.high,
  );

  final _local = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  String? _token;
  AdminApi? _api;

  /// Set by the app frame: opens the item a tapped alert is about.
  void Function(String kind, String id)? opener;
  (String, String)? _pending;

  static bool get configured => AppConfig.isConfigured && AppConfig.senderId.isNotEmpty && (_adminAppId.isNotEmpty || AppConfig.androidAppId.isNotEmpty);

  FirebaseOptions get _options =>
      FirebaseOptions(apiKey: AppConfig.androidApiKey, appId: _adminAppId.isNotEmpty ? _adminAppId : AppConfig.androidAppId, messagingSenderId: AppConfig.senderId, projectId: AppConfig.projectId);

  Future<void> _init() async {
    if (_ready || !configured) return;
    await Firebase.initializeApp(options: _options);
    await _local.initialize(
      settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
      onDidReceiveNotificationResponse: (r) => _openPayload(r.payload),
    );
    await _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(_channel);
    FirebaseMessaging.onMessage.listen(_onForeground);
    FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data['kind'], m.data['id']));
    final initial = await FirebaseMessaging.instance.getInitialMessage();
    if (initial != null) _pending = ('${initial.data['kind'] ?? ''}', '${initial.data['id'] ?? ''}');
    final launch = await _local.getNotificationAppLaunchDetails();
    if (launch?.didNotificationLaunchApp == true) _pending ??= _split(launch!.notificationResponse?.payload);
    // Classic registration tokens: what the website's firebase-admin sends to.
    // ignore: deprecated_member_use
    FirebaseMessaging.instance.onTokenRefresh.listen((t) {
      _token = t;
      _send('register');
    });
    _ready = true;
  }

  /// After sign-in: ask for permission and register this phone with the website.
  Future<void> register(AdminApi api) async {
    if (kIsWeb) return; // browser alerts come later (web push needs the installed web app)
    _api = api;
    try {
      await _init();
      if (!_ready) return;
      await FirebaseMessaging.instance.requestPermission();
      // ignore: deprecated_member_use
      _token = await FirebaseMessaging.instance.getToken();
      await _send('register');
    } catch (e) {
      debugPrint('Admin alerts setup failed: $e');
    }
  }

  /// Before sign-out: this phone stops getting alerts.
  Future<void> unregister() async {
    if (_token == null || _api == null) return;
    try {
      await _send('remove');
    } catch (_) {}
  }

  Future<void> _send(String action) async {
    final t = _token;
    final api = _api;
    if (t == null || t.isEmpty || api == null) return;
    try {
      await api.post('/api/admin/devices', {'action': action, 'token': t, 'platform': 'android'});
    } catch (e) {
      debugPrint('Admin alerts $action failed: $e');
    }
  }

  /// Called once the app frame is on screen.
  void attach(void Function(String kind, String id) open) {
    opener = open;
    final p = _pending;
    _pending = null;
    if (p != null && p.$1.isNotEmpty) Future.microtask(() => open(p.$1, p.$2));
  }

  static (String, String)? _split(String? payload) {
    if (payload == null || !payload.contains('|')) return null;
    final i = payload.indexOf('|');
    return (payload.substring(0, i), payload.substring(i + 1));
  }

  void _openPayload(String? payload) {
    final p = _split(payload);
    if (p != null) _open(p.$1, p.$2);
  }

  void _open(Object? kind, Object? id) {
    final k = '${kind ?? ''}';
    final i = '${id ?? ''}';
    if (k.isEmpty) return;
    if (opener != null) {
      opener!(k, i);
    } else {
      _pending = (k, i);
    }
  }

  /// With the app open, Android doesn't show the alert itself: show it here.
  Future<void> _onForeground(RemoteMessage m) async {
    final n = m.notification;
    if (n == null) return;
    await _local.show(
      id: m.hashCode & 0x7fffffff,
      title: n.title,
      body: n.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_notification',
          color: const Color(0xFFC8A04A),
          styleInformation: BigTextStyleInformation(n.body ?? ''),
        ),
      ),
      payload: '${m.data['kind'] ?? ''}|${m.data['id'] ?? ''}',
    );
  }
}
