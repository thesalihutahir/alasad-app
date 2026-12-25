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

/// What the live sends: 720p at 30 frames a second, about 3 Mbps (Facebook's advice for 720p), or 1080p,
/// and a 1080p copy at about 5 Mbps kept on the phone (about 2.2 GB an hour).
/// 1080p (about 5 Mbps) can be chosen in the live settings; it is fixed once live.
bool liveFullHd = false;
int get liveWidth => liveFullHd ? 1920 : 1280;
int get liveHeight => liveFullHd ? 1080 : 720;
int get liveBitrate => liveFullHd ? 5000000 : 3000000;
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
    this.next,
    this.path = 'direct',
    this.destinations = const {},
    this.relayReady = false,
    this.youtube = const {},
  });

  /// The website's YouTube connection ({available, connected, channelTitle, lastError, link}).
  /// When connected, the website makes each YouTube live itself (no key needed).
  final Map<String, dynamic> youtube;
  bool get youtubeConnected => youtube['connected'] == true && youtubeError.isEmpty;

  /// Why the YouTube connection failed last time ('' when fine). The saved key is the backup then.
  String get youtubeError {
    final e = youtube['lastError'];
    if (e == null) return '';
    if (e is Map) return '${e['message'] ?? 'unknown problem'}';
    return '$e';
  }

  /// The website reaches this platform through its own connection (no stream key is typed).
  bool connected(String id) => switch (id) {
    'facebook' => pageMode,
    'youtube' => youtubeConnected,
    _ => destinations[id]?['connected'] == true,
  };

  /// The website has the Cloudflare relay set up.
  final bool relayReady;

  /// "direct": the phone sends to each platform itself. "relay": the phone sends once, to the
  /// foundation's Cloudflare relay, which passes it on to every platform.
  String path;

  /// facebook / youtube / instagram / tiktok -> {on, ready (a key is saved), needsKey}.
  Map<String, Map<String, dynamic>> destinations;

  /// The next planned live ({at ms, title, orientation}), or null. Set from Live control.
  Map<String, dynamic>? next;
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

  /// Loaded from this phone's last copy because there is no internet (recording offline only).
  bool offline = false;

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

  /// [offlineOk]: with no internet, use the copy kept from the last time (speakers, settings), so
  /// the studio still opens for an offline recording.
  Future<LiveSettings> load({bool offlineOk = false}) async {
    Map<String, dynamic>? r;
    try {
      r = await api.get('/api/admin/live');
      try {
        (await SharedPreferences.getInstance()).setString('live_settings_copy', jsonEncode({...r, 'key': null}));
      } catch (_) {}
    } catch (e) {
      if (_missing(e)) return _local();
      final offline = e is AdminApiException ? e.status == 0 : (e is SocketException || e is TimeoutException || e is HttpException);
      if (!offlineOk || !offline) rethrow;
      final copy = (await SharedPreferences.getInstance()).getString('live_settings_copy');
      final m = copy == null ? <String, dynamic>{} : (jsonDecode(copy) as Map).cast<String, dynamic>();
      return _fromServer(m)..offline = true;
    }
    return _fromServer(r);
  }

  LiveSettings _fromServer(Map<String, dynamic> r) {
    {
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
        next: r['next'] is Map ? (r['next'] as Map).cast<String, dynamic>() : null,
        path: r['path'] == 'relay' ? 'relay' : 'direct',
        relayReady: r['relayReady'] == true,
        youtube: r['youtube'] is Map ? (r['youtube'] as Map).cast<String, dynamic>() : const {},
        destinations: {
          if (r['destinations'] is Map)
            for (final e in (r['destinations'] as Map).entries)
              if (e.value is Map) '${e.key}': (e.value as Map).cast<String, dynamic>(),
        },
      );
    }
  }

  /// Before the website had live settings: kept on the phone.
  Future<LiveSettings> _local() async {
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

  /// Where this live goes. Asked for just before connecting (keys are never kept on the phone).
  /// [platforms]: the ones chosen for this live. [once]: keys typed for this live only
  /// (Instagram gives a new one each time). A private test goes to Facebook only.
  Future<List<LiveTarget>> streamTargets(LiveSettings s, {String title = '', bool test = false, List<String> platforms = const ['facebook'], Map<String, LiveTarget> once = const {}}) async {
    final multi = platforms.any((p) => p != 'facebook') && !test;
    if (!s.fromServer || !multi) {
      // As before: Facebook only.
      return [LiveTarget('facebook', 'Facebook', await streamUrl(s, title: title, test: test))];
    }
    if (once.isNotEmpty && s.path == 'relay') {
      // The relay needs the typed keys on the server; they are used for this live only.
      try {
        await api.post('/api/admin/live/once', {
          for (final e in once.entries) e.key: {'server': e.value.server, 'key': e.value.key},
        });
      } catch (e) {
        if (_missing(e)) throw AdminApiException('Going live on several platforms needs a website update that is not published yet.');
        rethrow;
      }
    }
    final Map<String, dynamic> r;
    try {
      r = await api.get('/api/admin/live?withKey=1&title=${Uri.encodeQueryComponent(title)}&platforms=${platforms.join(',')}');
    } on AdminApiException catch (e) {
      if (e.status == 409) throw AdminApiException('No Facebook stream key is saved yet. A Super Admin can add it in Live settings.');
      rethrow;
    }
    videoUrl = '${r['videoUrl'] ?? ''}';
    youtubeUrl = '${r['youtubeUrl'] ?? ''}';
    missing = [
      for (final m in (r['missing'] as List? ?? const []))
        if (m is Map) '${m['label'] ?? m['id']}${'${m['note'] ?? ''}'.isEmpty ? '' : ' (${m['note']})'}',
    ];
    final ytNote = '${r['youtubeNote'] ?? ''}';
    final ytSent = (r['targets'] as List? ?? const []).any((t) => t is Map && t['id'] == 'youtube');
    notes = [if (ytNote.isNotEmpty && ytSent) 'YouTube: sent with the saved key ($ytNote)'];
    if (ytNote.isNotEmpty && !ytSent && !missing.any((m) => m.startsWith('YouTube'))) missing = [...missing, 'YouTube ($ytNote)'];
    relayOutputs = [
      for (final o in (r['outputs'] as List? ?? const []))
        if (o is Map) '${o['label'] ?? o['id']}',
    ];
    final out = <LiveTarget>[];
    for (final t in (r['targets'] as List? ?? const [])) {
      if (t is! Map) continue;
      final key = '${t['key'] ?? ''}'.trim();
      final server = '${t['server'] ?? ''}';
      if (key.isEmpty) continue;
      out.add(LiveTarget('${t['id']}', '${t['label'] ?? t['id']}', LiveTarget.join(server, key)));
    }
    if (out.isEmpty) {
      // An older website: only the Facebook key.
      final key = '${r['key'] ?? ''}'.trim();
      if (key.isEmpty) throw AdminApiException('No Facebook stream key is saved yet. A Super Admin can add it in Live settings.');
      out.add(LiveTarget('facebook', 'Facebook', LiveTarget.join('${r['server'] ?? ''}'.isEmpty ? s.server : '${r['server']}', key)));
    }
    // Direct: the keys typed for this live go straight from the phone.
    if (r['path'] != 'relay') {
      for (final e in once.entries) {
        if (platforms.contains(e.key) && !out.any((t) => t.id == e.key) && e.value.key.trim().isNotEmpty) out.add(e.value);
      }
    }
    return out;
  }

  /// Chosen platforms the live could not go to (no key), with why: shown to the broadcaster.
  List<String> missing = const [];

  /// Things to know about platforms that did get the live (such as YouTube using the saved key).
  List<String> notes = const [];

  /// The YouTube live's link when the website made it (YouTube connected), else empty.
  String youtubeUrl = '';

  /// What the relay passes the live on to (relay path only), for the screen.
  List<String> relayOutputs = const [];

  /// Each platform's state through the relay, or null when there is none.
  Future<List<Map<String, dynamic>>?> relayState() async {
    try {
      final r = await api.get('/api/admin/live/relay');
      return [
        for (final o in (r['outputs'] as List? ?? const []))
          if (o is Map) o.cast<String, dynamic>(),
      ];
    } catch (e) {
      if (_missing(e)) return null;
      rethrow;
    }
  }

  /// Saves which platforms are on, their fixed keys (YouTube, TikTok) and the path (Super Admins).
  Future<void> saveDestinations(LiveSettings s, {required Map<String, Map<String, dynamic>> destinations, required String path}) async {
    try {
      await api.put('/api/admin/live', {'destinations': destinations, 'path': path});
    } catch (e) {
      if (_missing(e) || (e is AdminApiException && e.status == 400)) throw AdminApiException('Choosing platforms needs a website update that is not published yet.');
      rethrow;
    }
    s.path = path;
    for (final e in destinations.entries) {
      s.destinations[e.key] = {...?s.destinations[e.key], 'on': e.value['on'] == true, if ('${e.value['key'] ?? ''}'.isNotEmpty) 'ready': true};
    }
  }

  /// Plans the next live (the website reminds the team 15 minutes before), or clears it.
  Future<void> schedule(LiveSettings s, {DateTime? at, String title = '', String orientation = 'landscape'}) async {
    final body = at == null ? {'clear': true} : {'at': at.millisecondsSinceEpoch, 'title': title, 'orientation': orientation};
    try {
      await api.put('/api/admin/live/schedule', body);
    } catch (e) {
      if (_missing(e)) throw AdminApiException('Planning a live needs a website update that is not published yet.');
      rethrow;
    }
    s.next = at == null ? null : body;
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

  /// Answers a viewer's comment as the Facebook Page (public lives only).
  Future<void> replyToComment(String commentId, String message) async {
    try {
      await api.post('/api/admin/live/comment-reply', {'commentId': commentId, 'message': message});
    } catch (e) {
      if (_missing(e)) throw AdminApiException('Replying needs a website update that is not published yet.');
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

  /// During a public Facebook live: viewers and the newest comments, for admins only.
  /// {available, viewers, comments: [{id, name, message, at, fromPage}], note, needsPermission}.
  /// Null when the website does not have it yet.
  Future<Map<String, dynamic>?> audience({String after = ''}) async {
    try {
      return await api.get('/api/admin/live/audience${after.isEmpty ? '' : '?after=${Uri.encodeQueryComponent(after)}'}');
    } catch (e) {
      if (_missing(e)) return null;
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
/// One place the live is sent to: a platform (Facebook, YouTube, Instagram, TikTok) or the relay.
class LiveTarget {
  LiveTarget(this.id, this.label, this.url, {this.server = '', this.key = ''});
  final String id, label, url;

  /// Only for keys typed for one live.
  final String server, key;

  static String join(String server, String key) {
    key = key.trim();
    if (key.startsWith('rtmp')) return key;
    server = server.trim();
    return server.endsWith('/') ? '$server$key' : '$server/$key';
  }

  /// A key typed on the Go live screen (Instagram's Live Producer, TikTok).
  static LiveTarget typed(String id, String label, String server, String key) => LiveTarget(id, label, join(server, key), server: server.trim(), key: key.trim());
}

/// The platforms the foundation can go live on, in order. Facebook is always first.
const livePlatforms = [('facebook', 'Facebook'), ('youtube', 'YouTube'), ('instagram', 'Instagram'), ('tiktok', 'TikTok')];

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

  /// One layer over the camera: a picture (png) or animated GIF, at x, y (top left), w, h in
  /// percent of the frame, drawn in z order. Leave out the picture to only move or fade it.
  /// [seq]: a pack of frames played from now (see tool/anim); [seqEnd]: hold, loop or remove.
  /// [clipL] and [clipR]: only this part of the picture shows (percent of its width).
  Future<void> layer(String id, {Uint8List? png, Uint8List? gif, Uint8List? seq, String? seqEnd, double? x, double? y, double? w, double? h, double? alpha, int? z, double? clipL, double? clipR}) =>
      _ch.invokeMethod('layer', {'id': id, 'png': png, 'gif': gif, 'seq': seq, 'seqEnd': seqEnd, 'x': x, 'y': y, 'w': w, 'h': h, 'alpha': alpha, 'z': z, 'clipL': clipL, 'clipR': clipR});

  /// Animates a layer to these values over [ms] (ease: out, in, inOut, back, linear).
  Future<void> layerAnim(String id, {double? x, double? y, double? w, double? h, double? alpha, double? clipL, double? clipR, int ms = 400, String ease = 'out', bool remove = false}) =>
      _ch.invokeMethod('layerAnim', {'id': id, 'x': x, 'y': y, 'w': w, 'h': h, 'alpha': alpha, 'clipL': clipL, 'clipR': clipR, 'ms': ms, 'ease': ease, 'remove': remove});

  /// Plays a sound (16-bit PCM, 44.1 kHz stereo) mixed into the microphone; null stops it.
  Future<void> sound(Uint8List? pcm, {double gain = 0.9}) => _ch.invokeMethod('sound', {'pcm': pcm, 'gain': gain}).catchError((Object _) {});

  Future<void> layerRemove(String id) => _ch.invokeMethod('layerRemove', {'id': id});
  Future<void> layersClear() => _ch.invokeMethod('layersClear');
  Future<void> start(String url, String? recordPath, {List<LiveTarget>? targets}) => _ch.invokeMethod('start', {
    'url': url,
    'recordPath': recordPath,
    if (targets != null)
      'targets': [
        for (final t in targets) {'id': t.id, 'url': t.url},
      ],
  });

  /// Stops one platform only; the others and the recording go on.
  Future<void> stopTarget(String id) => _ch.invokeMethod('stopTarget', {'id': id}).catchError((Object _) {});
  Future<({String? path, int bytes})> stop() async {
    final r = await _ch.invokeMethod<Map>('stop') ?? const {};
    return (path: r['path'] as String?, bytes: (r['bytes'] as num?)?.toInt() ?? 0);
  }

  Future<void> flip() => _ch.invokeMethod('flip');

  /// Camera zoom (1 = none). Gives back the zoom now and the camera's range.
  Future<({double zoom, double min, double max})> zoom([double? level]) async {
    try {
      final m = await _ch.invokeMapMethod<String, dynamic>('zoom', {'level': level}) ?? const {};
      return (zoom: (m['zoom'] as num?)?.toDouble() ?? 1.0, min: (m['min'] as num?)?.toDouble() ?? 1.0, max: (m['max'] as num?)?.toDouble() ?? 1.0);
    } catch (_) {
      return (zoom: 1.0, min: 1.0, max: 1.0);
    }
  }

  /// Stops sending to Facebook only; the recording goes on.
  Future<void> stopStream() => _ch.invokeMethod('stopStream').catchError((Object _) {});

  /// sensor: the screen turns with the phone even with rotation lock on; lock: stays as it is; free: normal.
  Future<void> orientation(String mode) => _ch.invokeMethod('orientation', {'mode': mode}).catchError((Object _) {});

  /// The "You are live" notification that keeps the live going in the background.
  Future<void> foreground(bool on, [String text = '']) => _ch.invokeMethod('foreground', {'on': on, 'text': text}).catchError((Object _) {});
  Future<void> mute(bool on) => _ch.invokeMethod('mute', {'on': on});
  Future<void> keepScreenOn(bool on) => _ch.invokeMethod('keepScreenOn', {'on': on}).catchError((Object _) {});
  Future<void> close() => _ch.invokeMethod('close').catchError((Object _) {});

  /// Puts a recording into the Gallery (Movies/Al-Asad Live). Unless [keep], the app's own copy is
  /// removed once the Gallery copy is checked to be whole: {where, uri, path, bytes, moved}.
  Future<Map<String, dynamic>> toGallery(String path, String name, {bool keep = false}) async =>
      (await _ch.invokeMapMethod<String, dynamic>('toGallery', {'path': path, 'name': name, 'keep': keep})) ?? const {};

  /// Size of a Gallery video the app put there, or -1 once it is gone.
  Future<int> gallerySize(String uri) async => (await _ch.invokeMethod<num>('gallerySize', {'uri': uri}))?.toInt() ?? -1;

  /// Copies a Gallery video into [out] (for phones that do not let the app read it in place).
  Future<void> galleryCopy(String uri, String out) => _ch.invokeMethod('galleryCopy', {'uri': uri, 'out': out});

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
  /// Kept for older callers: an uploaded logo no longer replaces the imprint (it is a picture layer now).
  static void setLogo(String url, bool chip) {}

  static final Map<bool, ui.Image> _imprints = {};
  static ui.Image? _medallion;

  static const _orange = Color(0xFFD17600);
  static const _brown = Color(0xFF432E16);

  /// Latin text in Agency (the foundation's display face), Arabic in Tajawal Bold. Lato fills in the Hausa
  /// letters Agency lacks (ɓ ɗ ƙ ƴ).
  static TextPainter _text(String s, double size, Color color, {required bool rtl, required double maxWidth}) => TextPainter(
    text: TextSpan(
      text: s,
      style: rtl
          ? TextStyle(fontFamily: 'Tajawal', fontFamilyFallback: const ['Lato'], fontWeight: FontWeight.w700, fontSize: size * 0.86, color: color, height: 1.15)
          : TextStyle(fontFamily: 'Agency', fontFamilyFallback: const ['Lato'], fontSize: size, color: color, height: 1.1),
    ),
    textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
    maxLines: 1,
    ellipsis: '…',
  )..layout(maxWidth: maxWidth);

  /// A polygon with each corner rounded by its own radius: the corner is replaced by a curve that
  /// starts and ends [r] along the two sides, which is how the design's corners are drawn.
  static Path _rounded(List<Offset> pts, List<double> radii) {
    final p = Path();
    final n = pts.length;
    for (var i = 0; i < n; i++) {
      final prev = pts[(i - 1 + n) % n], cur = pts[i], next = pts[(i + 1) % n];
      Offset toward(Offset from, Offset to, double d) {
        final v = to - from;
        final len = v.distance;
        return from + v * ((d / len).clamp(0.0, 0.5));
      }

      final a = toward(cur, prev, radii[i]), b = toward(cur, next, radii[i]);
      if (i == 0) {
        p.moveTo(a.dx, a.dy);
      } else {
        p.lineTo(a.dx, a.dy);
      }
      p.quadraticBezierTo(cur.dx, cur.dy, b.dx, b.dy);
    }
    return p..close();
  }

  /// The design's bar: both ends lean outwards (the bottom edge is wider than the top), traced from
  /// the owner's artwork at 3200 x 1800: a side moves out about 0.31 of the bar's height.
  static Path _bar(double left, double top, double w, double h, {required double rTop, required double rBottom, double slope = 0.31}) {
    // A negative slope leans the ends inwards (the bottom edge narrower), as the tag's white strip does.
    if (slope < 0) {
      final lean = -h * slope;
      return _rounded([Offset(left, top), Offset(left + w, top), Offset(left + w - lean, top + h), Offset(left + lean, top + h)], [rTop, rTop, rBottom, rBottom]);
    }
    final lean = h * slope;
    return _rounded([Offset(left + lean, top), Offset(left + w - lean, top), Offset(left + w, top + h), Offset(left, top + h)], [rTop, rTop, rBottom, rBottom]);
  }

  static const _shadow = Color(0x66000000);

  /// The foundation's lower third, traced from the owner's design (3200 x 1800 frame):
  /// orange name bar 106 high, white topic bar 84 high below it (a thin empty strip with a name
  /// only), lion medallion 263 wide over the left end. For Arabic the bars are mirrored and the
  /// text runs from the right; the medallion moves to the right but the lion is never flipped.
  static Future<void> _lowerThird(Canvas c, LiveOverlay o, int width, int height) async {
    final portrait = height > width;
    // Landscape follows the design's own scale; portrait uses the width so long names still fit.
    final u = portrait ? width / 1950 : height / 1800;
    final rtl = o.lang == 'ar';
    final medal = _medallion ??= await (() async {
      final bytes = (await rootBundle.load('assets/live/medal.png')).buffer.asUint8List();
      return (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    })();
    const textStart = 364.0, textEnd = 290.0;
    final maxBar = width * (portrait ? 0.94 : 0.9);
    final maxText = maxBar - (textStart + textEnd) * u;
    final name = _text(o.name.trim(), 56 * u, Colors.white, rtl: rtl, maxWidth: maxText);
    final hasTopic = o.topic.trim().isNotEmpty;
    final topic = hasTopic ? _text(o.topic.trim(), 50 * u, _brown, rtl: rtl, maxWidth: maxText) : null;
    final textW = [name.width, topic?.width ?? 0.0].reduce((a, b) => a > b ? a : b);
    final barW = (textW + (textStart + textEnd) * u).clamp(1500 * u, maxBar);
    final nameH = 106 * u, topicH = hasTopic ? 84 * u : 44 * u;
    // Landscape: the design's own place (orange bar from 1472 of 1800). The name bar stays put when a
    // topic is added or removed. Portrait: low in the frame, clear of the bottom corner artwork.
    final top = portrait ? height * 0.8 : 1472 * u;
    final left = (width - barW) / 2;
    double mx(double x) => rtl ? width - x : x; // mirror a position for Arabic
    final blur = Paint()
      ..color = _shadow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 14 * u);

    c.save();
    if (rtl) {
      c.translate(width.toDouble(), 0);
      c.scale(-1, 1);
    }
    // Shadows first (down and to the outer end), then the white bar under the orange one.
    final white = _bar(left + 30 * u, top + nameH - 30 * u, barW - 60 * u + 30 * u * 0.62, topicH + 30 * u, rTop: 0, rBottom: 30 * u);
    final orange = _bar(left, top, barW, nameH, rTop: 42 * u, rBottom: 24 * u);
    c.drawPath(white.shift(Offset(6 * u, 12 * u)), blur);
    c.drawPath(orange.shift(Offset(6 * u, 12 * u)), blur);
    c.drawPath(white, Paint()..color = Colors.white);
    c.drawPath(orange, Paint()..color = _orange);
    c.restore();

    // The medallion: placed by the mirrored position, drawn the right way round.
    // The medallion picture carries its own shadow and a margin round it (see medalRect).
    paintImage(canvas: c, rect: medalRect(o, width, height), image: medal, filterQuality: FilterQuality.high);

    final tx = mx(left + textStart * u);
    name.paint(c, Offset(rtl ? tx - name.width : tx, top + (nameH - name.height) / 2 + 3 * u));
    if (topic != null) topic.paint(c, Offset(rtl ? tx - topic.width : tx, top + nameH + (topicH - topic.height) / 2 + 2 * u));
  }

  /// The lower third's layout (also used to place its animated parts).
  static ({double u, double left, double top, double barW, double nameH, double topicH, bool rtl, TextPainter name, TextPainter? topic}) _lowerLayout(LiveOverlay o, int width, int height) {
    final portrait = height > width;
    final u = portrait ? width / 1950 : height / 1800;
    final rtl = o.lang == 'ar';
    const textStart = 364.0, textEnd = 290.0;
    final maxBar = width * (portrait ? 0.94 : 0.9);
    final maxText = maxBar - (textStart + textEnd) * u;
    final name = _text(o.name.trim(), 56 * u, Colors.white, rtl: rtl, maxWidth: maxText);
    final hasTopic = o.topic.trim().isNotEmpty;
    final topic = hasTopic ? _text(o.topic.trim(), 50 * u, _brown, rtl: rtl, maxWidth: maxText) : null;
    final textW = [name.width, topic?.width ?? 0.0].reduce((a, b) => a > b ? a : b);
    final barW = (textW + (textStart + textEnd) * u).clamp(1500 * u, maxBar);
    final nameH = 106 * u, topicH = hasTopic ? 84 * u : 44 * u;
    final top = portrait ? height * 0.8 : 1472 * u;
    return (u: u, left: (width - barW) / 2, top: top, barW: barW, nameH: nameH, topicH: topicH, rtl: rtl, name: name, topic: topic);
  }

  /// Height of the white (topic) bar, for its slide.
  static double lowerTopicHeight(LiveOverlay o, int width, int height) => _lowerLayout(o, width, height).topicH;

  /// Where the medallion picture goes: centred on the medallion, with room for its shadow and for
  /// the little overshoot when it pops in (the same box as its animation's frames).
  static Rect medalRect(LiveOverlay o, int width, int height) {
    final l = _lowerLayout(o, width, height);
    final md = 263 * l.u;
    final x = l.left + 195 * l.u;
    final cx = l.rtl ? width - x : x, cy = l.top + (l.topic != null ? 90 * l.u : 70 * l.u);
    final half = md * 0.62 + 50 * l.u;
    return Rect.fromCenter(center: Offset(cx, cy), width: 2 * half, height: 2 * half);
  }

  static Future<({Uint8List png, Rect r})> _piece(Rect r, void Function(Canvas c) draw) async {
    final box = Rect.fromLTRB(r.left.floorToDouble(), r.top.floorToDouble(), r.right.ceilToDouble(), r.bottom.ceilToDouble());
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..translate(-box.left, -box.top);
    draw(c);
    final img = await rec.endRecording().toImage(box.width.toInt().clamp(1, 8000), box.height.toInt().clamp(1, 8000));
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return (png: data!.buffer.asUint8List(), r: box);
  }

  /// The lower third in separate pieces for its animation: white bar, orange bar, name, topic.
  /// Each picture is only as big as its piece; [r] is where it goes in the frame (pixels).
  static Future<Map<String, ({Uint8List png, Rect r})>> lowerPieces(LiveOverlay o, int width, int height) async {
    final l = _lowerLayout(o, width, height);
    final u = l.u;
    final white = _bar(l.left + 30 * u, l.top + l.nameH - 30 * u, l.barW - 60 * u + 30 * u * 0.62, l.topicH + 30 * u, rTop: 0, rBottom: 30 * u);
    final orange = _bar(l.left, l.top, l.barW, l.nameH, rTop: 42 * u, rBottom: 24 * u);
    final blur = Paint()
      ..color = _shadow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 14 * u);
    Rect mirror(Rect r) => l.rtl ? Rect.fromLTRB(width - r.right, r.top, width - r.left, r.bottom) : r;
    void flip(Canvas c) {
      if (l.rtl) {
        c.translate(width.toDouble(), 0);
        c.scale(-1, 1);
      }
    }

    final pad = 40 * u;
    final out = <String, ({Uint8List png, Rect r})>{};
    out['lower_white'] = await _piece(mirror(white.getBounds().inflate(pad).shift(Offset(6 * u, 12 * u)).expandToInclude(white.getBounds())), (c) {
      flip(c);
      c.drawPath(white.shift(Offset(6 * u, 12 * u)), blur);
      c.drawPath(white, Paint()..color = Colors.white);
    });
    out['lower_orange'] = await _piece(mirror(orange.getBounds().inflate(pad).shift(Offset(6 * u, 12 * u)).expandToInclude(orange.getBounds())), (c) {
      flip(c);
      c.drawPath(orange.shift(Offset(6 * u, 12 * u)), blur);
      c.drawPath(orange, Paint()..color = _orange);
    });
    const textStart = 364.0;
    final x = l.left + textStart * u;
    final tx = l.rtl ? width - x : x;
    final nameAt = Offset(l.rtl ? tx - l.name.width : tx, l.top + (l.nameH - l.name.height) / 2 + 3 * u);
    out['lower_name'] = await _piece((nameAt & l.name.size).inflate(4 * u), (c) => l.name.paint(c, nameAt));
    final topic = l.topic;
    if (topic != null) {
      final at = Offset(l.rtl ? tx - topic.width : tx, l.top + l.nameH + (l.topicH - topic.height) / 2 + 2 * u);
      out['lower_topic'] = await _piece((at & topic.size).inflate(4 * u), (c) => topic.paint(c, at));
    }
    return out;
  }

  /// The tag in two pieces for its animation: the white strip and the orange label with its words.
  static Future<Map<String, ({Uint8List png, Rect r})>> tagPieces(LiveOverlay o, int width, int height) async {
    final portrait = height > width;
    final u = portrait ? width / 1950 : height / 1800;
    final rtl = o.lang == 'ar';
    final t = _text(o.tag.trim(), 52 * u, Colors.white, rtl: rtl, maxWidth: width * 0.5);
    final w = (t.width + 155 * u).clamp(420 * u, width * 0.6), h = 90 * u;
    final left = 175 * u, top = (portrait ? 160 : 95) * u;
    final strip = _bar(left + 53 * u, top + h - 6 * u, w - 106 * u, 43 * u, rTop: 0, rBottom: 26 * u, slope: -0.3);
    final label = _bar(left, top, w, h, rTop: 34 * u, rBottom: 16 * u, slope: 0.17);
    final blur = Paint()
      ..color = _shadow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * u);
    return {
      'tag_strip': await _piece(strip.getBounds().inflate(4 * u), (c) => c.drawPath(strip, Paint()..color = Colors.white)),
      'tag_label': await _piece(label.getBounds().inflate(30 * u).shift(Offset(4 * u, 8 * u)).expandToInclude(label.getBounds()), (c) {
        c.drawPath(label.shift(Offset(4 * u, 8 * u)), blur);
        c.drawPath(label, Paint()..color = _orange);
        t.paint(c, Offset(left + w / 2 - t.width / 2, top + (h - t.height) / 2 + 2 * u));
      }),
    };
  }

  /// The programme tag at the top left, like the design's "Karatun Mako": an orange label on a white strip.
  /// Always top left, also in Arabic: the foundation's logo is in the top-right corner.
  static void _tag(Canvas c, LiveOverlay o, int width, int height) {
    final portrait = height > width;
    final u = portrait ? width / 1950 : height / 1800;
    final rtl = o.lang == 'ar';
    final t = _text(o.tag.trim(), 52 * u, Colors.white, rtl: rtl, maxWidth: width * 0.5);
    final w = (t.width + 155 * u).clamp(420 * u, width * 0.6), h = 90 * u;
    final left = 175 * u, top = (portrait ? 160 : 95) * u;
    final strip = _bar(left + 53 * u, top + h - 6 * u, w - 106 * u, 43 * u, rTop: 0, rBottom: 26 * u, slope: -0.3);
    final label = _bar(left, top, w, h, rTop: 34 * u, rBottom: 16 * u, slope: 0.17);
    final blur = Paint()
      ..color = _shadow
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 10 * u);
    c.drawPath(label.shift(Offset(4 * u, 8 * u)), blur);
    c.drawPath(strip, Paint()..color = Colors.white);
    c.drawPath(label, Paint()..color = _orange);
    final cx = left + w / 2;
    t.paint(c, Offset(cx - t.width / 2, top + (h - t.height) / 2 + 2 * u));
  }

  static Future<ui.Image> _loadImprint(bool portrait) async {
    final hit = _imprints[portrait];
    if (hit != null) return hit;
    final bytes = (await rootBundle.load(portrait ? 'assets/images/live_imprint_port.png' : 'assets/images/live_imprint_land.png')).buffer.asUint8List();
    final codec = await ui.instantiateImageCodec(bytes);
    return _imprints[portrait] = (await codec.getNextFrame()).image;
  }

  /// Everything in one picture (the Live control preview, and phones that only draw one layer).
  /// The foundation's imprint is the default frame; there is no corner logo any more (owner, 23 Dec).
  static Future<Uint8List> render(LiveOverlay o, {int? width, int? height}) async {
    width ??= liveWidth;
    height ??= liveHeight;
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    if (o.showLogo) await _paintPart(c, 'imprint', o, width, height);
    if (o.showLower && o.name.trim().isNotEmpty) await _paintPart(c, 'lower', o, width, height);
    if (o.showTag && o.tag.trim().isNotEmpty) await _paintPart(c, 'tag', o, width, height);
    return _png(rec, width, height);
  }

  /// One part on its own, the size of the whole frame: 'imprint', 'lower' or 'tag'. The phone
  /// draws each as its own layer so it can be animated in and out.
  static Future<Uint8List> renderPart(String part, LiveOverlay o, {int? width, int? height}) async {
    width ??= liveWidth;
    height ??= liveHeight;
    final rec = ui.PictureRecorder();
    await _paintPart(Canvas(rec), part, o, width, height);
    return _png(rec, width, height);
  }

  static Future<Uint8List> _png(ui.PictureRecorder rec, int width, int height) async {
    final img = await rec.endRecording().toImage(width, height);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }

  static Future<void> _paintPart(Canvas c, String part, LiveOverlay o, int width, int height) async {
    final portrait = height > width;
    switch (part) {
      case 'imprint':
        // The foundation's imprint: a full-frame design (logo top right, corner artwork), one for each shape.
        final imprint = await _loadImprint(portrait);
        paintImage(canvas: c, rect: Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()), image: imprint, fit: BoxFit.cover, filterQuality: FilterQuality.high);
      case 'lower':
        if (o.name.trim().isNotEmpty) await _lowerThird(c, o, width, height);
      case 'tag':
        if (o.tag.trim().isNotEmpty) _tag(c, o, width, height);
    }
  }
}

String fmtClock(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60, s = d.inSeconds % 60;
  return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
}
