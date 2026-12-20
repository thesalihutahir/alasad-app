import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import '../data/firestore_rest.dart';
import '../data/models.dart';

/// Holds the audio library. The last successful copy is saved on the phone,
/// so the lists still open with no internet connection.
class Catalog extends ChangeNotifier {
  Catalog(this._api);

  final FirestoreRest _api;

  List<AudioItem> audios = const [];
  List<AudioSeries> series = const [];
  bool loading = false;
  bool fromCache = false;
  String? error;
  DateTime? updatedAt;

  Map<String, AudioSeries> get seriesByTitle => {for (final s in series) s.title: s};

  List<String> get categories {
    final set = <String>{for (final a in audios) if (a.category.isNotEmpty) a.category};
    final list = set.toList()..sort();
    return list;
  }

  List<AudioItem> audiosInSeries(String title) {
    final list = audios.where((a) => a.series == title).toList();
    // Oldest first, so "Play all" starts with part one.
    list.sort((a, b) => (a.date ?? DateTime(1970)).compareTo(b.date ?? DateTime(1970)));
    return list;
  }

  Future<File> _cacheFile() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/catalog.json');
  }

  Future<void> load() async {
    await _readCache();
    await refresh();
  }

  Future<void> _readCache() async {
    try {
      final f = await _cacheFile();
      if (!await f.exists()) return;
      final data = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      series = [for (final s in data['series'] as List) AudioSeries.fromMap(Map<String, dynamic>.from(s as Map))];
      audios = [for (final a in data['audios'] as List) AudioItem.fromMap(Map<String, dynamic>.from(a as Map))];
      updatedAt = DateTime.tryParse('${data['updatedAt']}');
      fromCache = true;
      notifyListeners();
    } catch (_) {
      // A damaged cache is simply ignored and rebuilt on the next refresh.
    }
  }

  Future<void> refresh() async {
    if (!AppConfig.isConfigured) {
      error = 'This build is missing its server settings.';
      notifyListeners();
      return;
    }
    loading = true;
    error = null;
    notifyListeners();
    try {
      final now = DateTime.now();
      final rawSeries = await _api.list('audio_series', orderBy: 'createdAt');
      final rawAudios = await _api.list('audios', orderBy: 'date');
      series = [
        for (final m in rawSeries)
          if (isLive(m, now) && '${m['title'] ?? ''}'.trim().isNotEmpty) AudioSeries.fromMap(m),
      ];
      final covers = {for (final s in series) s.title: s.cover};
      audios = [
        for (final m in rawAudios)
          if (isLive(m, now) && '${m['audioUrl'] ?? ''}'.isNotEmpty)
            AudioItem.fromMap(m).withCover(covers['${m['series'] ?? ''}']),
      ];
      updatedAt = now;
      fromCache = false;
      final f = await _cacheFile();
      await f.writeAsString(jsonEncode({
        'updatedAt': now.toIso8601String(),
        'series': [for (final s in series) s.toJson()],
        'audios': [for (final a in audios) a.toJson()],
      }));
    } catch (e) {
      error = audios.isEmpty
          ? 'Could not reach the library. Check your connection and try again.'
          : 'You are offline. Showing the library saved on this phone.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }
}
