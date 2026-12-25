import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'live.dart';

/// Where a picture sits in one shape of the frame: top left corner and width, in percent.
class MediaPlace {
  const MediaPlace(this.x, this.y, this.w);
  final double x, y, w;
  Map<String, dynamic> toJson() => {'x': x, 'y': y, 'w': w};
  static MediaPlace? from(Object? m) => m is Map ? MediaPlace(((m['x'] as num?) ?? 0).toDouble(), ((m['y'] as num?) ?? 0).toDouble(), ((m['w'] as num?) ?? 30).toDouble()) : null;
}

/// A picture or GIF the person added to the live (kept on this phone, so it works offline).
class LiveMedia {
  LiveMedia({
    required this.id,
    required this.path,
    required this.gif,
    required this.iw,
    required this.ih,
    this.name = '',
    this.show = true,
    this.locked = false,
    this.fit = 'free',
    this.land,
    this.port,
  });
  final String id;
  final String path;
  final bool gif;
  final int iw, ih;
  String name;
  bool show;
  bool locked;

  /// free: placed and sized by hand; full: fills the frame (proportions kept, edges may be cut);
  /// inside: as large as fits inside the frame.
  String fit;
  MediaPlace? land, port;

  Map<String, dynamic> toJson() => {
    'id': id,
    'path': path,
    'gif': gif,
    'iw': iw,
    'ih': ih,
    'name': name,
    'show': show,
    'locked': locked,
    'fit': fit,
    if (land != null) 'land': land!.toJson(),
    if (port != null) 'port': port!.toJson(),
  };

  static LiveMedia from(Map m) => LiveMedia(
    id: '${m['id']}',
    path: '${m['path']}',
    gif: m['gif'] == true,
    iw: (m['iw'] as num?)?.toInt() ?? 1,
    ih: (m['ih'] as num?)?.toInt() ?? 1,
    name: '${m['name'] ?? ''}',
    show: m['show'] != false,
    locked: m['locked'] == true,
    fit: const ['free', 'full', 'inside'].contains(m['fit']) ? '${m['fit']}' : 'free',
    land: MediaPlace.from(m['land']),
    port: MediaPlace.from(m['port']),
  );

  /// The layer's box in percent of a frame [fw] x [fh]: x, y, w, h.
  ({double x, double y, double w, double h}) box(bool portrait, int fw, int fh) {
    final aspect = ih / iw * fw / fh; // height % per width %
    if (fit == 'full' || fit == 'inside') {
      final sw = fw / iw, sh = fh / ih;
      final s = fit == 'full' ? math.max(sw, sh) : math.min(sw, sh);
      final w = iw * s / fw * 100, h = ih * s / fh * 100;
      return (x: (100 - w) / 2, y: (100 - h) / 2, w: w, h: h);
    }
    final p = (portrait ? port : land) ?? (portrait ? land : port) ?? const MediaPlace(64, 6, 30);
    final w = p.w.clamp(3.0, 300.0);
    return (x: p.x, y: p.y, w: w, h: w * aspect);
  }
}

class LiveMediaStore {
  static const maxPictures = 12;
  static const maxGifBytes = 8 * 1024 * 1024;

  static Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationSupportDirectory()).path}/live_media');
    await d.create(recursive: true);
    return d;
  }

  static Future<List<LiveMedia>> load() async {
    try {
      final f = File('${(await _dir()).path}/index.json');
      if (!f.existsSync()) return [];
      return [for (final m in jsonDecode(await f.readAsString()) as List) LiveMedia.from(m as Map)].where((m) => File(m.path).existsSync()).toList();
    } catch (_) {
      return [];
    }
  }

  static Future<void> save(List<LiveMedia> list) async {
    final f = File('${(await _dir()).path}/index.json');
    await f.writeAsString(jsonEncode([for (final m in list) m.toJson()]), flush: true);
  }

  /// Copies a chosen picture into the app (pictures larger than 1920 are made smaller; GIFs are kept as they are).
  static Future<LiveMedia> add(String path, String name) async {
    final bytes = await File(path).readAsBytes();
    final gif = bytes.length > 6 && String.fromCharCodes(bytes.sublist(0, 3)) == 'GIF';
    if (gif && bytes.length > maxGifBytes) throw Exception('That GIF is larger than 8 MB. Please use a smaller one.');
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = (await codec.getNextFrame()).image;
    var iw = frame.width, ih = frame.height;
    final id = 'm${DateTime.now().millisecondsSinceEpoch}';
    final dir = await _dir();
    late File out;
    if (gif) {
      out = File('${dir.path}/$id.gif');
      await out.writeAsBytes(bytes, flush: true);
    } else {
      final s = math.min(1.0, 1920 / math.max(iw, ih));
      final w = (iw * s).round(), h = (ih * s).round();
      final rec = ui.PictureRecorder();
      paintImage(canvas: Canvas(rec), rect: Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), image: frame, filterQuality: FilterQuality.high);
      final img = await rec.endRecording().toImage(w, h);
      final png = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      img.dispose();
      iw = w;
      ih = h;
      out = File('${dir.path}/$id.png');
      await out.writeAsBytes(png, flush: true);
    }
    frame.dispose();
    // A picture made for the frame's shape fills it; anything else starts small at the top right.
    final r = iw / ih;
    final fit = (r - 16 / 9).abs() < 0.03 || (r - 9 / 16).abs() < 0.02 ? 'full' : 'free';
    return LiveMedia(id: id, path: out.path, gif: gif, iw: iw, ih: ih, name: name, fit: fit);
  }

  static Future<void> remove(LiveMedia m) async {
    try {
      await File(m.path).delete();
    } catch (_) {}
  }
}

