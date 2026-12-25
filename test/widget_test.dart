import 'package:alasad_app/data/firestore_rest.dart';
import 'package:alasad_app/data/models.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Firestore REST decoding', () {
    test('decodes the field types the Admin writes', () {
      final doc = decodeDocument({
        'name': 'projects/p/databases/(default)/documents/audios/abc123',
        'fields': {
          'title': {'stringValue': 'Tafsir 1'},
          'plays': {'integerValue': '12'},
          'trashed': {'booleanValue': false},
          'createdAt': {'timestampValue': '2026-01-02T03:04:05Z'},
          'tags': {
            'arrayValue': {
              'values': [
                {'stringValue': 'a'}
              ]
            }
          },
          'meta': {
            'mapValue': {
              'fields': {'x': {'doubleValue': 1.5}}
            }
          },
          'none': {'nullValue': null},
        },
      });
      expect(doc['id'], 'abc123');
      expect(doc['title'], 'Tafsir 1');
      expect(doc['plays'], 12);
      expect(doc['trashed'], false);
      expect(doc['createdAt'], DateTime.utc(2026, 1, 2, 3, 4, 5));
      expect(doc['tags'], ['a']);
      expect(doc['meta'], {'x': 1.5});
      expect(doc['none'], isNull);
    });
  });

  group('Visibility matches the website', () {
    final now = DateTime(2026, 6, 1);
    test('published is shown', () => expect(isLive({'status': 'Published'}, now), isTrue));
    test('missing status is shown', () => expect(isLive({}, now), isTrue));
    test('draft, trashed, archived are hidden', () {
      expect(isLive({'status': 'Draft'}, now), isFalse);
      expect(isLive({'status': 'Archived'}, now), isFalse);
      expect(isLive({'trashed': true}, now), isFalse);
    });
    test('scheduled shows only after publishAt', () {
      expect(isLive({'status': 'Scheduled', 'publishAt': DateTime(2026, 7, 1)}, now), isFalse);
      expect(isLive({'status': 'Scheduled', 'publishAt': DateTime(2026, 5, 1)}, now), isTrue);
      expect(isLive({'status': 'Scheduled'}, now), isFalse);
    });
  });

  group('AudioItem', () {
    test('reads the Admin fields and round-trips through the offline cache', () {
      final a = AudioItem.fromMap({
        'id': '1',
        'title': '  Lesson one ',
        'audioUrl': 'https://example.com/a.m4a',
        'fileName': 'Lesson One.M4A',
        'date': '2026-03-04',
        'series': 'Tafsir',
      });
      expect(a.title, 'Lesson one');
      expect(a.extension, 'm4a');
      expect(a.date, DateTime(2026, 3, 4));
      final b = AudioItem.fromMap(a.toJson());
      expect(b.title, a.title);
      expect(b.date, a.date);
      expect(b.series, 'Tafsir');
    });
    test('defaults to mp3 when the file name has no extension', () {
      expect(AudioItem.fromMap({'id': '1', 'audioUrl': 'u', 'fileName': 'noext'}).extension, 'mp3');
    });
    test('detects Arabic titles', () {
      expect(isArabic('تفسير سورة البقرة'), isTrue);
      expect(isArabic('Tafsir Suratul Baqarah'), isFalse);
    });
  });
}
