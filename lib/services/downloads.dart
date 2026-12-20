import 'dart:convert';
import 'dart:io';

import 'package:background_downloader/background_downloader.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/firestore_rest.dart';
import '../data/models.dart';

enum DownloadState { none, queued, running, done, failed }

class SavedAudio {
  SavedAudio({required this.audio, required this.fileName, required this.bytes, required this.savedAt});
  final AudioItem audio;
  final String fileName;
  final int bytes;
  final DateTime savedAt;

  Map<String, dynamic> toJson() => {
        'audio': audio.toJson(),
        'fileName': fileName,
        'bytes': bytes,
        'savedAt': savedAt.toIso8601String(),
      };

  factory SavedAudio.fromJson(Map<String, dynamic> j) => SavedAudio(
        audio: AudioItem.fromMap(Map<String, dynamic>.from(j['audio'] as Map)),
        fileName: '${j['fileName']}',
        bytes: (j['bytes'] as num?)?.toInt() ?? 0,
        savedAt: DateTime.tryParse('${j['savedAt']}') ?? DateTime.now(),
      );
}

/// Saves audios inside the app's private storage so they play with no
/// internet. Downloads keep going in the background (Android WorkManager).
class Downloads extends ChangeNotifier {
  Downloads(this._api);

  static const _dir = 'audios';
  static const _wifiKey = 'wifiOnly';
  final FirestoreRest _api;
  final _downloader = FileDownloader();

  final Map<String, SavedAudio> _saved = {};
  final Map<String, double> _progress = {};
  final Set<String> _failed = {};
  bool wifiOnly = false;
  late String _root;

  List<SavedAudio> get saved => _saved.values.toList()..sort((a, b) => b.savedAt.compareTo(a.savedAt));
  int get totalBytes => _saved.values.fold(0, (s, x) => s + x.bytes);
  int get activeCount => _progress.length;

  DownloadState stateOf(String id) {
    if (_saved.containsKey(id)) return DownloadState.done;
    final p = _progress[id];
    if (p != null) return p <= 0 ? DownloadState.queued : DownloadState.running;
    if (_failed.contains(id)) return DownloadState.failed;
    return DownloadState.none;
  }

  double progressOf(String id) => (_progress[id] ?? 0).clamp(0, 1).toDouble();

  /// Path of the saved copy, or null if this audio is not on the phone.
  String? localPath(String id) {
    final s = _saved[id];
    if (s == null) return null;
    final path = '$_root/$_dir/${s.fileName}';
    return File(path).existsSync() ? path : null;
  }

  Future<File> _indexFile() async => File('$_root/downloads.json');

  Future<void> init() async {
    _root = (await getApplicationDocumentsDirectory()).path;
    final prefs = await SharedPreferences.getInstance();
    wifiOnly = prefs.getBool(_wifiKey) ?? false;

    try {
      final f = await _indexFile();
      if (await f.exists()) {
        final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        for (final e in data.entries) {
          final s = SavedAudio.fromJson(Map<String, dynamic>.from(e.value as Map));
          if (File('$_root/$_dir/${s.fileName}').existsSync()) _saved[e.key] = s;
        }
      }
    } catch (_) {}

    _downloader.configureNotification(
      running: const TaskNotification('Downloading', '{displayName}'),
      complete: const TaskNotification('Saved for offline listening', '{displayName}'),
      error: const TaskNotification('Download failed', '{displayName}'),
      progressBar: true,
    );
    _downloader.updates.listen(_onUpdate);
    await _downloader.start(autoCleanDatabase: true);

    // Pick up downloads that finished or are still running from a previous session.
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

  Future<void> download(AudioItem audio) async {
    if (_saved.containsKey(audio.id) || _progress.containsKey(audio.id)) return;
    _failed.remove(audio.id);
    _progress[audio.id] = 0;
    notifyListeners();
    final task = DownloadTask(
      taskId: audio.id,
      url: audio.audioUrl,
      filename: '${audio.id}.${audio.extension}',
      directory: _dir,
      baseDirectory: BaseDirectory.applicationDocuments,
      displayName: audio.title,
      metaData: jsonEncode(audio.toJson()),
      updates: Updates.statusAndProgress,
      requiresWiFi: wifiOnly,
      retries: 3,
      allowPause: true,
    );
    final ok = await _downloader.enqueue(task);
    if (!ok) {
      _progress.remove(audio.id);
      _failed.add(audio.id);
      notifyListeners();
    }
  }

  Future<void> downloadAll(Iterable<AudioItem> items) async {
    for (final a in items) {
      await download(a);
    }
  }

  Future<void> cancel(String id) async {
    await _downloader.cancelTaskWithId(id);
    _progress.remove(id);
    notifyListeners();
  }

  Future<void> remove(String id) async {
    final s = _saved.remove(id);
    if (s != null) {
      final f = File('$_root/$_dir/${s.fileName}');
      if (await f.exists()) await f.delete();
      await _writeIndex();
    }
    notifyListeners();
  }

  Future<void> removeAll() async {
    for (final id in _saved.keys.toList()) {
      await remove(id);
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
    final id = task.taskId;
    _progress.remove(id);
    try {
      final audio = AudioItem.fromMap(Map<String, dynamic>.from(jsonDecode(task.metaData) as Map));
      final file = File('$_root/$_dir/${task.filename}');
      if (!await file.exists()) return;
      _saved[id] = SavedAudio(audio: audio, fileName: task.filename, bytes: await file.length(), savedAt: DateTime.now());
      await _writeIndex();
      _api.increment('audios', id, 'downloads');
    } catch (_) {
      _failed.add(id);
    }
    notifyListeners();
  }

  Future<void> _writeIndex() async {
    final f = await _indexFile();
    await f.writeAsString(jsonEncode({for (final e in _saved.entries) e.key: e.value.toJson()}));
  }
}
