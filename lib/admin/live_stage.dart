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

  /// Minutes between the imprint's animations; 0 = never.
  int imprintEvery = 10;

  static Future<StageSettings> load() async {
    final p = await SharedPreferences.getInstance();
    return StageSettings()
      ..intro = p.getBool('live_intro') ?? true
      ..outro = p.getBool('live_outro') ?? true
      ..imprintEvery = p.getInt('live_imprint_every') ?? 10;
  }

  Future<void> save() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool('live_intro', intro);
    await p.setBool('live_outro', outro);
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

  int _z(String part) => switch (part) {
    'imprint' => _zImprint,
    'tag' => _zTag,
    _ => _zLower,
  };

  /// Where a part comes in from and goes out to (it rests at 0, 0, 100, 100).
  ({double x, double y, double w, double h}) _away(String part, LiveOverlay o) => switch (part) {
    'imprint' => (x: -3.0, y: -3.0, w: 106.0, h: 106.0),
    'tag' => (x: 0.0, y: -6.0, w: 100.0, h: 100.0),
    _ => (x: o.lang == 'ar' ? 12.0 : -12.0, y: 0.0, w: 100.0, h: 100.0),
  };

  /// Shows what changed: a part turned on slides or fades in, one turned off goes out, and new
  /// words swap with a quick fade.
  Future<void> apply(LiveOverlay o, {bool animate = true}) => _serial(() async {
    _o = o;
    for (final part in const ['imprint', 'tag', 'lower']) {
      final want = _keyOf(part, o);
      final now = _shownKey[part] ?? '';
      if (want == now) continue;
      final a = _away(part, o);
      if (want.isEmpty) {
        _shownKey.remove(part);
        if (animate) {
          await engine.layerAnim(part, x: a.x, y: a.y, w: a.w, h: a.h, alpha: 0, ms: 380, ease: 'in', remove: true);
        } else {
          await engine.layerRemove(part);
        }
        continue;
      }
      final png = await OverlayPainter.renderPart(part, o, width: fw, height: fh);
      if (now.isEmpty) {
        if (animate) {
          await engine.layer(part, png: png, x: a.x, y: a.y, w: a.w, h: a.h, alpha: 0, z: _z(part));
          await engine.layerAnim(part, x: 0, y: 0, w: 100, h: 100, alpha: 1, ms: part == 'imprint' ? 900 : 650, ease: part == 'imprint' ? 'out' : 'back');
        } else {
          await engine.layer(part, png: png, x: 0, y: 0, w: 100, h: 100, alpha: 1, z: _z(part));
        }
      } else if (animate) {
        // New words: fade the old ones out, then the new ones in.
        await engine.layerAnim(part, alpha: 0, ms: 160, ease: 'in');
        await Future<void>.delayed(const Duration(milliseconds: 170));
        await engine.layer(part, png: png, x: 0, y: 0, w: 100, h: 100, alpha: 0, z: _z(part));
        await engine.layerAnim(part, alpha: 1, ms: 260);
      } else {
        await engine.layer(part, png: png, x: 0, y: 0, w: 100, h: 100, alpha: 1, z: _z(part));
      }
      _shownKey[part] = want;
    }
  });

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

  /// The imprint lifts away and settles back (about two seconds).
  Future<void> playImprintLoop() => _serial(() async {
    if ((_shownKey['imprint'] ?? '').isEmpty || _busyIntro) return;
    await engine.layerAnim('imprint', x: -2.5, y: -2.5, w: 105, h: 105, alpha: 0, ms: 650, ease: 'in');
    await Future<void>.delayed(const Duration(milliseconds: 900));
    await engine.layer('imprint', x: 3, y: 3, w: 94, h: 94, alpha: 0);
    await engine.layerAnim('imprint', x: 0, y: 0, w: 100, h: 100, alpha: 1, ms: 1100, ease: 'back');
    await Future<void>.delayed(const Duration(milliseconds: 1100));
  });

  // ---- intro and outro -----------------------------------------------------------------

  /// About five seconds over the start of the live and the recording: the foundation's mark and
  /// the title, then the camera.
  Future<void> intro(String title) => _serial(() => _titles(title: title, outro: false));

  /// About five seconds at the end, before the live stops.
  Future<void> outro() => _serial(() => _titles(title: '', outro: true));

  Future<void> _titles({required String title, required bool outro}) async {
    _busyIntro = true;
    try {
      final art = await IntroPainter.render(fw, fh, title: title, outro: outro);
      const z = _zIntro;
      // 1. A dark, glowing background comes over the camera.
      await engine.layer('intro_bg', png: art.bg, x: 0, y: 0, w: 100, h: 100, alpha: 0, z: z);
      await engine.layerAnim('intro_bg', alpha: 1, ms: outro ? 700 : 350);
      // 2. Light beams sweep across.
      await engine.layer('intro_beam1', png: art.beam, x: -100, y: 0, w: 100, h: 100, alpha: 1, z: z + 1);
      await engine.layer('intro_beam2', png: art.beam2, x: 100, y: 0, w: 100, h: 100, alpha: 1, z: z + 2);
      await engine.layerAnim('intro_beam1', x: 100, ms: 1500, ease: 'inOut', remove: true);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await engine.layerAnim('intro_beam2', x: -100, ms: 1500, ease: 'inOut', remove: true);
      // 3. A ring of light opens behind the mark.
      final rw = 44.0 * (portrait ? 1.6 : 1), rh = rw * fw / fh;
      await engine.layer('intro_ring', png: art.ring, x: (100 - rw * 0.3) / 2, y: (100 - rh * 0.3) / 2, w: rw * 0.3, h: rh * 0.3, alpha: 0, z: z + 3);
      await engine.layerAnim('intro_ring', x: (100 - rw) / 2, y: (100 - rh) / 2, w: rw, h: rh, alpha: 1, ms: 1100, ease: 'out');
      // 4. The foundation's name grows in, then the title rises.
      await engine.layer('intro_mark', png: art.mark, x: 4, y: 4, w: 92, h: 92, alpha: 0, z: z + 4);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await engine.layerAnim('intro_mark', x: 0, y: 0, w: 100, h: 100, alpha: 1, ms: 900, ease: 'back');
      await Future<void>.delayed(const Duration(milliseconds: 650));
      await engine.layer('intro_title', png: art.title, x: 0, y: 5, w: 100, h: 100, alpha: 0, z: z + 5);
      await engine.layerAnim('intro_title', y: 0, alpha: 1, ms: 800, ease: 'out');
      // The ring keeps opening slowly and fades.
      await engine.layerAnim('intro_ring', x: (100 - rw * 1.5) / 2, y: (100 - rh * 1.5) / 2, w: rw * 1.5, h: rh * 1.5, alpha: 0, ms: 2600, ease: 'out', remove: true);
      await Future<void>.delayed(Duration(milliseconds: outro ? 2600 : 2000));
      if (outro) return; // the live stops on this picture
      // 5. Everything lifts away and the camera comes back.
      await engine.layerAnim('intro_title', y: -4, alpha: 0, ms: 500, ease: 'in', remove: true);
      await engine.layerAnim('intro_mark', x: -6, y: -6, w: 112, h: 112, alpha: 0, ms: 650, ease: 'in', remove: true);
      await Future<void>.delayed(const Duration(milliseconds: 250));
      await engine.layerAnim('intro_bg', alpha: 0, ms: 700, ease: 'inOut', remove: true);
      await Future<void>.delayed(const Duration(milliseconds: 700));
    } finally {
      _busyIntro = false;
    }
  }

  /// Takes the outro's picture away (after the live has stopped, or if it is cancelled).
  Future<void> clearTitles() async {
    for (final id in const ['intro_bg', 'intro_beam1', 'intro_beam2', 'intro_ring', 'intro_mark', 'intro_title']) {
      try {
        await engine.layerRemove(id);
      } catch (_) {}
    }
  }

  void dispose() => _loop?.cancel();

  LiveOverlay? get shown => _o;
}

