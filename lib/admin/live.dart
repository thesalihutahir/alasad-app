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
  const LiveOverlay({this.showLogo = true, this.showLower = true, this.name = '', this.topic = '', this.lang = 'en'});
  final bool showLogo;
  final bool showLower;
  final String name;
  final String topic;
  final String lang;

  LiveOverlay copyWith({bool? showLogo, bool? showLower, String? name, String? topic, String? lang}) =>
      LiveOverlay(showLogo: showLogo ?? this.showLogo, showLower: showLower ?? this.showLower, name: name ?? this.name, topic: topic ?? this.topic, lang: lang ?? this.lang);

  Map<String, dynamic> toJson() => {
    'logo': {'show': showLogo},
    // A lower third without a name is never shown (the website refuses it).
    'lowerThird': {'show': showLower && name.trim().isNotEmpty, 'name': name.trim(), 'topic': topic.trim(), 'lang': lang},
  };

  static LiveOverlay from(Map<String, dynamic> m) {
    final l = m['lowerThird'] is Map ? (m['lowerThird'] as Map) : const {};
    final g = m['logo'] is Map ? (m['logo'] as Map) : const {};
    return LiveOverlay(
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
    if (o.showLower && o.name.trim().isNotEmpty) {
      final ar = o.lang == 'ar';
      final dir = ar ? TextDirection.rtl : TextDirection.ltr;
      TextPainter tp(String s, TextStyle st) => TextPainter(
        text: TextSpan(text: s, style: st),
        textDirection: dir,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: width * (portrait ? 0.86 : 0.62));
      final name = tp(
        o.name.trim(),
        TextStyle(fontFamily: ar ? 'Tajawal' : 'Agency', fontWeight: ar ? FontWeight.w700 : FontWeight.w400, fontSize: (ar ? 34 : 38) * u, color: Colors.white, height: 1.1),
      );
      final topic = o.topic.trim().isEmpty
          ? null
          : tp(o.topic.trim(), TextStyle(fontFamily: ar ? 'Tajawal' : 'Lato', fontWeight: FontWeight.w700, fontSize: 18 * u, color: const Color(0xFF432E16), height: 1.2));
      final side = (portrait ? 28 : 44) * u;
      // Portrait: higher up, clear of Facebook's comments at the bottom of the screen.
      final bottom = portrait ? height * 0.74 : height - 46 * u;
      final topicH = topic == null ? 0.0 : topic.height + 14 * u;
      final nameH = name.height + 18 * u;
      final nameW = name.width + 40 * u;
      final top = bottom - topicH - nameH;
      final accent = 6 * u;
      final nx = ar ? width - side - nameW : side;
      // Name bar: dark brown with a gold edge (on the outer side).
      c.drawRect(Rect.fromLTWH(nx, top, nameW, nameH), Paint()..color = const Color(0xEB432E16));
      c.drawRect(Rect.fromLTWH(ar ? nx + nameW - accent : nx, top, accent, nameH), Paint()..color = const Color(0xFFD17600));
      name.paint(c, Offset(nx + 20 * u + (ar ? -accent / 2 : accent / 2), top + 9 * u));
      if (topic != null) {
        final tw = topic.width + 28 * u;
        final tx = ar ? width - side - tw : side;
        c.drawRect(Rect.fromLTWH(tx, top + nameH, tw, topicH), Paint()..color = const Color(0xF7FFFFFF));
        topic.paint(c, Offset(tx + 14 * u, top + nameH + 7 * u));
      }
    }
    final img = await rec.endRecording().toImage(width, height);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }
}

String fmtClock(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
