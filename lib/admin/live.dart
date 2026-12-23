import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';
import 'data.dart';

/// Facebook's live server (RTMPS). The stream key is added to the end.
const facebookServer = 'rtmps://live-api-s.facebook.com:443/rtmp/';

/// What the live sends: 720p at 30 frames a second, about 3 Mbps (Facebook's advice for 720p),
/// and a 1080p copy at about 5 Mbps kept on the phone (about 2.2 GB an hour).
const liveWidth = 1280, liveHeight = 720, liveBitrate = 3000000;
const recordWidth = 1920, recordHeight = 1080, recordBitrate = 5000000;

class LiveSpeaker {
  const LiveSpeaker({required this.name, this.topic = '', this.lang = 'en'});
  final String name;
  final String topic;
  final String lang; // en, ha, ar
  Map<String, dynamic> toJson() => {'name': name, 'topic': topic, 'lang': lang};
  static LiveSpeaker from(Map m) => LiveSpeaker(name: '${m['name'] ?? ''}', topic: '${m['topic'] ?? ''}', lang: const ['en', 'ha', 'ar'].contains(m['lang']) ? '${m['lang']}' : 'en');
}

/// The lower third and logo shown on the picture.
class LiveOverlay {
  const LiveOverlay({this.showLogo = true, this.showLower = true, this.name = '', this.topic = '', this.lang = 'en', this.showTag = false, this.tag = ''});
  final bool showLogo;
  final bool showLower;
  final String name;
  final String topic;
  final String lang;

  /// The small programme tag at the top left (e.g. "Karatun Mako"). Off by default.
  final bool showTag;
  final String tag;

  LiveOverlay copyWith({bool? showLogo, bool? showLower, String? name, String? topic, String? lang, bool? showTag, String? tag}) => LiveOverlay(
    showLogo: showLogo ?? this.showLogo,
    showLower: showLower ?? this.showLower,
    name: name ?? this.name,
    topic: topic ?? this.topic,
    lang: lang ?? this.lang,
    showTag: showTag ?? this.showTag,
    tag: tag ?? this.tag,
  );

  Map<String, dynamic> toJson() => {
    'logo': {'show': showLogo},
    // A lower third without a name is never shown (the website refuses it).
    'lowerThird': {'show': showLower && name.trim().isNotEmpty, 'name': name.trim(), 'topic': topic.trim(), 'lang': lang},
    'tag': {'show': showTag && tag.trim().isNotEmpty, 'text': tag.trim()},
  };

  static LiveOverlay from(Map<String, dynamic> m) {
    final l = m['lowerThird'] is Map ? (m['lowerThird'] as Map) : const {};
    final g = m['logo'] is Map ? (m['logo'] as Map) : const {};
    final t = m['tag'] is Map ? (m['tag'] as Map) : const {};
    return LiveOverlay(
      showTag: t['show'] == true,
      tag: '${t['text'] ?? ''}',
      showLogo: g['show'] != false,
      showLower: l['show'] == true,
      name: '${l['name'] ?? ''}',
      topic: '${l['topic'] ?? ''}',
      lang: const ['en', 'ha', 'ar'].contains(l['lang']) ? '${l['lang']}' : 'en',
    );
  }

  bool same(LiveOverlay o) => jsonEncode(toJson()) == jsonEncode(o.toJson());
}

/// Live settings: from the website (/api/admin/live) when it has them, otherwise kept on this
/// phone (the key in Android's encrypted storage) until the website's part is published.
class LiveSettings {
  LiveSettings({
    required this.keySet,
    required this.keyHint,
    required this.server,
    required this.speakers,
    required this.canGoLive,
    required this.canManage,
    required this.fromServer,
    this.localKey = '',
    this.mode = 'key',
    this.logo = '',
    this.logoChip = true,
    this.logoRev = 0,
    this.allowed = const [],
    this.admins = const [],
  });
  bool keySet;
  String keyHint;
  String server;
  List<LiveSpeaker> speakers;
  final bool canGoLive;
  final bool canManage;
  final bool fromServer;
  String localKey;

  /// "page": the website is connected to the Facebook Page and makes each live itself (a new
  /// one-time key, the title and the link). "key": the persistent stream key.
  String mode;
  List<String> allowed;

