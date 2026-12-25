import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import 'live.dart';

/// A recording made by the app: every live, and every offline recording.
///
/// While it is being recorded it is in the app's own folder (Android/data/…/files/Live). As soon
/// as it ends it is moved into the Gallery (Movies/Al-Asad Live): the app's copy is removed only
/// after the Gallery copy is checked to be whole, so there is always exactly one whole copy and
/// a live does not take twice the space. A small "name.mp4.json" in the app's folder remembers
/// each one, so the Recordings page can still upload it to the website later. The app never
/// deletes a video from the Gallery.
class Recording {
  Recording(this.local, this.meta);

  /// The app's own copy (gone once it is in the Gallery).
  final File local;
  Map<String, dynamic> meta;

  String get title => '${meta['title'] ?? ''}'.trim().isEmpty ? 'Al-Asad Live' : '${meta['title']}'.trim();
  String get lang => '${meta['lang'] ?? 'en'}';
  String get kind => '${meta['kind'] ?? 'live'}'; // live | offline
  bool get test => meta['test'] == true;
  bool get portrait => meta['portrait'] == true;
  int get height => (meta['height'] as num?)?.toInt() ?? 0;
  int get lengthMs => (meta['lengthMs'] as num?)?.toInt() ?? 0;
  String get gallery => '${meta['gallery'] ?? ''}';
  String get galleryUri => '${meta['galleryUri'] ?? ''}';
  String get galleryPath => '${meta['galleryPath'] ?? ''}';
  bool get inGallery => gallery.isNotEmpty;
  bool get onWebsite => meta['website'] == true;

  /// The foundation's imprint was shown at some moment of the recording, so it is in the video.
  /// Recordings from before this was noted had the imprint on by default, so they count as having it.
  bool get imprinted => meta['imprint'] != false;

  /// The name in the Gallery. One that carries the imprint ends in " (AEF imprint)", which the
  /// website reads to know it should not add it again.
  String get galleryName => imprinted ? '$title (AEF imprint)' : title;
  String get name => local.path.split('/').last;
  DateTime get at => DateTime.fromMillisecondsSinceEpoch((meta['at'] as num?)?.toInt() ?? 0);

  /// Where the video is now: the app's copy, or the Gallery file.
  File get file => local.existsSync() ? local : File(galleryPath.isEmpty ? local.path : galleryPath);
  int get bytes => local.existsSync() ? local.lengthSync() : ((meta['bytes'] as num?)?.toInt() ?? 0);

  File get _side => File('${local.path}.json');

  Future<void> update(Map<String, dynamic> patch) async {
    meta = {...meta, ...patch};
    try {
      await _side.writeAsString(jsonEncode(meta), flush: true);
    } catch (_) {}
  }
}

class Recordings {
  static final _engine = LiveEngine();
  static final Map<String, Future<String>> _moving = {};

  /// The file being recorded right now (never moved while it grows).
  static String? active;

  static bool moving(String path) => _moving.containsKey(path);

  /// A new recording's path, with what it is written beside it straight away (so even a
  /// recording cut short by a crash shows up with its title).
  static Future<Recording> create({required String title, required String lang, required String kind, bool test = false}) async {
    final dir = await LiveEngine.recordDir();
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    final base = '${kind == 'offline' ? 'rec' : 'live'}_${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}';
    var f = File('${dir.path}/$base.mp4');
    for (var n = 2; f.existsSync() || File('${f.path}.json').existsSync(); n++) {
      f = File('${dir.path}/${base}_$n.mp4');
    }
    final r = Recording(f, {});
    await r.update({'title': title, 'lang': lang, 'kind': kind, 'test': test, 'imprint': false, 'at': t.millisecondsSinceEpoch});
    return r;
  }

  static Future<Recording> of(String path) async {
    final side = File('$path.json');
    Map<String, dynamic> meta = {};
    try {
      if (side.existsSync()) meta = (jsonDecode(await side.readAsString()) as Map).cast<String, dynamic>();
    } catch (_) {}
    final f = File(path);
    if (meta['at'] == null && f.existsSync()) meta['at'] = f.lastModifiedSync().millisecondsSinceEpoch;
    return Recording(f, meta);
  }

  /// Every recording the app knows, newest first: those still in its folder (also files from
  /// before this list existed), and those moved to the Gallery that are still there.
  static Future<List<Recording>> list() async {
    final dir = await LiveEngine.recordDir();
    final paths = <String>{};
    for (final e in dir.listSync()) {
      if (e is! File) continue;
      final p = e.path;
      if (p.toLowerCase().endsWith('.mp4') && e.lengthSync() > 0) paths.add(p);
      if (p.toLowerCase().endsWith('.mp4.json')) paths.add(p.substring(0, p.length - 5));
    }
    final out = <Recording>[];
    for (final p in paths) {
      final r = await of(p);
      if (r.local.existsSync()) {
        if (r.local.lengthSync() > 0) out.add(r);
      } else if (r.galleryUri.isNotEmpty) {
        try {
          final size = await _engine.gallerySize(r.galleryUri);
          if (size > 0) out.add(r);
        } catch (_) {}
      }
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  /// Moves a recording into the Gallery once (safe to call twice).
  static Future<String> toGallery(Recording r) {
    if (r.inGallery && !r.local.existsSync()) return Future.value(r.gallery);
    final path = r.local.path;
    final running = _moving[path];
    if (running != null) return running;
    final job = () async {
      try {
        final m = await _engine.toGallery(path, r.galleryName);
        await r.update({'gallery': '${m['where'] ?? 'Gallery'}', 'galleryUri': '${m['uri'] ?? ''}', 'galleryPath': '${m['path'] ?? ''}', 'bytes': (m['bytes'] as num?)?.toInt() ?? r.bytes});
        return r.gallery;
      } finally {
        _moving.remove(path);
      }
    }();
    _moving[path] = job;
    return job;
  }

  /// Puts every finished recording that is still only in the app's folder into the Gallery.
  /// Runs when the app opens, so a recording left behind by a crash is still saved.
  static Future<void> backupAll() async {
    try {
      for (final r in await list()) {
        if (!r.local.existsSync() || r.local.path == active || moving(r.local.path)) continue;
        try {
          await toGallery(r);
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// A file the uploader can read: the video where it is, or (on phones that do not let the app
  /// read the Gallery file directly) a copy in the app's cache, removed at the next upload.
  static Future<File> readable(Recording r) async {
    final f = r.file;
    try {
      final raf = await f.open();
      await raf.close();
      return f;
    } catch (_) {}
    if (r.galleryUri.isEmpty) throw Exception('The recording is no longer on this phone.');
    final dir = Directory('${(await getTemporaryDirectory()).path}/recording_upload');
    if (dir.existsSync()) dir.deleteSync(recursive: true);
    dir.createSync(recursive: true);
    final out = File('${dir.path}/${r.name}');
    await _engine.galleryCopy(r.galleryUri, out.path);
    return out;
  }

  /// Forgets a recording in the app. Its Gallery copy stays (delete it in the Gallery).
  static Future<void> forget(Recording r) async {
    try {
      if (r.inGallery && r.local.existsSync()) await r.local.delete();
    } catch (_) {}
    try {
      await File('${r.local.path}.json').delete();
    } catch (_) {}
  }
}
