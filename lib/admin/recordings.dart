import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'live.dart';

/// A recording kept by the app in its own folder on the phone (Android/data/…/files/Live).
/// Every live is recorded, and so is every offline recording. The app never deletes one by
/// itself: a person removes it from the list of recordings, and only once it is in the Gallery.
/// A small "name.mp4.json" beside each file says what it is.
class Recording {
  Recording(this.file, this.meta);
  final File file;
  Map<String, dynamic> meta;

  String get title => '${meta['title'] ?? ''}'.trim().isEmpty ? 'Al-Asad Live' : '${meta['title']}'.trim();
  String get lang => '${meta['lang'] ?? 'en'}';
  String get kind => '${meta['kind'] ?? 'live'}'; // live | offline
  bool get test => meta['test'] == true;
  bool get portrait => meta['portrait'] == true;
  int get height => (meta['height'] as num?)?.toInt() ?? 0;
  int get lengthMs => (meta['lengthMs'] as num?)?.toInt() ?? 0;
  String get gallery => '${meta['gallery'] ?? ''}';
  bool get inGallery => gallery.isNotEmpty;
  bool get onWebsite => meta['website'] == true;
  DateTime get at => DateTime.fromMillisecondsSinceEpoch((meta['at'] as num?)?.toInt() ?? file.lastModifiedSync().millisecondsSinceEpoch);
  int get bytes => file.existsSync() ? file.lengthSync() : 0;
  String get name => file.path.split('/').last;

  File get _side => File('${file.path}.json');

  Future<void> update(Map<String, dynamic> patch) async {
    meta = {...meta, ...patch};
    try {
      await _side.writeAsString(jsonEncode(meta), flush: true);
    } catch (_) {}
  }
}

class Recordings {
  static final _engine = LiveEngine();

  /// Copies still running (path -> the copy), so a screen that opens meanwhile sees it.
  static final Map<String, Future<String>> _copying = {};

  static bool copying(String path) => _copying.containsKey(path);

  /// The file being recorded right now (never copied or listed as finished while it grows).
  static String? active;

  /// Puts every finished recording that is not in the Gallery yet into it, one at a time.
  /// Runs when the app opens, so a recording left behind by a crash is still saved.
  static Future<void> backupAll() async {
    try {
      for (final r in await list()) {
        if (r.inGallery || r.file.path == active || copying(r.file.path)) continue;
        try {
          await toGallery(r);
        } catch (_) {}
      }
    } catch (_) {}
  }

  /// A new recording's path, with what it is written beside it straight away (so even a
  /// recording cut short by a crash shows up with its title).
  static Future<Recording> create({required String title, required String lang, required String kind, bool test = false}) async {
    final dir = await LiveEngine.recordDir();
    final t = DateTime.now();
    String two(int n) => n.toString().padLeft(2, '0');
    var base = '${kind == 'offline' ? 'rec' : 'live'}_${t.year}${two(t.month)}${two(t.day)}_${two(t.hour)}${two(t.minute)}${two(t.second)}';
    var f = File('${dir.path}/$base.mp4');
    for (var n = 2; f.existsSync(); n++) {
      f = File('${dir.path}/${base}_$n.mp4');
    }
    final r = Recording(f, {});
    await r.update({'title': title, 'lang': lang, 'kind': kind, 'test': test, 'at': t.millisecondsSinceEpoch});
    return r;
  }

  static Future<Recording> of(String path) async {
    final f = File(path);
    final side = File('$path.json');
    Map<String, dynamic> meta = {};
    try {
      if (side.existsSync()) meta = (jsonDecode(await side.readAsString()) as Map).cast<String, dynamic>();
    } catch (_) {}
    return Recording(f, meta);
  }

  /// Everything in the app's folder, newest first. Files from before this list existed show too.
  static Future<List<Recording>> list() async {
    final dir = await LiveEngine.recordDir();
    final out = <Recording>[];
    for (final e in dir.listSync()) {
      if (e is File && e.path.toLowerCase().endsWith('.mp4') && e.lengthSync() > 0) out.add(await of(e.path));
    }
    out.sort((a, b) => b.at.compareTo(a.at));
    return out;
  }

  /// Copies a recording to the Gallery once; the app keeps its copy. Safe to call twice.
  static Future<String> toGallery(Recording r) {
    if (r.inGallery) return Future.value(r.gallery);
    final path = r.file.path;
    final running = _copying[path];
    if (running != null) return running;
    final job = () async {
      try {
        final where = await _engine.toGallery(path, r.title);
        await r.update({'gallery': where.isEmpty ? 'Gallery' : where});
        return r.gallery;
      } finally {
        _copying.remove(path);
      }
    }();
    _copying[path] = job;
    return job;
  }

  static Future<void> delete(Recording r) async {
    try {
      await r.file.delete();
    } catch (_) {}
    try {
      await File('${r.file.path}.json').delete();
    } catch (_) {}
  }
}