  /// The broadcast logo: an uploaded picture as a data: URL, or empty for the foundation's logo.
  String logo;
  int logoRev;

  /// Draw the white rounded chip behind the logo (off for logos with their own background).
  bool logoChip;

  bool get pageMode => mode == 'page';
  bool get ready => keySet || pageMode;

  /// Super Admins only: [{uid, name, photoURL, allowed}].
  final List<Map<String, dynamic>> admins;

  static String hintOf(String key) => key.trim().length <= 4 ? '' : '•••• •••• ${key.trim().substring(key.trim().length - 4)}';
}

class LiveService {
  LiveService(this.data);
  final AdminData data;
  AdminApi get api => data.api;

  static const _storage = FlutterSecureStorage();
  static const _keyName = 'live_stream_key';
  static const _speakersName = 'live_speakers';

  bool get _super => data.profile?.isSuper ?? false;

  static bool _missing(Object e) => e is AdminApiException && (e.status == 404 || e.status == 405);

  Future<LiveSettings> load() async {
    try {
      final r = await api.get('/api/admin/live');
      return LiveSettings(
        keySet: r['keySet'] == true,
        keyHint: '${r['keyHint'] ?? ''}',
        server: '${r['server'] ?? ''}'.isEmpty ? facebookServer : '${r['server']}',
        speakers: [for (final s in (r['speakers'] as List? ?? const [])) LiveSpeaker.from(s as Map)],
        canGoLive: r['canGoLive'] == true,
        canManage: r['canManage'] == true,
        fromServer: true,
        mode: '${r['mode'] ?? 'key'}',
        logo: r['logo'] is Map ? '${(r['logo'] as Map)['dataUrl'] ?? ''}' : '',
        logoChip: r['logo'] is Map ? (r['logo'] as Map)['chip'] != false : true,
        logoRev: r['logo'] is Map ? ((r['logo'] as Map)['rev'] as num?)?.toInt() ?? 0 : 0,
        allowed: [for (final u in (r['allowed'] as List? ?? const [])) '$u'],
        admins: [for (final a in (r['admins'] as List? ?? const [])) (a as Map).cast<String, dynamic>()],
      );
    } catch (e) {
      if (!_missing(e)) rethrow;
    }
    final prefs = await SharedPreferences.getInstance();
    List<LiveSpeaker> speakers = [];
    try {
      speakers = [for (final s in (jsonDecode(prefs.getString(_speakersName) ?? '[]') as List)) LiveSpeaker.from(s as Map)];
    } catch (_) {}
    final key = _super ? (await _storage.read(key: _keyName) ?? '') : '';
    return LiveSettings(
      keySet: key.isNotEmpty,
      keyHint: LiveSettings.hintOf(key),
      localKey: key,
      server: facebookServer,
      speakers: speakers,
      canGoLive: _super,
      canManage: _super,
      fromServer: false,
      logo: prefs.getString('live_logo') ?? '',
      logoChip: prefs.getBool('live_logo_chip') ?? true,
    );
  }

  /// The full address to send the live to, asked for just before connecting (the website logs it).
  /// In Page mode each call makes a new live on Facebook: never keep the key for another live.
  /// [videoUrl] is set when the website knows the live's Facebook link.
  String videoUrl = '';

  /// [test]: ask Facebook for an unpublished live, hidden from everyone (watch it with [preview]).
  Future<String> streamUrl(LiveSettings s, {String title = '', bool test = false}) async {
    var key = s.localKey;
    var server = s.server;
    videoUrl = '';
    if (s.fromServer) {
      try {
        final r = await api.get('/api/admin/live?withKey=1&title=${Uri.encodeQueryComponent(title)}${test ? '&test=1' : ''}');
        // Never risk a public live when a private test was asked for: the website must confirm it.
        if (test && r['test'] != true) {
          throw AdminApiException('${r['testMessage'] ?? 'A private test is not possible yet: the website must first be updated to create unpublished lives on Facebook. Nothing was sent.'}');
        }
        key = '${r['key'] ?? ''}';
        videoUrl = '${r['videoUrl'] ?? ''}';
        if ('${r['server'] ?? ''}'.isNotEmpty) server = '${r['server']}';
      } on AdminApiException catch (e) {
        if (e.status == 409) throw AdminApiException('No Facebook stream key is saved yet. A Super Admin can add it in Live settings.');
        rethrow;
      }
    }
    if (test && !s.fromServer) throw AdminApiException('A private test needs the website\'s live settings. Nothing was sent.');
    key = key.trim();
    if (key.isEmpty) throw AdminApiException('No Facebook stream key is saved yet. A Super Admin can add it in Live settings.');
    if (key.startsWith('rtmp')) return key;
    return server.endsWith('/') ? '$server$key' : '$server/$key';
  }