/// The settings of the intro, the outro and the imprint's repeating animation (kept on the phone).
class StageSettings {
  bool intro = true;
  bool outro = true;

  /// Their sounds (made for the foundation), mixed into the live and the recording.
  bool introSound = true;
  bool outroSound = true;

  /// 1080p to Facebook instead of 720p (chosen before the live).
  bool fullHd = false;

  /// Minutes between the imprint's animations; 0 = never.
  int imprintEvery = 10;

  static Future<StageSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return StageSettings()
      ..intro = p.getBool('live_intro') ?? true
      ..outro = p.getBool('live_outro') ?? true
      ..introSound = p.getBool('live_intro_sound') ?? true
      ..outroSound = p.getBool('live_outro_sound') ?? true
      ..fullHd = p.getBool('live_full_hd') ?? false
      ..imprintEvery = p.getInt('live_imprint_every') ?? 10;
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('live_intro', intro);
    await p.setBool('live_outro', outro);
    await p.setBool('live_intro_sound', introSound);
    await p.setBool('live_outro_sound', outroSound);
    await p.setBool('live_full_hd', fullHd);
    await p.setInt('live_imprint_every', imprintEvery);
  }
}

/// Everything drawn over the camera, as separate layers the phone animates: the imprint, the
/// pictures and GIFs, the programme tag, the lower third, and the intro and outro. All of it is in
/// the stream and in the recording.
class LiveStage {
  LiveStage(this.engine);
  final LiveEngine engine;

  bool portrait = false;
  int get fw => portrait ? liveHeight : liveWidth;
  int get fh => portrait ? liveWidth : liveHeight;

  LiveOverlay? _o;
  final Map<String, String> _shownKey = {}; // part -> what is drawn now
  final Set<String> _media = {};
  Timer? _loop;
  bool _busyIntro = false;
  Future<void> _chain = Future.value();

  static const _zImprint = 10, _zMedia = 20, _zTag = 70, _zLower = 80, _zIntro = 100;

  /// The camera was (re)opened: nothing is drawn yet; draw [o] and [media] without animation.
  Future<void> attach(bool portrait, LiveOverlay o, List<LiveMedia> media) async {
    this.portrait = portrait;
    _shownKey.clear();
    _media.clear();
    try {
      await engine.overlay(null);
    } catch (_) {}
    await setMedia(media);
    await apply(o, animate: false);
  }

  /// Runs jobs one after another, so quick changes never overlap.
  /// The last error of a layer change (for the emulator check).
  String? lastError;

  Future<void> _serial(Future<void> Function() job) {
    final next = _chain.then((_) => job()).catchError((Object e) {
      debugPrint('LiveStage: $e');
      lastError = '$e';
    });
    _chain = next;
    return next;
  }

  String _keyOf(String part, LiveOverlay o) => switch (part) {
    'imprint' => o.showLogo ? 'imprint:$portrait' : '',
    'lower' => o.showLower && o.name.trim().isNotEmpty ? 'lower:${o.name.trim()}|${o.topic.trim()}|${o.lang}|$portrait' : '',
    'tag' => o.showTag && o.tag.trim().isNotEmpty ? 'tag:${o.tag.trim()}|${o.lang}|$portrait' : '',
    _ => '',
  };

  // ---- the animations' frames and sounds (assets/live, made with tool/anim) ----------------