/// The intro and outro artwork, drawn on the phone in the foundation's colours.
class IntroPainter {
  static const _orange = Color(0xFFD17600);
  static const _gold = Color(0xFFF2B33D);
  static const _deep = Color(0xFF1A1108);
  static const _brown = Color(0xFF432E16);

  static Future<Uint8List> _png(void Function(Canvas c) draw, int w, int h) async {
    final rec = ui.PictureRecorder();
    draw(Canvas(rec));
    final img = await rec.endRecording().toImage(w, h);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return data!.buffer.asUint8List();
  }

  static ui.Image? _logo;

  static Future<({Uint8List bg, Uint8List beam, Uint8List beam2, Uint8List ring, Uint8List mark, Uint8List title})> render(int w, int h, {required String title, required bool outro}) async {
    final short = math.min(w, h).toDouble();
    final size = Size(w.toDouble(), h.toDouble());
    final center = size.center(Offset.zero);
    final logo = _logo ??= await (() async {
      final bytes = (await rootBundle.load('assets/images/logo.png')).buffer.asUint8List();
      return (await (await ui.instantiateImageCodec(bytes)).getNextFrame()).image;
    })();

    final bg = await _png(
      (c) {
        c.drawRect(Offset.zero & size, Paint()..color = _deep);
        // A warm glow in the middle.
        c.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.radial(center, math.max(w, h) * 0.62, [_brown.withValues(alpha: 0.95), _deep.withValues(alpha: 0)], [0, 1]));
        c.drawCircle(center, short * 0.34, Paint()..shader = ui.Gradient.radial(center, short * 0.34, [_orange.withValues(alpha: 0.28), _orange.withValues(alpha: 0)]));
        // A fine grid, fading towards the edges.
        final grid = Paint()
          ..color = Colors.white.withValues(alpha: 0.05)
          ..strokeWidth = 1;
        final step = short / 14;
        for (var x = center.dx % step; x < w; x += step) {
          c.drawLine(Offset(x, 0), Offset(x, h.toDouble()), grid);
        }
        for (var y = center.dy % step; y < h; y += step) {
          c.drawLine(Offset(0, y), Offset(w.toDouble(), y), grid);
        }
        c.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.radial(center, math.max(w, h) * 0.75, [_deep.withValues(alpha: 0), _deep.withValues(alpha: 0.9)], [0.45, 1]));
        // Corner brackets.
        final br = Paint()
          ..color = _orange.withValues(alpha: 0.85)
          ..strokeWidth = short * 0.006
          ..style = PaintingStyle.stroke;
        final m = short * 0.06, l = short * 0.08;
        for (final (sx, sy) in const [(0, 0), (1, 0), (0, 1), (1, 1)]) {
          final ox = sx == 0 ? m : w - m, oy = sy == 0 ? m : h - m;
          final dx = sx == 0 ? l : -l, dy = sy == 0 ? l : -l;
          c.drawPath(
            Path()
              ..moveTo(ox + dx, oy)
              ..lineTo(ox, oy)
              ..lineTo(ox, oy + dy),
            br,
          );
        }
      },
      w,
      h,
    );

    Future<Uint8List> beam(double slope, Color color) => _png(
      (c) {
        // A diagonal light beam across the frame, with a soft glow.
        final p1 = Offset(w * 0.15, h * (0.5 + slope)), p2 = Offset(w * 0.85, h * (0.5 - slope));
        final shader = ui.Gradient.linear(p1, p2, [color.withValues(alpha: 0), color, Colors.white, color, color.withValues(alpha: 0)], [0, 0.35, 0.5, 0.65, 1]);
        c.drawLine(
          p1,
          p2,
          Paint()
            ..shader = shader
            ..strokeWidth = short * 0.05
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, short * 0.03),
        );
        c.drawLine(
          p1,
          p2,
          Paint()
            ..shader = shader
            ..strokeWidth = short * 0.006,
        );
      },
      w,
      h,
    );

    final ringSize = (short * 0.9).round();
    final ring = await _png(
      (c) {
        final o = Offset(ringSize / 2, ringSize / 2);
        final r = ringSize * 0.42;
        c.drawCircle(
          o,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = ringSize * 0.04
            ..color = _orange.withValues(alpha: 0.55)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, ringSize * 0.025),
        );
        c.drawCircle(
          o,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = ringSize * 0.006
            ..color = _gold,
        );
        // Small ticks around the ring.
        final tick = Paint()
          ..color = _gold.withValues(alpha: 0.7)
          ..strokeWidth = ringSize * 0.004;
        for (var i = 0; i < 60; i++) {
          final a = i * math.pi * 2 / 60;
          final len = i % 5 == 0 ? 0.05 : 0.025;
          c.drawLine(o + Offset(math.cos(a), math.sin(a)) * (r * 1.06), o + Offset(math.cos(a), math.sin(a)) * (r * (1.06 + len)), tick);
        }
      },
      ringSize,
      ringSize,
    );

    final mark = await _png(
      (c) {
        // The foundation's logo in white, in the middle.
        final lw = w * (w > h ? 0.5 : 0.82);
        final lh = logo.height * lw / logo.width;
        final rect = Rect.fromCenter(center: center - Offset(0, h * 0.04), width: lw, height: lh);
        c.saveLayer(rect.inflate(4), Paint());
        paintImage(canvas: c, rect: rect, image: logo, filterQuality: FilterQuality.high);
        c.drawRect(
          rect.inflate(4),
          Paint()
            ..color = Colors.white
            ..blendMode = BlendMode.srcIn,
        );
        c.restore();
        // An orange line opening under it.
        final y = rect.bottom + short * 0.045;
        c.drawLine(
          Offset(center.dx - lw * 0.42, y),
          Offset(center.dx + lw * 0.42, y),
          Paint()
            ..shader = ui.Gradient.linear(Offset(center.dx - lw * 0.42, y), Offset(center.dx + lw * 0.42, y), [_orange.withValues(alpha: 0), _gold, _orange.withValues(alpha: 0)], [0, 0.5, 1])
            ..strokeWidth = short * 0.006,
        );
      },
      w,
      h,
    );

    final words = outro ? 'JAZAKUMULLAHU KHAIRAN' : title.trim().toUpperCase();
    final sub = outro ? 'Thank you for watching · alasadfoundation.org' : 'LIVE · ${_today()}';
    final titleArt = await _png(
      (c) {
        final top = center.dy + short * 0.14;
        TextPainter tp(String s, double size, Color color, {double spacing = 0, FontWeight weight = FontWeight.w400}) => TextPainter(
          text: TextSpan(
            text: s,
            style: TextStyle(fontFamily: 'Agency', fontFamilyFallback: const ['Lato', 'Tajawal'], fontSize: size, color: color, letterSpacing: spacing, fontWeight: weight),
          ),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          maxLines: 2,
          ellipsis: '…',
        )..layout(maxWidth: w * 0.84);
        final big = tp(words, short * (outro ? 0.075 : 0.07), Colors.white, spacing: short * 0.004);
        big.paint(c, Offset(center.dx - big.width / 2, top));
        final small = tp(sub, short * 0.034, _gold, spacing: short * 0.006);
        small.paint(c, Offset(center.dx - small.width / 2, top + big.height + short * 0.02));
      },
      w,
      h,
    );

    return (bg: bg, beam: await beam(0.18, _orange), beam2: await beam(-0.22, _gold), ring: ring, mark: mark, title: titleArt);
  }

  static String _today() {
    final t = DateTime.now();
    const months = ['JANUARY', 'FEBRUARY', 'MARCH', 'APRIL', 'MAY', 'JUNE', 'JULY', 'AUGUST', 'SEPTEMBER', 'OCTOBER', 'NOVEMBER', 'DECEMBER'];
    return '${t.day} ${months[t.month - 1]} ${t.year}';
  }
}
