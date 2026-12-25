import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:audio_service/audio_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/firestore_rest.dart';
import '../data/models.dart';
import 'downloads.dart';

/// One shared player for the whole app, with lock-screen and notification
/// controls. Remembers where you stopped in each audio.
class Player extends ChangeNotifier {
  Player(this._api, this._downloads, [AudioPlayer? player]) : player = player ?? AudioPlayer() {
    _subs.add(this.player.sequenceStateStream.listen((_) => _onTrackChanged()));
    _subs.add(this.player.playerStateStream.listen((_) => notifyListeners()));
    _subs.add(this.player.positionStream.listen(_maybeSavePosition));
  }

  final FirestoreRest _api;
  final Downloads _downloads;
  final AudioPlayer player;
  final _subs = <StreamSubscription<dynamic>>[];
  final _counted = <String>{};
  List<AudioItem> queue = const [];
  DateTime _lastSave = DateTime.fromMillisecondsSinceEpoch(0);
  String? error;

  AudioItem? get current {
    final i = player.currentIndex;
    if (i == null || i < 0 || i >= queue.length) return null;
    return queue[i];
  }

  static String _posKey(String id) => 'pos_$id';

  Future<void> playQueue(List<AudioItem> items, int index) async {
    if (items.isEmpty) return;
    error = null;
    queue = List.of(items);
    final sources = [for (final a in queue) _sourceFor(a)];
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getInt(_posKey(queue[index].id)) ?? 0;
    try {
      await player.setAudioSources(
        sources,
        initialIndex: index,
        initialPosition: Duration(milliseconds: saved),
      );
      notifyListeners();
      unawaited(player.play());
    } catch (e) {
      error = _downloads.localPath(queue[index].saveKey) == null ? 'This audio needs internet. Download it to listen offline.' : 'Could not play this audio.';
      notifyListeners();
    }
  }

  AudioSource _sourceFor(AudioItem a) {
    final tag = MediaItem(
      id: a.id,
      title: a.title,
      artist: a.speaker.isEmpty ? null : a.speaker,
      album: a.series.isEmpty ? 'Al-Asad Education Foundation' : a.series,
      artUri: a.coverUrl == null ? null : Uri.tryParse(a.coverUrl!),
    );
    final local = _downloads.localPath(a.saveKey);
    return local != null ? (kIsWeb ? AudioSource.uri(Uri.parse(local), tag: tag) : AudioSource.file(local, tag: tag)) : AudioSource.uri(Uri.parse(a.audioUrl), tag: tag);
  }

  /// Sleep timer: 0 = off, minutes > 0, or -1 = stop when this lecture ends.
  int sleepMode = 0;
  DateTime? sleepAt;
  Timer? _sleepTimer;
  Timer? _sleepTick;
  String? _sleepTrackId;

  void setSleep(int mode) {
    _sleepTimer?.cancel();
    _sleepTick?.cancel();
    sleepMode = mode;
    sleepAt = mode > 0 ? DateTime.now().add(Duration(minutes: mode)) : null;
    _sleepTrackId = current?.id;
    if (mode > 0) {
      _sleepTimer = Timer(Duration(minutes: mode), _sleepNow);
      _sleepTick = Timer.periodic(const Duration(seconds: 30), (_) => notifyListeners()); // minutes left on the chip
    }
    notifyListeners();
  }

  /// Fades out over a few seconds, then pauses, so the listener isn't woken by a sudden stop.
  Future<void> _sleepNow() async {
    _sleepTimer?.cancel();
    _sleepTick?.cancel();
    sleepMode = 0;
    sleepAt = null;
    notifyListeners();
    final start = player.volume;
    for (var i = 1; i <= 16 && player.playing; i++) {
      await player.setVolume(start * (1 - i / 16));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    await player.pause();
    await player.setVolume(start);
  }

  void _onTrackChanged() {
    final a = current;
    if (sleepMode == -1 && a != null && _sleepTrackId != null && a.id != _sleepTrackId) {
      sleepMode = 0;
      player.pause();
    }
    if (a != null && _counted.add(a.id)) {
      _api.increment(a.source, a.id, 'plays');
    }
    if (a != null) {
      SharedPreferences.getInstance().then((p) => p.setString(lastKey, jsonEncode(a.toJson())));
    }
    notifyListeners();
  }

  static const lastKey = 'last_audio';

  /// The audio played most recently, with how far the listener got (0..1),
  /// for "Continue listening".
  static Future<({AudioItem audio, double progress})?> lastPlayed() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(lastKey);
    if (raw == null) return null;
    try {
      final a = AudioItem.fromMap(Map<String, dynamic>.from(jsonDecode(raw) as Map));
      final pos = prefs.getInt(_posKey(a.id)) ?? 0;
      final dur = prefs.getInt('dur_${a.id}') ?? 0;
      return (audio: a, progress: dur > 0 ? (pos / dur).clamp(0.0, 1.0) : 0.0);
    } catch (_) {
      return null;
    }
  }

  /// Whether [items] is the list the player is working through.
  bool isQueue(List<AudioItem> items) => queue.length == items.length && queue.isNotEmpty && Iterable.generate(queue.length).every((i) => queue[i].id == items[i].id);

  Future<void> next() async {
    if (player.hasNext) await player.seekToNext();
  }

  Future<void> previous() async {
    if (player.position > const Duration(seconds: 5) || !player.hasPrevious) {
      await player.seek(Duration.zero);
    } else {
      await player.seekToPrevious();
    }
  }

  Future<void> _maybeSavePosition(Duration pos) async {
    final now = DateTime.now();
    if (now.difference(_lastSave).inSeconds < 5) return;
    _lastSave = now;
    final a = current;
    if (a == null) return;
    final prefs = await SharedPreferences.getInstance();
    final dur = player.duration;
    // Finished (or nearly): start from the beginning next time.
    if (dur != null) await prefs.setInt('dur_${a.id}', dur.inMilliseconds);
    if (dur != null && dur - pos < const Duration(seconds: 15)) {
      await prefs.remove(_posKey(a.id));
    } else if (pos > const Duration(seconds: 10)) {
      await prefs.setInt(_posKey(a.id), pos.inMilliseconds);
    }
  }

  Future<void> toggle() => player.playing ? player.pause() : player.play();

  Future<void> skip(Duration by) async {
    final dur = player.duration ?? Duration.zero;
    var to = player.position + by;
    if (to < Duration.zero) to = Duration.zero;
    if (dur > Duration.zero && to > dur) to = dur;
    await player.seek(to);
  }

  Future<void> stop() async {
    await player.stop();
    queue = const [];
    notifyListeners();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _sleepTick?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    player.dispose();
    super.dispose();
  }
}