  static final Map<String, Uint8List> _assets = {};
  static Future<Uint8List> asset(String name) async => _assets[name] ??= (await rootBundle.load('assets/live/$name')).buffer.asUint8List();
  String get _shape => portrait ? 'port' : 'land';

  /// How long a pack of frames plays, in milliseconds (header: AEFS, fps, count, width, height).
  static int seqMs(Uint8List seq) {
    final b = ByteData.sublistView(seq);
    return (b.getInt32(8) * 1000 / b.getInt32(4)).round();
  }

  double _px(double v, int of) => v / of * 100;

  /// Shows what changed: a part turned on animates in, one turned off goes out, and new words swap.
  Future<void> apply(LiveOverlay o, {bool animate = true}) => _serial(() async {
    _o = o;
    for (final part in const ['imprint', 'tag', 'lower']) {
      final want = _keyOf(part, o);
      final now = _shownKey[part] ?? '';
      if (want == now) continue;
      if (now.isNotEmpty) await _out(part, animate: animate && want.isEmpty);
      if (want.isEmpty) {
        _shownKey.remove(part);
        continue;
      }
      await _in(part, o, animate: animate);
      _shownKey[part] = want;
    }
  });

  Future<void> _in(String part, LiveOverlay o, {required bool animate}) async {
    switch (part) {
      case 'imprint':
        final png = await OverlayPainter.renderPart('imprint', o, width: fw, height: fh);
        if (!animate) {
          await engine.layer('imprint', png: png, x: 0, y: 0, w: 100, h: 100, alpha: 1, z: _zImprint);
          return;
        }
        await _imprintSeq('imprint_in', png);
      case 'tag':
        final pieces = await OverlayPainter.tagPieces(o, fw, fh);
        for (final e in pieces.entries) {
          final r = e.value.r;
          final x = _px(r.left, fw), y = _px(r.top, fh), w = _px(r.width, fw), h = _px(r.height, fh);
          final z = _zTag + (e.key == 'tag_label' ? 1 : 0);
          if (!animate) {
            await engine.layer(e.key, png: e.value.png, x: x, y: y, w: w, h: h, alpha: 1, z: z);
          } else if (e.key == 'tag_label') {
            // The label drops in from above and settles.
            await engine.layer(e.key, png: e.value.png, x: x, y: -h - 2, w: w, h: h, alpha: 1, z: z);
            unawaited(engine.layerAnim(e.key, y: y, ms: 550, ease: 'back'));
          } else {
            // The white strip slides out from under it.
            await engine.layer(e.key, png: e.value.png, x: x, y: y - h * 0.9, w: w, h: h, alpha: 0, z: z);
            unawaited(Future<void>.delayed(const Duration(milliseconds: 300), () => engine.layerAnim(e.key, y: y, alpha: 1, ms: 450)));
          }
        }
      default: // lower
        final rtl = o.lang == 'ar';
        final pieces = await OverlayPainter.lowerPieces(o, fw, fh);
        final m = OverlayPainter.medalRect(o, fw, fh);
        final mx = _px(m.left, fw), my = _px(m.top, fh), mw = _px(m.width, fw), mh = _px(m.height, fh);
        const zs = {'lower_white': 0, 'lower_orange': 1, 'lower_name': 2, 'lower_topic': 3};
        if (!animate) {
          for (final e in pieces.entries) {
            final r = e.value.r;
            await engine.layer(e.key, png: e.value.png, x: _px(r.left, fw), y: _px(r.top, fh), w: _px(r.width, fw), h: _px(r.height, fh), alpha: 1, z: _zLower + zs[e.key]!);
          }
          await engine.layer('lower_medal', png: await asset('medal.png'), x: mx, y: my, w: mw, h: mh, alpha: 1, z: _zLower + 5);
          return;
        }
        // The medallion pops in turning and its lion draws itself (frames); the bars open from it;
        // the words wipe in, in reading order.
        await engine.layer('lower_medal', seq: await asset('medal.aefs'), seqEnd: 'hold', x: mx, y: my, w: mw, h: mh, alpha: 1, z: _zLower + 5);
        final closed = rtl ? (clipL: 100.0, clipR: 100.0) : (clipL: 0.0, clipR: 0.0);
        for (final e in pieces.entries) {
          final r = e.value.r;
          final y = _px(r.top, fh);
          final slide = e.key == 'lower_white' ? _px(OverlayPainter.lowerTopicHeight(o, fw, fh) * 0.9, fh) : 0.0;
          await engine.layer(
            e.key,
            png: e.value.png,
            x: _px(r.left, fw),
            y: y - slide,
            w: _px(r.width, fw),
            h: _px(r.height, fh),
            alpha: 1,
            z: _zLower + zs[e.key]!,
            clipL: closed.clipL,
            clipR: closed.clipR,
          );
        }
        Future<void> open(String id, int at, int ms, {double? y, String ease = 'out'}) =>
            Future<void>.delayed(Duration(milliseconds: at), () => engine.layerAnim(id, clipL: 0, clipR: 100, y: y, ms: ms, ease: ease));
        unawaited(open('lower_orange', 250, 700));
        final white = pieces['lower_white']!.r;
        unawaited(open('lower_white', 400, 700, y: _px(white.top, fh)));
        unawaited(open('lower_name', 650, 650));
        if (pieces.containsKey('lower_topic')) unawaited(open('lower_topic', 850, 750));
    }
  }

