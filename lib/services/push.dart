import 'dart:convert';
import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'web/web_push.dart';

/// Topics the website sends to. "all" carries announcements and is always on.
const pushTopics = <String, String>{
  'audios': 'New audios',
  'videos': 'New videos',
  'podcasts': 'New podcasts',
  'ebooks': 'New eBooks',
  'blogs': 'Articles, news and research',
  'programs': 'Programs',
  'events': 'Events',
};

const _channel = AndroidNotificationChannel('aef_updates', 'Updates from Al-Asad', description: 'New lectures, books, articles, programs and events.', importance: Importance.high);

FirebaseOptions get _options => FirebaseOptions(apiKey: AppConfig.androidApiKey, appId: AppConfig.androidAppId, messagingSenderId: AppConfig.senderId, projectId: AppConfig.projectId);

/// One received push, kept for the in-app inbox.
class PushItem {
  PushItem({required this.title, required this.body, this.image, this.path, required this.at, this.read = false});
  final String title;
  final String body;
  final String? image;
  final String? path;
  final DateTime at;
  bool read;

  factory PushItem.fromMessage(RemoteMessage m) => PushItem(
    title: m.notification?.title ?? m.data['title'] ?? 'Al-Asad',
    body: m.notification?.body ?? m.data['body'] ?? '',
    image: m.notification?.android?.imageUrl ?? m.data['image'],
    path: m.data['path'],
    at: m.sentTime ?? DateTime.now(),
  );

  Map<String, dynamic> toJson() => {'t': title, 'b': body, 'i': image, 'p': path, 'a': at.toIso8601String(), 'r': read};
  factory PushItem.fromJson(Map<String, dynamic> j) =>
      PushItem(title: '${j['t']}', body: '${j['b'] ?? ''}', image: j['i'] as String?, path: j['p'] as String?, at: DateTime.tryParse('${j['a']}') ?? DateTime.now(), read: j['r'] == true);
}

Future<void> _store(RemoteMessage m) async {
  final prefs = await SharedPreferences.getInstance();
  await prefs.reload();
  final list = prefs.getStringList('push_inbox') ?? [];
  final id = m.messageId ?? '${m.sentTime?.millisecondsSinceEpoch}';
  final seen = prefs.getStringList('push_seen') ?? [];
  if (seen.contains(id)) return;
  list.insert(0, jsonEncode(PushItem.fromMessage(m).toJson()));
  await prefs.setStringList('push_inbox', list.take(60).toList());
  await prefs.setStringList('push_seen', [id, ...seen].take(100).toList());
}

/// Runs in its own isolate when a push arrives while the app is closed.
/// Android shows the notification itself; we only keep a copy for the inbox.
@pragma('vm:entry-point')
Future<void> pushBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: _options);
  await _store(message);
}

/// Push notifications from the website (Firebase Cloud Messaging).
class Push extends ChangeNotifier {
  Push._();
  static final instance = Push._();

  final _local = FlutterLocalNotificationsPlugin();
  bool ready = false;
  List<PushItem> inbox = [];
  Map<String, bool> topics = {for (final t in pushTopics.keys) t: true};

  /// Set by the app frame: opens a website-style path such as /media/audios/play/abc.
  void Function(String path)? opener;
  String? _pending;

  // ---- iPhone (web) app: standard Web Push (see web/sw.js) ----
  /// Whether this browser can get notifications, and whether they are on.
  bool get webSupported => kIsWeb && WebPush.supported && AppConfig.webPushKey.isNotEmpty;
  bool webOn = false;

  List<String> get _webTopics => ['all', for (final e in topics.entries) if (e.value) e.key];

  Future<void> _initWeb() async {
    WebPush.listen((d) async {
      inbox.insert(0, PushItem(title: d['title'] ?? '', body: d['body'] ?? '', image: (d['image'] ?? '').isEmpty ? null : d['image'], path: d['path'], at: DateTime.now(), read: true));
      await _saveInbox();
      _open(d['path']);
    });
    final p = WebPush.launchPath();
    if (p != null) _open(p);
    webOn = await WebPush.isOn();
    notifyListeners();
  }

  /// Called from a button (Safari only asks after a tap). Returns ok, denied, unsupported or error.
  Future<String> turnOnWeb() async {
    final r = await WebPush.turnOn(AppConfig.webPushKey, _webTopics);
    webOn = r == 'ok';
    notifyListeners();
    return r;
  }

  int get unread => inbox.where((i) => !i.read).length;

  Future<void> init() async {
    await _loadPrefs();
    if (kIsWeb) return _initWeb();
    if (!AppConfig.pushConfigured) return;
    try {
      await Firebase.initializeApp(options: _options);
      FirebaseMessaging.onBackgroundMessage(pushBackgroundHandler);

      await _local.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('ic_notification')),
        onDidReceiveNotificationResponse: (r) => _open(r.payload),
      );
      await _local.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()?.createNotificationChannel(_channel);

