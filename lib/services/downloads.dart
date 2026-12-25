import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../data/firestore_rest.dart';
import '../data/models.dart';
import '../data/video_file.dart';
import 'offline/web_offline.dart';

enum DownloadState { none, queued, running, done, failed }

/// What kind of file a download is. Audio and podcast audio play in the
/// player; eBooks open in the reader.
enum SavedKind { audio, podcast, ebook, video }

class SavedItem {
  SavedItem({required this.kind, required this.id, required this.title, required this.data, required this.fileName, required this.bytes, required this.savedAt});

  final SavedKind kind;
  final String id;
  final String title;
  final Map<String, dynamic> data;
  final String fileName;
  final int bytes;
  final DateTime savedAt;

  bool get isAudio => kind == SavedKind.audio || kind == SavedKind.podcast;
  AudioItem get audio => AudioItem.fromMap(data);

  Map<String, dynamic> toJson() => {'kind': kind.name, 'id': id, 'title': title, 'data': data, 'fileName': fileName, 'bytes': bytes, 'savedAt': savedAt.toIso8601String()};

  factory SavedItem.fromJson(Map<String, dynamic> j) {
    // Version 1 of the app stored only audios as {audio, fileName, bytes, savedAt}.
    final legacy = j['audio'] is Map;
    final data = Map<String, dynamic>.from((legacy ? j['audio'] : j['data']) as Map);
    return SavedItem(
      kind: legacy ? SavedKind.audio : SavedKind.values.byName('${j['kind']}'),
      id: legacy ? '${data['id']}' : '${j['id']}',
      title: legacy ? '${data['title']}' : '${j['title']}',
      data: data,
      fileName: '${j['fileName']}',
      bytes: (j['bytes'] as num?)?.toInt() ?? 0,
      savedAt: DateTime.tryParse('${j['savedAt']}') ?? DateTime.now(),
    );
  }
}

/// Saves audios, podcast audio and eBooks inside the app's private storage so
/// they open with no internet. Downloads continue in the background.
class Downloads extends ChangeNotifier {
  Downloads(this._api);

  static const _dir = 'audios';
  static const _wifiKey = 'wifiOnly';
  static const _webIndexKey = 'web_downloads';
  final FirestoreRest _api;
  late final _downloader = FileDownloader(); // Android only (created on first use)

  final Map<String, SavedItem> _saved = {};
  final Map<String, double> _progress = {};
  final Set<String> _failed = {};
  bool wifiOnly = false;
  late String _root;

  List<SavedItem> get saved => _saved.values.toList()..sort((a, b) => b.savedAt.compareTo(a.savedAt));
  List<SavedItem> savedOf(SavedKind kind) => saved.where((s) => s.kind == kind).toList();
  int get totalBytes => _saved.values.fold(0, (s, x) => s + x.bytes);
  int get activeCount => _progress.length;

  static String key(SavedKind kind, String id) => kind == SavedKind.audio ? id : '${kind.name}_$id';

  DownloadState stateOf(String key) {
    if (_saved.containsKey(key)) return DownloadState.done;
    final p = _progress[key];
    if (p != null) return p <= 0 ? DownloadState.queued : DownloadState.running;
    if (_failed.contains(key)) return DownloadState.failed;
    return DownloadState.none;
  }

  double progressOf(String key) => (_progress[key] ?? 0).clamp(0, 1).toDouble();

  /// Path of the saved copy, or null if it is not on the phone.
  String? localPath(String key) {
    if (kIsWeb) return _saved.containsKey(key) ? WebOffline.urlFor(key) : null;
    final s = _saved[key];
    if (s == null) return null;
    final path = '$_root/$_dir/${s.fileName}';
    return File(path).existsSync() ? path : null;
  }

  Future<File> _indexFile() async => File('$_root/downloads.json');

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    wifiOnly = prefs.getBool(_wifiKey) ?? false;
    if (kIsWeb) {
      // iPhone (web) build: the list lives in browser storage, the files in Cache storage.
      try {
        final data = jsonDecode(prefs.getString(_webIndexKey) ?? '{}') as Map<String, dynamic>;
        for (final e in data.entries) {
          _saved[e.key] = SavedItem.fromJson(Map<String, dynamic>.from(e.value as Map));
        }
      } catch (_) {}
      notifyListeners();
      return;
    }
    _root = (await getApplicationDocumentsDirectory()).path;