  /// Takes a part away: animated (the lower third closes towards its medallion) or at once.
  Future<void> _out(String part, {required bool animate}) async {
    final ids = switch (part) {
      'imprint' => const ['imprint'],
      'tag' => const ['tag_label', 'tag_strip'],
      _ => const ['lower_topic', 'lower_name', 'lower_white', 'lower_orange', 'lower_medal'],
    };
    if (!animate) {
      for (final id in ids) {
        await engine.layerRemove(id);
      }
      return;
    }
    switch (part) {
      case 'imprint':
        await engine.layer('imprint', seq: await asset('imprint_out_$_shape.aefs'), seqEnd: 'remove', x: 0, y: 0, w: 100, h: 100, alpha: 1, z: _zImprint);
      case 'tag':
        await engine.layerAnim('tag_label', y: -12, alpha: 0, ms: 380, ease: 'in', remove: true);
        await engine.layerAnim('tag_strip', alpha: 0, ms: 300, ease: 'in', remove: true);
      default:
        final rtl = _o?.lang == 'ar';
        final shut = rtl ? (clipL: 100.0, clipR: 100.0) : (clipL: 0.0, clipR: 0.0);
        for (final id in const ['lower_topic', 'lower_name']) {
          await engine.layerAnim(id, alpha: 0, ms: 220, ease: 'in', remove: true);
        }
        await engine.layerAnim('lower_white', clipL: shut.clipL, clipR: shut.clipR, ms: 380, ease: 'in', remove: true);
        await engine.layerAnim('lower_orange', clipL: shut.clipL, clipR: shut.clipR, ms: 420, ease: 'in', remove: true);
        await Future<void>.delayed(const Duration(milliseconds: 250));
        await engine.layerAnim('lower_medal', alpha: 0, ms: 300, ease: 'in', remove: true);
        await Future<void>.delayed(const Duration(milliseconds: 300));
    }
  }

  /// Plays one of the imprint's animations, then puts the still imprint back (sharper than a frame).
  Future<void> _imprintSeq(String name, Uint8List still) async {
    final seq = await asset('${name}_$_shape.aefs');
    await engine.layer('imprint', seq: seq, seqEnd: 'hold', x: 0, y: 0, w: 100, h: 100, alpha: 1, z: _zImprint);
    final key = _shownKey['imprint'];
    unawaited(
      Future<void>.delayed(Duration(milliseconds: seqMs(seq) + 150), () async {
        if (_shownKey['imprint'] != key && key != null) return;
        if ((_shownKey['imprint'] ?? '').isEmpty && name != 'imprint_in') return;
        try {
          await engine.layer('imprint', png: still);
        } catch (_) {}
      }),
    );
  }

  // ---- pictures and GIFs ----------------------------------------------------------------

  /// Draws the pictures as they are listed (later ones on top); hidden ones fade out.
  Future<void> setMedia(List<LiveMedia> list, {bool animate = true}) => _serial(() async {
    final keep = <String>{};
    for (var i = 0; i < list.length; i++) {
      final m = list[i];
      final id = 'media_${m.id}';
      if (!m.show) continue;
      keep.add(id);
      final b = m.box(portrait, fw, fh);
      if (!_media.contains(id)) {
        final bytes = await File(m.path).readAsBytes();
        await engine.layer(id, png: m.gif ? null : bytes, gif: m.gif ? bytes : null, x: b.x, y: b.y, w: b.w, h: b.h, alpha: animate ? 0 : 1, z: _zMedia + i);
        if (animate) await engine.layerAnim(id, alpha: 1, ms: 500);
        _media.add(id);
      } else {
        await engine.layer(id, x: b.x, y: b.y, w: b.w, h: b.h, z: _zMedia + i);
      }
    }
    for (final id in _media.where((id) => !keep.contains(id)).toList()) {
      _media.remove(id);
      if (animate) {
        await engine.layerAnim(id, alpha: 0, ms: 350, ease: 'in', remove: true);
      } else {
        await engine.layerRemove(id);
      }
    }
  });