      final fm = FirebaseMessaging.instance;
      await fm.requestPermission();
      FirebaseMessaging.onMessage.listen(_onForeground);
      FirebaseMessaging.onMessageOpenedApp.listen((m) async {
        await _store(m);
        await _loadPrefs();
        _open(m.data['path']);
      });
      final initial = await fm.getInitialMessage();
      if (initial != null) {
        await _store(initial);
        _pending = initial.data['path'];
      }
      final launch = await _local.getNotificationAppLaunchDetails();
      if (launch?.didNotificationLaunchApp == true) _pending ??= launch!.notificationResponse?.payload;

      await _applyTopics();
      ready = true;
      notifyListeners();
    } catch (e) {
      debugPrint('Push setup failed: $e');
    }
  }

  /// Called once the app frame is on screen.
  void attach(void Function(String path) open) {
    opener = open;
    final p = _pending;
    _pending = null;
    if (p != null && p.isNotEmpty) Future.microtask(() => open(p));
  }

  /// Opens a website path now, or once the app frame is on screen (shared links use this too).
  void openPath(String path) => _open(path);

  void _open(String? path) {
    if (path == null || path.isEmpty) path = '/notifications';
    if (opener != null) {
      opener!(path);
    } else {
      _pending = path;
    }
  }

  Future<void> _onForeground(RemoteMessage m) async {
    await _store(m);
    await _loadPrefs();
    final item = PushItem.fromMessage(m);
    StyleInformation? style;
    final big = item.image == null ? null : await _bytes(item.image!);
    if (big != null) {
      style = BigPictureStyleInformation(ByteArrayAndroidBitmap(big), contentTitle: item.title, summaryText: item.body, hideExpandedLargeIcon: true);
    } else {
      style = BigTextStyleInformation(item.body, contentTitle: item.title);
    }
    await _local.show(
      id: m.hashCode & 0x7fffffff,
      title: item.title,
      body: item.body,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _channel.id,
          _channel.name,
          channelDescription: _channel.description,
          importance: Importance.high,
          priority: Priority.high,
          icon: 'ic_notification',
          color: const Color(0xFFD17600),
          largeIcon: big != null ? ByteArrayAndroidBitmap(big) : const DrawableResourceAndroidBitmap('ic_brand_round'),
          subText: _label(item.path),
          category: AndroidNotificationCategory.recommendation,
          styleInformation: style,
        ),
      ),
      payload: item.path,
    );
  }

  /// The small grey line beside the app name, such as "New audio".
  static String? _label(String? path) {
    const kinds = {
      '/media/audios': 'New audio',
      '/media/podcasts': 'New podcast',
      '/media/videos': 'New video',
      '/media/ebooks': 'New eBook',
      '/media/gallery': 'New photos',
      '/blogs/news': 'News',
      '/blogs/research': 'Research',
      '/blogs': 'New article',
      '/programs': 'Programs',
      '/events': 'Events',
      '/get-involved/donate': 'Donate',
    };
    if (path == null) return null;
    for (final e in kinds.entries) {
      if (path.startsWith(e.key)) return e.value;
    }
    return null;
  }

  Future<Uint8List?> _bytes(String url) async {
    try {
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 8));
      return r.statusCode == 200 ? r.bodyBytes : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    inbox = [for (final s in prefs.getStringList('push_inbox') ?? const <String>[]) PushItem.fromJson(Map<String, dynamic>.from(jsonDecode(s) as Map))];
    for (final t in pushTopics.keys) {
      topics[t] = prefs.getBool('push_topic_$t') ?? true;
    }
    notifyListeners();
  }

  Future<void> refresh() => _loadPrefs();

  Future<void> _saveInbox() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('push_inbox', [for (final i in inbox) jsonEncode(i.toJson())]);
    notifyListeners();
  }

  Future<void> markAllRead() async {
    for (final i in inbox) {
      i.read = true;
    }
    await _saveInbox();
  }

  Future<void> markRead(PushItem item) async {
    item.read = true;
    await _saveInbox();
  }

  Future<void> clear() async {
    inbox = [];
    await _saveInbox();
  }

  Future<void> setTopic(String topic, bool on) async {
    topics[topic] = on;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('push_topic_$topic', on);
    notifyListeners();
    if (kIsWeb) return WebPush.updateTopics(_webTopics);
    if (!ready) return;
    try {
      on ? await FirebaseMessaging.instance.subscribeToTopic(topic) : await FirebaseMessaging.instance.unsubscribeFromTopic(topic);
    } catch (_) {}
  }

  Future<void> _applyTopics() async {
    final fm = FirebaseMessaging.instance;
    try {
      await fm.subscribeToTopic('all');
      for (final e in topics.entries) {
        e.value ? await fm.subscribeToTopic(e.key) : await fm.unsubscribeFromTopic(e.key);
      }
    } catch (e) {
      debugPrint('Topic sync failed (offline?): $e');
    }
  }
}