  Future<void> saveKey(LiveSettings s, String key) async {
    if (s.fromServer) {
      await api.put('/api/admin/live', {'key': key.trim()});
    } else {
      await _storage.write(key: _keyName, value: key.trim());
      s.localKey = key.trim();
    }
    s.keySet = key.trim().isNotEmpty;
    s.keyHint = LiveSettings.hintOf(key);
  }

  Future<void> saveSpeakers(LiveSettings s, List<LiveSpeaker> speakers) async {
    if (s.fromServer) {
      await api.put('/api/admin/live', {
        'speakers': [for (final x in speakers) x.toJson()],
      });
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_speakersName, jsonEncode([for (final x in speakers) x.toJson()]));
    }
    s.speakers = speakers;
  }

  /// [dataUrl] (data:image/png;base64,…) empty goes back to the foundation's logo.
  Future<void> saveLogo(LiveSettings s, String dataUrl, bool chip) async {
    if (s.fromServer) {
      await api.put('/api/admin/live', {
        'logo': dataUrl.isEmpty ? null : {'dataUrl': dataUrl, 'chip': chip},
      });
    } else {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('live_logo', dataUrl);
      await prefs.setBool('live_logo_chip', chip);
    }
    s.logo = dataUrl;
    s.logoChip = chip;
    OverlayPainter.setLogo(dataUrl, chip);
  }

  Future<void> saveAllowed(LiveSettings s, List<String> uids) async {
    await api.put('/api/admin/live', {'allowed': uids});
    s.allowed = uids;
  }

  /// Tells the website the live started or ended (it shows the live and sends the notification).
  /// Returns false when the website does not have this yet.
  /// [test]: a private test: hidden from everyone on Facebook, nothing shows in our app, nobody is notified.
  Future<bool> status(
    String state, {
    String title = '',
    bool showOnSite = true,
    bool notify = false,
    LiveOverlay? overlay,
    String? reason,
    bool portrait = false,
    String? videoUrl,
    bool test = false,
  }) async {
    try {
      await api.post('/api/admin/live/status', {
        'state': state,
        'title': title,
        'showOnSite': showOnSite && !test,
        'notify': notify && !test,
        if (test) 'test': true,
        if (state == 'live') 'startedAt': DateTime.now().toUtc().toIso8601String(),
        if (state == 'live') 'orientation': portrait ? 'portrait' : 'landscape',
        if (overlay != null) ...overlay.toJson(),
        'reason': ?reason,
        'videoUrl': ?videoUrl,
      });
      return true;
    } catch (e) {
      if (_missing(e)) return false;
      rethrow;
    }
  }

  /// During a private test only: what Facebook receives. {test, status, previewUrl (DASH), receiving, width, height, kbps, note}.
  /// Null when no private test is on air (404) or the website does not have it yet.
  /// previewUrl is for admins only: never show it to the public.
  /// A 404 answers {notFound: true, message} so the reason can be shown (e.g. no test was started).
  /// Null only when the website does not have it at all (405).
  Future<Map<String, dynamic>?> preview() async {
    try {
      return await api.get('/api/admin/live/preview');
    } catch (e) {
      if (e is AdminApiException && e.status == 404) return {'notFound': true, 'message': e.message, 'code': e.code};
      if (e is AdminApiException && e.status == 405) return null;
      rethrow;
    }
  }

  /// The shared live state (lower third, title...) that a second admin can change:
  /// {sessionId, state: idle|live, title, logo, lowerThird, rev, updatedBy}.
  /// Null when the website does not have Live control yet.
  Future<Map<String, dynamic>?> state() async {
    try {
      final r = await api.get('/api/admin/live/state');
      return r['live'] is Map ? (r['live'] as Map).cast<String, dynamic>() : r;
    } catch (e) {
      if (_missing(e)) return null;
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> patchState(Map<String, dynamic> patch, {int? baseRev}) async {
    try {
      final r = await api.post('/api/admin/live/state', {'patch': patch, 'baseRev': ?baseRev});
      return r['live'] is Map ? (r['live'] as Map).cast<String, dynamic>() : r;
    } catch (e) {
      if (_missing(e)) return null;
      rethrow;
    }
  }
}

/// Talks to the phone's live engine (LiveStreamer.java).
class LiveEngine {
  static const _ch = MethodChannel('alasad/live');
  static const _events = EventChannel('alasad/live/events');
  static const _video = MethodChannel('alasad/video');

  Stream<Map<String, dynamic>> get events => _events.receiveBroadcastStream().map((e) => (e as Map).cast<String, dynamic>());

  Future<bool> permissions() async => await _ch.invokeMethod<bool>('permissions') ?? false;

  /// Starts the camera preview; returns the Flutter texture and the size the phone records at.
  /// Starts the camera the way the screen is turned now (portrait or landscape).
  Future<({int texture, int recordHeight, bool portrait})> open() async {
    final r = (await _ch.invokeMethod<Map>('open', {
      'width': liveWidth,
      'height': liveHeight,
      'fps': 30,
      'bitrate': liveBitrate,
      'recordWidth': recordWidth,
      'recordHeight': recordHeight,
      'recordBitrate': recordBitrate,
    }))!;
    return (texture: (r['textureId'] as num).toInt(), recordHeight: (r['recordHeight'] as num?)?.toInt() ?? liveHeight, portrait: r['portrait'] == true);
  }

  Future<void> overlay(Uint8List? png) => _ch.invokeMethod('overlay', {'png': png});
  Future<void> start(String url, String? recordPath) => _ch.invokeMethod('start', {'url': url, 'recordPath': recordPath});
  Future<({String? path, int bytes})> stop() async {
    final r = await _ch.invokeMethod<Map>('stop') ?? const {};
    return (path: r['path'] as String?, bytes: (r['bytes'] as num?)?.toInt() ?? 0);
  }

  Future<void> flip() => _ch.invokeMethod('flip');

  /// sensor: the screen turns with the phone even with rotation lock on; lock: stays as it is; free: normal.
  Future<void> orientation(String mode) => _ch.invokeMethod('orientation', {'mode': mode}).catchError((Object _) {});

  /// The "You are live" notification that keeps the live going in the background.
  Future<void> foreground(bool on, [String text = '']) => _ch.invokeMethod('foreground', {'on': on, 'text': text}).catchError((Object _) {});
  Future<void> mute(bool on) => _ch.invokeMethod('mute', {'on': on});
  Future<void> keepScreenOn(bool on) => _ch.invokeMethod('keepScreenOn', {'on': on}).catchError((Object _) {});
  Future<void> close() => _ch.invokeMethod('close').catchError((Object _) {});
  Future<String> toGallery(String path, String name) async => await _ch.invokeMethod<String>('toGallery', {'path': path, 'name': name}) ?? '';

  static Future<int> freeSpace(String path) async {
    try {
      return (await _video.invokeMethod<num>('freeSpace', {'path': path}))?.toInt() ?? -1;
    } catch (_) {
      return -1;
    }
  }

  /// Where the copy is recorded: the app's own folder on the phone's storage.
  static Future<Directory> recordDir() async {
    final base = await getExternalStorageDirectory() ?? await getApplicationSupportDirectory();
    final d = Directory('${base.path}/Live');
    await d.create(recursive: true);
    return d;
  }
}

/// Draws the overlay (logo top right, lower third bottom left, or bottom right for Arabic)
/// as a transparent picture the size of the live frame.
class OverlayPainter {
  static ui.Image? _logo;
  static String _logoUrl = '';
  static bool _chip = true;

  /// Uses an uploaded logo (a data: URL) instead of the foundation's; empty goes back to it.
  static void setLogo(String url, bool chip) {
    if (url != _logoUrl) _logo = null;
    _logoUrl = url;
    _chip = chip;
  }

  static Future<ui.Image> _loadLogo() async {
    if (_logo != null) return _logo!;
    Uint8List? bytes;
    if (_logoUrl.startsWith('data:')) {
      try {
        bytes = base64Decode(_logoUrl.substring(_logoUrl.indexOf(',') + 1));
      } catch (_) {}
    }
    bytes ??= (await rootBundle.load('assets/images/logo.png')).buffer.asUint8List();
    final codec = await ui.instantiateImageCodec(bytes);
    return _logo = (await codec.getNextFrame()).image;
  }

  static final Map<bool, ui.Image> _imprints = {};
  static ui.Image? _medallion;

  static const _orange = Color(0xFFD17600);
  static const _brown = Color(0xFF432E16);

  /// Text in the house style: Tajawal Bold (Latin and Arabic), with Lato for Hausa letters Tajawal lacks (ɓ ɗ ƙ ƴ).
  static TextPainter _text(String s, double size, Color color, {required bool rtl, required double maxWidth, FontWeight weight = FontWeight.w700}) => TextPainter(
    text: TextSpan(
      text: s,
      style: TextStyle(fontFamily: 'Tajawal', fontFamilyFallback: const ['Lato'], fontWeight: weight, fontSize: size, color: color, height: 1.15),
    ),
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);

  /// A bar shaped like the foundation's design: both ends lean outwards, so the bottom edge is wider than the top.
  static Path _bar(double left, double top, double w, double h, double lean, double r) {
    final l0 = left + lean, r0 = left + w - lean; // top corners
    final l1 = left, r1 = left + w; // bottom corners
    final dx = lean * r / h; // how far the slanted side moves over one corner radius
    return Path()
      ..moveTo(l0 + r, top)
      ..lineTo(r0 - r, top)
      ..quadraticBezierTo(r0, top, r0 + dx, top + r)
      ..lineTo(r1 - dx, top + h - r)
      ..quadraticBezierTo(r1, top + h, r1 - r, top + h)
      ..lineTo(l1 + r, top + h)
      ..quadraticBezierTo(l1, top + h, l1 + dx, top + h - r)
      ..lineTo(l0 - dx, top + r)
      ..quadraticBezierTo(l0, top, l0 + r, top)
      ..close();
  }

  /// The foundation's lower third: lion medallion, orange name bar, white topic bar (an empty strip
  /// when there is no topic). Measured from the owner's design (3200 x 1800); mirrored for Arabic.
  static Future<void> _lowerThird(Canvas c, LiveOverlay o, int width, int height) async {
    final portrait = height > width;
    // Landscape follows the design's own scale; portrait uses the width so long names still fit.
    final u = portrait ? width / 1950 : height / 1800;
    final rtl = o.lang == 'ar';
    final medal = _medallion ??= await (() async {
      final bytes = (await rootBundle.load('assets/images/live_lower_medallion.png')).buffer.asUint8List();
      return (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    })();
    final maxText = width * (portrait ? 0.9 : 0.86) - 430 * u;
    final name = _text(o.name.trim(), 64 * u, Colors.white, rtl: rtl, maxWidth: maxText);
    final hasTopic = o.topic.trim().isNotEmpty;
    final topic = hasTopic ? _text(o.topic.trim(), 50 * u, _brown, rtl: rtl, maxWidth: maxText, weight: FontWeight.w400) : null;
    final textW = [name.width, topic?.width ?? 0.0].reduce((a, b) => a > b ? a : b);
    final barW = (textW + 430 * u).clamp(900 * u, width * (portrait ? 0.94 : 0.9));
    final nameH = 106 * u, topicH = hasTopic ? 82 * u : 34 * u, lean = 36 * u, r = 16 * u;
    final bottom = portrait ? height * 0.74 : height - 138 * u;
    final top = bottom - nameH - topicH;
    final left = (width - barW) / 2;
    // Arabic: the whole design is mirrored (medallion on the right, text from the right).
    c.save();
    if (rtl) {
      c.translate(width.toDouble(), 0);
      c.scale(-1, 1);
    }
    final shadow = Paint()
      ..color = const Color(0x55000000)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * u);
    c.drawPath(_bar(left, top + 6 * u, barW, nameH + topicH, lean, r), shadow);
    c.drawPath(_bar(left + 30 * u, top + nameH - 2 * u, barW - 40 * u, topicH + 2 * u, lean * topicH / nameH, r * 0.8), Paint()..color = Colors.white);
    c.drawPath(_bar(left, top, barW, nameH, lean, r), Paint()..color = _orange);
    final md = 262 * u;
    final mx = left + 190 * u - md / 2, my = top + (nameH + topicH) / 2 - md / 2 + (hasTopic ? 0 : 6 * u);
    c.drawCircle(Offset(mx + md / 2, my + md / 2 + 6 * u), md / 2, shadow);
    paintImage(canvas: c, rect: Rect.fromLTWH(mx, my, md, md), image: medal, filterQuality: FilterQuality.high);
    c.restore();
    // Text is drawn unmirrored so it reads the right way.
    final tx = rtl ? width - left - 355 * u : left + 355 * u;
    name.paint(c, Offset(rtl ? tx - name.width : tx, top + (nameH - name.height) / 2 + 2 * u));
    if (topic != null) topic.paint(c, Offset(rtl ? tx - topic.width + 6 * u : tx - 6 * u, top + nameH + (topicH - topic.height) / 2));
  }

  /// The programme tag at the top left, like the design's "Karatun Mako": an orange label on a white strip.
  static void _tag(Canvas c, LiveOverlay o, int width, int height) {
    final portrait = height > width;
    final u = portrait ? width / 1950 : height / 1800;
    final rtl = o.lang == 'ar';
    final t = _text(o.tag.trim(), 42 * u, Colors.white, rtl: rtl, maxWidth: width * 0.5);
    final w = t.width + 110 * u, h = 82 * u;
    final left = 121 * u, top = (portrait ? 150 : 60) * u;
    c.save();
    if (rtl) {
      c.translate(width.toDouble(), 0);
      c.scale(-1, 1);
    }
    c.drawPath(_bar(left + 40 * u, top + h - 4 * u, w - 80 * u, 30 * u, 10 * u, 10 * u), Paint()..color = Colors.white);
    c.drawPath(_bar(left, top, w, h, 22 * u, 14 * u), Paint()..color = _orange);
    c.restore();
    final x = rtl ? width - left - (w + t.width) / 2 : left + (w - t.width) / 2 + 8 * u;
    t.paint(c, Offset(x, top + (h - t.height) / 2 + 2 * u));
  }

  static Future<ui.Image> _loadImprint(bool portrait) async {
    final hit = _imprints[portrait];
    if (hit != null) return hit;
    final bytes = (await rootBundle.load(portrait ? 'assets/images/live_imprint_port.png' : 'assets/images/live_imprint_land.png')).buffer.asUint8List();
    final codec = await ui.instantiateImageCodec(bytes);
    return _imprints[portrait] = (await codec.getNextFrame()).image;
  }

  static Future<Uint8List> render(LiveOverlay o, {int width = liveWidth, int height = liveHeight}) async {
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final u = (width < height ? width : height) / 720; // design unit (short side)
    final portrait = height > width;
    if (o.showLogo && _logoUrl.isEmpty) {
      // The foundation's imprint: a full-frame design (logo top right, corner artwork), one for each shape.
      final imprint = await _loadImprint(portrait);
      paintImage(canvas: c, rect: Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), image: imprint, fit: BoxFit.cover, filterQuality: FilterQuality.high);
    } else if (o.showLogo) {
      final logo = await _loadLogo();
      var lh = 50 * u;
      var lw = logo.width * lh / logo.height;
      if (lw > width * 0.32) {
        lw = width * 0.32;
        lh = logo.height * lw / logo.width;
      }
      final pad = 12 * u;
      final box = RRect.fromRectAndRadius(Rect.fromLTWH(width - 28 * u - lw - pad * 2, 26 * u, lw + pad * 2, lh + pad * 1.4), Radius.circular(14 * u));
      if (_chip) c.drawRRect(box, Paint()..color = const Color(0xF2FFFFFF));
      paintImage(canvas: c, rect: Rect.fromLTWH(box.left + pad, box.top + pad * 0.7, lw, lh), image: logo, filterQuality: FilterQuality.high);
    }
    if (o.showLower && o.name.trim().isNotEmpty) await _lowerThird(c, o, width, height);
    if (o.showTag && o.tag.trim().isNotEmpty) _tag(c, o, width, height);
    final img = await rec.endRecording().toImage(width, height);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }
}

String fmtClock(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