  /// While a picture is dragged or pinched: move it straight away (no animation, not queued).
  Future<void> place(LiveMedia m) async {
    final b = m.box(portrait, fw, fh);
    try {
      await engine.layer('media_${m.id}', x: b.x, y: b.y, w: b.w, h: b.h);
    } catch (_) {}
  }

  // ---- the imprint's repeating animation -------------------------------------------------

  void startLoop(int minutes) {
    _loop?.cancel();
    if (minutes <= 0) return;
    _loop = Timer.periodic(Duration(minutes: minutes), (_) => playImprintLoop());
  }

  void stopLoop() => _loop?.cancel();

  /// Each stroke of the lion is wiped and drawn again by a gold pen, the corner bands breathe and
  /// the name is traced again (about three seconds).
  Future<void> playImprintLoop() => _serial(() async {
    final o = _o;
    if ((_shownKey['imprint'] ?? '').isEmpty || _busyIntro || o == null) return;
    await _imprintSeq('imprint_loop', await OverlayPainter.renderPart('imprint', o, width: fw, height: fh));
    await Future<void>.delayed(const Duration(milliseconds: 3300));
  });

  // ---- intro and outro -----------------------------------------------------------------

  /// About six seconds at the start of the live and the recording: white with soft gold, the logo
  /// draws itself, then it turns see-through and melts into the camera; the imprint comes in.
  Future<void> intro({bool sound = true}) => _serial(() async {
    _busyIntro = true;
    try {
      final seq = await asset('intro_$_shape.aefs');
      if (sound) unawaited(engine.sound(await asset('intro.pcm')));
      final hadImprint = (_shownKey['imprint'] ?? '').isNotEmpty;
      await engine.layer('intro', seq: seq, seqEnd: 'hold', x: 0, y: 0, w: 100, h: 100, alpha: 1, z: _zIntro);
      if (hadImprint) await engine.layer('imprint', alpha: 0);
      await Future<void>.delayed(const Duration(milliseconds: 4400));
      await engine.layerAnim('intro', alpha: 0.78, ms: 800, ease: 'inOut');
      await Future<void>.delayed(const Duration(milliseconds: 800));
      await engine.layerAnim('intro', alpha: 0, ms: 1100, ease: 'inOut', remove: true);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      final o = _o;
      if (hadImprint && o != null && (_shownKey['imprint'] ?? '').isNotEmpty) {
        await _imprintSeq('imprint_in', await OverlayPainter.renderPart('imprint', o, width: fw, height: fh));
      }
      await Future<void>.delayed(const Duration(milliseconds: 700));
    } finally {
      _busyIntro = false;
    }
  });

  /// About six seconds at the end, before the live stops: it comes in see-through over the camera,
  /// the logo draws itself with the website and the social pages below. The live stops on it.
  Future<void> outro({bool sound = true}) => _serial(() async {
    _busyIntro = true;
    try {
      final seq = await asset('outro_$_shape.aefs');
      if (sound) unawaited(engine.sound(await asset('outro.pcm')));
      await engine.layer('outro', seq: seq, seqEnd: 'hold', x: 0, y: 0, w: 100, h: 100, alpha: 0, z: _zIntro);
      await engine.layerAnim('outro', alpha: 0.78, ms: 1200, ease: 'inOut');
      if ((_shownKey['imprint'] ?? '').isNotEmpty) unawaited(engine.layerAnim('imprint', alpha: 0, ms: 1000, ease: 'inOut'));
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      await engine.layerAnim('outro', alpha: 1, ms: 700, ease: 'inOut');
      await Future<void>.delayed(Duration(milliseconds: seqMs(seq) - 1200 + 900));
    } finally {
      _busyIntro = false;
    }
  });

  /// Takes the outro's picture away (after the live has stopped, or if it is cancelled).
  Future<void> clearTitles() async {
    unawaited(engine.sound(null));
    for (final id in const ['intro', 'outro']) {
      try {
        await engine.layerRemove(id);
      } catch (_) {}
    }
    if ((_shownKey['imprint'] ?? '').isNotEmpty) {
      try {
        await engine.layer('imprint', alpha: 1);
      } catch (_) {}
    }
  }

  void dispose() => _loop?.cancel();

  LiveOverlay? get shown => _o;
}