    try {
      final f = await _indexFile();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        for (final e in data.entries) {
          final s = SavedItem.fromJson(Map<String, dynamic>.from(e.value as Map));
          if (File('$_root/$_dir/${s.fileName}').existsSync()) _saved[e.key] = s;
        }
      }
    } catch (_) {}

    _downloader.configureNotification(
      running: const TaskNotification('Saving for offline · {progress}', '{displayName}'),
      complete: const TaskNotification('Ready to play offline', '{displayName}'),
      error: const TaskNotification('Could not save', '{displayName}. Tap Downloads in the app to try again.'),
      paused: const TaskNotification('Paused · {progress}', '{displayName}'),
      progressBar: true,
    );
    _downloader.updates.listen(_onUpdate);
    await _downloader.start(autoCleanDatabase: true);

    for (final r in await _downloader.database.allRecords()) {
      final id = r.task.taskId;
      if (r.status == TaskStatus.complete && !_saved.containsKey(id)) {
        await _finish(r.task);
      } else if (r.status == TaskStatus.running || r.status == TaskStatus.enqueued || r.status == TaskStatus.waitingToRetry) {
        _progress[id] = r.progress < 0 ? 0 : r.progress;
      }
    }
    notifyListeners();
  }

  Future<void> setWifiOnly(bool value) async {
    wifiOnly = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_wifiKey, value);
    notifyListeners();
  }

  Future<void> download(AudioItem audio) =>
      _start(kind: audio.source == 'podcasts' ? SavedKind.podcast : SavedKind.audio, id: audio.id, title: audio.title, url: audio.audioUrl, ext: audio.extension, data: audio.toJson());

  Future<void> downloadEbook(Map<String, dynamic> book) => _start(
    kind: SavedKind.ebook,
    id: '${book['id']}',
    title: '${book['title'] ?? 'eBook'}',
    url: '${book['fileUrl'] ?? ''}',
    ext: 'pdf',
    data: {
      for (final e in book.entries)
        if (e.value is String || e.value is num || e.value is bool) e.key: e.value,
    },
  );

  /// Saves an uploaded video (videos or podcasts) for offline watching.
  Future<void> downloadVideo(String collection, Map<String, dynamic> item, {String? thumbnail}) => _start(
    kind: SavedKind.video,
    id: '${item['id']}',
    title: '${item['title'] ?? 'Video'}',
    url: videoFileUrl(collection, '${item['id']}', download: true),
    ext: 'mp4',
    data: {
      'id': '${item['id']}',
      'title': '${item['title'] ?? ''}',
      'collection': collection,
      'thumbnail': thumbnail ?? '',
      'category': '${item['category'] ?? ''}',
      'series': '${item[collection == 'podcasts' ? 'show' : 'playlist'] ?? ''}',
    },
  );

  Future<void> _start({required SavedKind kind, required String id, required String title, required String url, required String ext, required Map<String, dynamic> data}) async {
    final k = key(kind, id);
    if (url.isEmpty || _saved.containsKey(k) || _progress.containsKey(k)) return;
    _failed.remove(k);
    _progress[k] = 0;
    notifyListeners();
    if (kIsWeb) return _startWeb(k, kind, id, title, url, ext, data);
    final task = DownloadTask(
      taskId: k,
      url: url,
      filename: '$k.$ext',
      directory: _dir,
      baseDirectory: BaseDirectory.applicationDocuments,
      displayName: title,
      metaData: jsonEncode({'kind': kind.name, 'id': id, 'title': title, 'data': data}),
      updates: Updates.statusAndProgress,
      requiresWiFi: wifiOnly,
      retries: 3,
      allowPause: true,
    );
    final ok = await _downloader.enqueue(task);
    if (!ok) {
      _progress.remove(k);
      _failed.add(k);
      notifyListeners();
    }
  }

  /// The iPhone (web) build: downloads in the page (it pauses if the app is closed).
  Future<void> _startWeb(String k, SavedKind kind, String id, String title, String url, String ext, Map<String, dynamic> data) async {
    await WebOffline.persist();
    try {
      final type = switch (ext) { 'pdf' => 'application/pdf', 'mp4' => 'video/mp4', 'm4a' => 'audio/mp4', _ => 'audio/mpeg' };
      var last = 0.0;
      final bytes = await WebOffline.save(k, url, type, (p) {
        if (p - last < 0.02) return; // fewer screen updates
        last = p;
        _progress[k] = p;
        notifyListeners();
      });
      _progress.remove(k);
      _saved[k] = SavedItem(kind: kind, id: id, title: title, data: data, fileName: '$k.$ext', bytes: bytes, savedAt: DateTime.now());
      await _writeIndex();
      if (kind == SavedKind.audio || kind == SavedKind.ebook) _api.increment(kind == SavedKind.audio ? 'audios' : 'ebooks', id, 'downloads');
    } catch (_) {
      _progress.remove(k);
      _failed.add(k);
    }
    notifyListeners();
  }

  Future<void> downloadAll(Iterable<AudioItem> items) async {
    for (final a in items) {
      await download(a);
    }
  }

  Future<void> cancel(String key) async {
    if (!kIsWeb) await _downloader.cancelTaskWithId(key);
    _progress.remove(key);
    notifyListeners();
  }

  Future<void> remove(String key) async {
    final s = _saved.remove(key);
    if (s != null) {
      if (kIsWeb) {
        await WebOffline.delete(key);
      } else {
        final f = File('$_root/$_dir/${s.fileName}');
        if (await f.exists()) await f.delete();
      }
      await _writeIndex();
    }
    notifyListeners();
  }

  Future<void> removeAll() async {
    for (final k in _saved.keys.toList()) {
      await remove(k);
    }
  }

  Future<void> _onUpdate(TaskUpdate update) async {
    final id = update.task.taskId;
    switch (update) {
      case TaskProgressUpdate():
        if (update.progress >= 0) _progress[id] = update.progress;
        notifyListeners();
      case TaskStatusUpdate():
        switch (update.status) {
          case TaskStatus.complete:
            await _finish(update.task);
          case TaskStatus.failed:
          case TaskStatus.notFound:
            _progress.remove(id);
            _failed.add(id);
          case TaskStatus.canceled:
            _progress.remove(id);
          default:
            break;
        }
        notifyListeners();
    }
  }

  Future<void> _finish(Task task) async {
    final k = task.taskId;
    _progress.remove(k);
    try {
      final meta = Map<String, dynamic>.from(jsonDecode(task.metaData) as Map);
      final SavedKind kind;
      final Map<String, dynamic> data;
      if (meta.containsKey('kind')) {
        kind = SavedKind.values.byName('${meta['kind']}');
        data = Map<String, dynamic>.from(meta['data'] as Map);
      } else {
        kind = SavedKind.audio; // downloads started by version 1
        data = meta;
      }
      final file = File('$_root/$_dir/${task.filename}');
      if (!await file.exists()) return;
      _saved[k] = SavedItem(kind: kind, id: '${data['id']}', title: '${data['title'] ?? ''}', data: data, fileName: task.filename, bytes: await file.length(), savedAt: DateTime.now());
      await _writeIndex();
      final col = switch (kind) {
        SavedKind.audio => 'audios',
        SavedKind.podcast => 'podcasts',
        SavedKind.ebook => 'ebooks',
        SavedKind.video => '${data['collection'] ?? 'videos'}',
      };
      if (kind == SavedKind.audio || kind == SavedKind.ebook) _api.increment(col, '${data['id']}', 'downloads');
    } catch (_) {
      _failed.add(k);
    }
    notifyListeners();
  }

  Future<void> _writeIndex() async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_webIndexKey, jsonEncode({for (final e in _saved.entries) e.key: e.value.toJson()}));
      return;
    }
    final f = await _indexFile();
    await f.writeAsString(jsonEncode({for (final e in _saved.entries) e.key: e.value.toJson()}));
  }
}
