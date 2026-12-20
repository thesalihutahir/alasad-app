// Content models, mirroring the fields the website's Admin writes.

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  if (v is DateTime) return v;
  if (v is int) return DateTime.fromMillisecondsSinceEpoch(v);
  if (v is String && v.isNotEmpty) return DateTime.tryParse(v);
  if (v is Map && v['seconds'] is num) {
    return DateTime.fromMillisecondsSinceEpoch(((v['seconds'] as num) * 1000).toInt());
  }
  return null;
}

/// Same rule as the website's lib/visibility.js: hide Trash, Drafts and
/// anything scheduled for the future.
bool isLive(Map<String, dynamic> item, [DateTime? now]) {
  if (item['trashed'] == true) return false;
  final s = item['status'];
  if (s == 'Draft' || s == 'Trashed' || s == 'Archived') return false;
  if (s == 'Scheduled') {
    final at = parseDate(item['publishAt']);
    return at != null && !at.isAfter(now ?? DateTime.now());
  }
  return true;
}

final _arabic = RegExp(r'[\u0600-\u06FF\u0750-\u077F\u08A0-\u08FF]');
bool isArabic(String text) => _arabic.hasMatch(text);

class AudioItem {
  AudioItem({
    required this.id,
    required this.title,
    required this.audioUrl,
    this.speaker = '',
    this.category = '',
    this.series = '',
    this.description = '',
    this.fileName = '',
    this.fileSize = '',
    this.date,
    this.coverUrl,
    this.source = 'audios',
  });

  /// Firestore collection the item came from: 'audios' or 'podcasts'.
  final String source;
  final String id;
  final String title;
  final String audioUrl;
  final String speaker;
  final String category;
  final String series;
  final String description;
  final String fileName;
  final String fileSize;
  final DateTime? date;
  final String? coverUrl;

  factory AudioItem.fromMap(Map<String, dynamic> m) => AudioItem(
        id: '${m['id']}',
        title: '${m['title'] ?? ''}'.trim(),
        audioUrl: '${m['audioUrl'] ?? ''}',
        speaker: '${m['speaker'] ?? ''}',
        category: '${m['category'] ?? ''}',
        series: '${m['series'] ?? ''}',
        description: '${m['description'] ?? ''}',
        fileName: '${m['fileName'] ?? ''}',
        fileSize: '${m['fileSize'] ?? ''}',
        date: parseDate(m['date']) ?? parseDate(m['createdAt']),
        coverUrl: (m['coverUrl'] ?? m['thumbnail']) as String?,
        source: '${m['source'] ?? 'audios'}',
      );

  /// A podcast episode's audio file, played and saved like any audio.
  factory AudioItem.fromPodcast(Map<String, dynamic> m) => AudioItem(
        id: '${m['id']}',
        title: '${m['title'] ?? ''}'.trim(),
        audioUrl: '${m['audioUrl'] ?? ''}',
        speaker: '${m['host'] ?? m['speaker'] ?? ''}',
        category: '${m['category'] ?? ''}',
        series: '${m['show'] ?? ''}',
        description: '${m['description'] ?? ''}',
        fileName: '${m['fileName'] ?? ''}',
        fileSize: '${m['fileSize'] ?? ''}',
        date: parseDate(m['date']) ?? parseDate(m['createdAt']),
        coverUrl: m['thumbnail'] as String?,
        source: 'podcasts',
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'audioUrl': audioUrl,
        'speaker': speaker,
        'category': category,
        'series': series,
        'description': description,
        'fileName': fileName,
        'fileSize': fileSize,
        'date': date?.toIso8601String(),
        'coverUrl': coverUrl,
        'source': source,
      };

  AudioItem withCover(String? cover) => AudioItem(
        id: id,
        title: title,
        audioUrl: audioUrl,
        speaker: speaker,
        category: category,
        series: series,
        description: description,
        fileName: fileName,
        fileSize: fileSize,
        date: date,
        coverUrl: cover ?? coverUrl,
        source: source,
      );

  /// Key of this item in Downloads (matches Downloads.key).
  String get saveKey => source == 'podcasts' ? 'podcast_$id' : id;

  /// File extension for the saved copy, taken from the uploaded file name.
  String get extension {
    final n = fileName.toLowerCase();
    final dot = n.lastIndexOf('.');
    if (dot > 0 && dot >= n.length - 5) return n.substring(dot + 1);
    return 'mp3';
  }
}

class AudioSeries {
  AudioSeries({
    required this.id,
    required this.title,
    this.description = '',
    this.category = '',
    this.cover,
    this.createdAt,
  });

  final String id;
  final String title;
  final String description;
  final String category;
  final String? cover;
  final DateTime? createdAt;

  factory AudioSeries.fromMap(Map<String, dynamic> m) => AudioSeries(
        id: '${m['id']}',
        title: '${m['title'] ?? ''}'.trim(),
        description: '${m['description'] ?? ''}',
        category: '${m['category'] ?? ''}',
        cover: (m['cover'] as String?)?.isNotEmpty == true ? m['cover'] as String : null,
        createdAt: parseDate(m['createdAt']),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'description': description,
        'category': category,
        'cover': cover,
        'createdAt': createdAt?.toIso8601String(),
      };
}
