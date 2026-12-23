import 'package:flutter/services.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../ui/theme.dart';
import '../api.dart' show serverTime;
import '../uploads.dart';
import 'about_defaults.dart';
import 'info_sheet.dart';
import 'kit.dart';
import 'scope.dart';
import '../errors.dart';

// Same documents as the website (general_settings/about and /partners).
// Saved through /api/admin/write; the server checks settings.write and the lengths.

const _langs = [('en', 'English'), ('ha', 'Hausa'), ('ar', 'العربية')];
// Same limits as the website (ABOUT_LIMITS in lib/aboutContent.js).
const _textKeys = [
  ('tagline', 'Tagline', 1, 120),
  ('summary', 'Summary (homepage "Who we are")', 4, 700),
  ('story', 'Our story (blank line between paragraphs)', 8, 8000),
  ('mission', 'Mission', 3, 450),
  ('vision', 'Vision', 3, 450),
  ('closing', 'Closing line', 2, 450),
];

// Key facts per language, same defaults as the website (lib/aboutContent.js).
const _factDefaults = [('en', 'early 2000s', 'Katsina, Katsina State'), ('ha', 'farkon shekarun 2000', 'Katsina, Jihar Katsina'), ('ar', 'أوائل الألفية الثالثة', 'كاتسينا، ولاية كاتسينا')];

Map<String, dynamic> _copy(Map m) => Map<String, dynamic>.from(m.map((k, v) => MapEntry('$k', v is Map ? _copy(v) : (v is List ? [for (final e in v) e is Map ? _copy(e) : e] : v))));

/// Super Admins edit the About page, homepage summary, mission and vision, in three languages.
class AboutEditorScreen extends StatefulWidget {
  const AboutEditorScreen({super.key});
  @override
  State<AboutEditorScreen> createState() => _AboutEditorScreenState();
}

class _AboutEditorScreenState extends State<AboutEditorScreen> {
  Map<String, dynamic>? _doc;
  String? _error;
  int _lang = 0;
  bool _saving = false;
  bool _dirty = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await AdminScope.read(context).doc('general_settings/about');
      final out = _copy(defaultAbout);
      // Key facts are per language (website PR 18); defaults as on the website.
      for (final (l, e, loc) in _factDefaults) {
        final lang = out[l] as Map<String, dynamic>;
        lang['established'] = e;
        lang['location'] = loc;
      }
      if (d != null) {
        // Older documents keep the English facts at the top level.
        final en = out['en'] as Map<String, dynamic>;
        if ('${d['established'] ?? ''}'.trim().isNotEmpty) en['established'] = '${d['established']}';
        if ('${d['location'] ?? ''}'.trim().isNotEmpty) en['location'] = '${d['location']}';
        for (final k in ['established', 'location', 'registration', 'photos']) {
          if (d[k] != null && '${d[k]}'.isNotEmpty) out[k] = d[k] is List ? [for (final e in d[k] as List) e is Map ? _copy(e) : e] : d[k];
        }
        for (final (l, _) in _langs) {
          final saved = d[l];
          if (saved is! Map) continue;
          final lang = out[l] as Map<String, dynamic>;
          saved.forEach((k, v) {
            if (v is String && v.trim().isNotEmpty) lang['$k'] = v;
            if (v is List && v.isNotEmpty) lang['$k'] = [for (final e in v) e is Map ? _copy(e) : e];
          });
        }
      }
      if (mounted) setState(() => _doc = out);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load the About text. ${plainError(e)}');
    }
  }

  void _changed(VoidCallback f) => setState(() {
    f();
    _dirty = true;
  });

  Future<void> _save() async {
    final data = AdminScope.read(context);
    setState(() => _saving = true);
    try {
      final body = _copy(_doc!)..['updatedAt'] = serverTime;
      // Older readers use the top-level facts: keep them in step with English.
      final en = body['en'] as Map<String, dynamic>;
      body['established'] = en['established'] ?? '';
      body['location'] = en['location'] ?? '';
      await data.api.set('general_settings/about', body, merge: true);
      if (mounted) {
        setState(() => _dirty = false);
        toast(context, 'Saved. The website and apps show it now.');
      }
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _addPhoto() async {
    final data = AdminScope.read(context);
    final photos = (_doc!['photos'] as List?) ?? [];
    if (photos.length >= 12) return toast(context, 'Up to 12 photos.');
    try {
      final files = await Uploads.pick(PickKind.image);
      if (files.isEmpty) return;
      setState(() => _progress = 0);
      final url = await data.uploads.upload(files.first, 'settings/about', onProgress: (p) => mounted ? setState(() => _progress = p) : null);
      _changed(
        () => _doc!['photos'] = [
          ...photos,
          {'url': url, 'caption': ''},
        ],
      );
    } on UploadException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final canWrite = data.can('settings.write');
    final doc = _doc;
    final code = _langs[_lang].$1;
    final rtl = code == 'ar';
    final lang = doc == null ? null : doc[code] as Map<String, dynamic>;
    final pillars = (lang?['pillars'] as List?) ?? [];
    final photos = (doc?['photos'] as List?) ?? [];
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        if (await confirm(context, title: 'Leave without saving?', message: 'Your changes to the About text will be lost.', action: 'Leave', danger: true)) {
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: AdminPage(
        title: 'About the foundation',
        padBottom: 30,
        bottom: canWrite && doc != null
            ? Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: GoldButton(_dirty ? 'Save changes' : 'Saved', icon: Icons.check_rounded, busy: _saving, onTap: _dirty ? _save : null),
              )
            : null,
        children: [
          if (_error != null)
            ErrorPanel(_error!, onRetry: _load)
          else if (doc == null)
            const SkeletonCard(rows: 5)
          else ...[
            if (!canWrite) const _Note('Only Super Admins can change this. You can read it here.'),
            const Eyebrow('Shared by every language'),
            _Input(label: 'Registration', max: 60, value: '${doc['registration'] ?? ''}', enabled: canWrite, onChanged: (v) => _changed(() => doc['registration'] = v)),

            const Eyebrow('Text'),
            SubTabs(labels: [for (final l in _langs) l.$2], selected: _lang, onSelect: (i) => setState(() => _lang = i)),
            const SizedBox(height: 6),
            if (code != 'en') _Note('Leave a field empty to show the English text instead. Please have a native speaker check ${_langs[_lang].$2} before publishing.'),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Column(
                key: ValueKey(code),
                children: [
                  _Input(label: 'Established', max: 60, value: '${lang!['established'] ?? ''}', rtl: rtl, enabled: canWrite, onChanged: (v) => _changed(() => lang['established'] = v)),
                  _Input(label: 'Based in', max: 120, value: '${lang['location'] ?? ''}', rtl: rtl, enabled: canWrite, onChanged: (v) => _changed(() => lang['location'] = v)),
                  for (final (k, label, lines, max) in _textKeys)
                    _Input(label: label, value: '${lang[k] ?? ''}', lines: lines, max: max, rtl: rtl, enabled: canWrite, onChanged: (v) => _changed(() => lang[k] = v)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'What we do',
                          style: TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
                        ),
                      ),
                      if (canWrite && pillars.length < 6)
                        LinkText(
                          '+ Add',
                          onTap: () => _changed(
                            () => lang['pillars'] = [
                              ...pillars,
                              {'title': '', 'text': ''},
                            ],
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (var i = 0; i < pillars.length; i++)
                    Container(
                      key: ValueKey('$code-p$i-${pillars.length}'),
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
                      decoration: BoxDecoration(color: Brand.beige.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(20)),
                      child: Column(
                        children: [
                          _Input(label: 'Title', max: 60, value: '${pillars[i]['title'] ?? ''}', rtl: rtl, enabled: canWrite, onChanged: (v) => _changed(() => pillars[i]['title'] = v)),
                          _Input(label: 'Text', max: 320, value: '${pillars[i]['text'] ?? ''}', lines: 3, rtl: rtl, enabled: canWrite, onChanged: (v) => _changed(() => pillars[i]['text'] = v)),
                          if (canWrite)
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () => _changed(() => lang['pillars'] = [...pillars]..removeAt(i)),
                                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                                label: const Text('Remove'),
                                style: TextButton.styleFrom(foregroundColor: const Color(0xFFB54A2A)),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),

            Eyebrow('Photos · ${photos.length}/12', trailing: canWrite && photos.length < 12 ? LinkText('+ Add photo', onTap: () => _progress == null ? _addPhoto() : null) : null),
            if (_progress != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: LinearProgressIndicator(value: _progress, color: Brand.gold, backgroundColor: Brand.beige),
              ),
            if (photos.isEmpty)
              const EmptyPanel('No photos yet. The About page shows its usual picture.', icon: Icons.photo_outlined)
            else
              for (var i = 0; i < photos.length; i++)
                FadeSlideIn(
                  index: i,
                  key: ValueKey('${photos[i]['url']}'),
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(14),
                          child: SizedBox(
                            width: 78,
                            height: 60,
                            child: CachedNetworkImage(
                              imageUrl: '${photos[i]['url']}',
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => const ColoredBox(color: Brand.beige),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextFormField(
                            initialValue: '${photos[i]['caption'] ?? ''}',
                            enabled: canWrite,
                            maxLength: 140,
                            onChanged: (v) => _changed(() => photos[i]['caption'] = v),
                            style: const TextStyle(fontSize: 14, color: Brand.brownDark),
                            decoration: const InputDecoration(hintText: 'Caption (optional)', isDense: true, border: InputBorder.none, counterText: ''),
                          ),
                        ),
                        if (canWrite)
                          IconButton(
                            tooltip: 'Remove photo',
                            onPressed: () => _changed(() => doc['photos'] = [...photos]..removeAt(i)),
                            icon: const Icon(Icons.close_rounded, color: Brand.muted),
                          ),
                      ],
                    ),
                  ),
                ),
          ],
        ],
      ),
    );
  }
}

// The chairman's message (About page and public app). Same document, limits and
// defaults as the website (lib/chairmanContent.js): general_settings/chairman
// { photo, name, role, signature, en|ha|ar: { quote, message } }.
const _chairmanDefaults = <String, dynamic>{
  'photo': '/images/chairman/sheikh2.webp',
  'name': 'Sheikh Goni Dr. Muneer Ja‘afar Katsina',
  'role': 'Chairman',
  'signature': 'الشيخ منير جعفر',
  'en': {
    'quote': 'Islamic education is not merely the transfer of information, it is the cultivation of hearts, minds and conduct.',
    'message': 'Al-Asad Education Foundation was established with the conviction that true reform begins with sound knowledge, sincere intention and consistent action. Our efforts have remained focused on teaching Islam with depth, balance and relevance, while addressing the real needs of people and communities.\n\nEducation should inspire responsibility, humility and service, not arrogance or division. Our work is a trust, and we remain committed to fulfilling it with integrity and excellence, seeking the pleasure of Allah above all.',
  },
  // Hausa and Arabic: draft translations (22 Dec 2026), same as the website; a fluent speaker should check them.
  'ha': {
    'quote': 'Ilimin Musulunci ba isar da bayanai kawai ba ne, gina zukata ne, da tunani, da kuma halaye.',
    'message': 'An kafa Gidauniyar Ilimi ta Al-Asad ne bisa yakinin cewa gyara na gaskiya yana farawa ne da ingantaccen ilimi, da kyakkyawar niyya, da kuma aiki mai dorewa. Ayyukanmu sun ci gaba da mai da hankali kan koyar da Musulunci cikin zurfi, da daidaito, da dacewa da rayuwar yau, tare da biyan hakikanin bukatun mutane da al’ummomi.\n\nYa kamata ilimi ya cusa sanin nauyi, da tawali’u, da son hidima, ba girman kai ko rarrabuwa ba. Aikinmu amana ne, kuma mun dukufa wajen sauke ta cikin gaskiya da kwarewa, muna neman yardar Allah sama da komai.',
  },
  'ar': {
    'quote': 'ليس التعليم الإسلامي مجرد نقلٍ للمعلومات، بل هو تهذيبٌ للقلوب والعقول والسلوك.',
    'message': 'تأسست مؤسسة الأسد التعليمية انطلاقًا من قناعةٍ راسخة بأن الإصلاح الحقيقي يبدأ بالعلم الصحيح، والنية الصادقة، والعمل المتواصل. وقد ظلت جهودنا منصبّةً على تعليم الإسلام بعمقٍ واتزانٍ وصلةٍ بالواقع، مع العناية بالاحتياجات الحقيقية للناس والمجتمعات.\n\nينبغي للتعليم أن يغرس المسؤولية والتواضع وروح الخدمة، لا الكِبر ولا الفُرقة. إن عملنا أمانة، ونحن ماضون في أدائها بإخلاصٍ وإتقان، ابتغاءَ مرضاة الله قبل كل شيء.',
  },
};

/// Super Admins edit the chairman's message, in three languages.
class ChairmanEditorScreen extends StatefulWidget {
  const ChairmanEditorScreen({super.key});
  @override
  State<ChairmanEditorScreen> createState() => _ChairmanEditorScreenState();
}

class _ChairmanEditorScreenState extends State<ChairmanEditorScreen> {
  Map<String, dynamic>? _doc;
  String? _error;
  int _lang = 0;
  int _reset = 0;
  bool _saving = false;
  bool _dirty = false;
  double? _progress;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await AdminScope.read(context).doc('general_settings/chairman');
      final out = _copy(_chairmanDefaults);
      if (d != null) {
        for (final k in ['photo', 'name', 'role']) {
          if ('${d[k] ?? ''}'.trim().isNotEmpty) out[k] = '${d[k]}';
        }
        if (d['signature'] is String) out['signature'] = d['signature'];
        for (final (l, _) in _langs) {
          final v = d[l];
          if (v is! Map) continue;
          final lang = out[l] as Map<String, dynamic>;
          for (final k in ['quote', 'message']) {
            if ('${v[k] ?? ''}'.trim().isNotEmpty) lang[k] = '${v[k]}';
          }
        }
      }
      if (mounted) setState(() => _doc = out);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load the chairman\'s message. ${plainError(e)}');
    }
  }

  void _changed(VoidCallback f) => setState(() {
    f();
    _dirty = true;
  });

  Future<void> _save() async {
    final doc = _doc!;
    if ('${doc['name']}'.trim().isEmpty) return toast(context, 'Enter the chairman\'s name.');
    if ('${doc['en']['message']}'.trim().isEmpty) return toast(context, 'Write the English message. Hausa and Arabic are optional.');
    final data = AdminScope.read(context);
    setState(() => _saving = true);
    try {
      await data.api.set('general_settings/chairman', {
        'photo': doc['photo'],
        'name': '${doc['name']}'.trim(),
        'role': '${doc['role']}'.trim(),
        'signature': '${doc['signature']}'.trim(),
        for (final (l, _) in _langs) l: _copy(doc[l] as Map),
        'updatedAt': serverTime,
      }, merge: true);
      if (mounted) {
        setState(() => _dirty = false);
        toast(context, 'Saved. The About page and the apps show it now.');
      }
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _photo() async {
    final data = AdminScope.read(context);
    try {
      final files = await Uploads.pick(PickKind.image);
      if (files.isEmpty) return;
      setState(() => _progress = 0);
      final url = await data.uploads.upload(files.first, 'settings/chairman', onProgress: (p) => mounted ? setState(() => _progress = p) : null);
      _changed(() => _doc!['photo'] = url);
    } on UploadException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  Future<void> _restoreOriginal() async {
    final code = _langs[_lang].$1;
    if (!await confirm(
      context,
      title: 'Restore the original message?',
      message: 'This puts the original ${_langs[_lang].$2} quote and message back in the form. Nothing changes until you save.',
      action: 'Restore',
    )) {
      return;
    }
    _changed(() {
      _doc![code] = _copy(_chairmanDefaults[code] as Map);
      _reset++;
    });
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final canWrite = data.can('settings.write');
    final doc = _doc;
    final code = _langs[_lang].$1;
    final rtl = code == 'ar';
    final lang = doc == null ? null : doc[code] as Map<String, dynamic>;
    final photo = '${doc?['photo'] ?? ''}';
    final photoUrl = photo.startsWith('/') ? '${AppConfig.siteUrl}$photo' : photo;
    return PopScope(
      canPop: !_dirty,
      onPopInvokedWithResult: (popped, _) async {
        if (popped) return;
        if (await confirm(context, title: 'Leave without saving?', message: 'Your changes to the chairman\'s message will be lost.', action: 'Leave', danger: true)) {
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: AdminPage(
        title: 'Chairman\'s message',
        padBottom: 30,
        bottom: canWrite && doc != null
            ? Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: GoldButton(_dirty ? 'Save changes' : 'Saved', icon: Icons.check_rounded, busy: _saving, onTap: _dirty ? _save : null),
              )
            : null,
        children: [
          if (_error != null)
            ErrorPanel(_error!, onRetry: _load)
          else if (doc == null)
            const SkeletonCard(rows: 5)
          else ...[
            if (!canWrite) const _Note('Only Super Admins can change this. You can read it here.'),
            const Eyebrow('Chairman'),
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: SizedBox(
                      width: 84,
                      height: 108,
                      child: _progress != null
                          ? Center(
                              child: CircularProgressIndicator(value: _progress, color: Brand.gold),
                            )
                          : CachedNetworkImage(
                              imageUrl: photoUrl,
                              fit: BoxFit.cover,
                              errorWidget: (_, _, _) => const ColoredBox(
                                color: Brand.beige,
                                child: Icon(Icons.person_outline_rounded, color: Brand.muted),
                              ),
                            ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Portrait photo',
                          style: TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
                        ),
                        const SizedBox(height: 4),
                        const Text('Uploaded as a light JPG.', style: TextStyle(fontSize: 12.5, color: Brand.muted)),
                        if (canWrite) ...[const SizedBox(height: 8), LinkText('Change photo', onTap: () => _progress == null ? _photo() : null)],
                      ],
                    ),
                  ),
                ],
              ),
            ),
            _Input(label: 'Name', max: 90, value: '${doc['name'] ?? ''}', enabled: canWrite, onChanged: (v) => _changed(() => doc['name'] = v)),
            _Input(label: 'Title', max: 60, value: '${doc['role'] ?? ''}', enabled: canWrite, onChanged: (v) => _changed(() => doc['role'] = v)),
            _Input(label: 'Signature in Arabic (optional)', max: 60, rtl: true, value: '${doc['signature'] ?? ''}', enabled: canWrite, onChanged: (v) => _changed(() => doc['signature'] = v)),

            Eyebrow('Message', trailing: canWrite ? LinkText('Original text', onTap: _restoreOriginal) : null),
            SubTabs(labels: [for (final l in _langs) l.$2], selected: _lang, onSelect: (i) => setState(() => _lang = i)),
            const SizedBox(height: 6),
            if (code != 'en') _Note('${_langs[_lang].$2} is a draft translation: please have a fluent speaker check it. Leave both fields empty to show the English message instead.'),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: Column(
                key: ValueKey('$code-$_reset'),
                children: [
                  _Input(label: 'Highlighted quote', max: 280, lines: 3, rtl: rtl, value: '${lang!['quote'] ?? ''}', enabled: canWrite, onChanged: (v) => _changed(() => lang['quote'] = v)),
                  _Input(
                    label: 'Message (blank line between paragraphs)',
                    max: 3000,
                    lines: 10,
                    rtl: rtl,
                    value: '${lang['message'] ?? ''}',
                    enabled: canWrite,
                    onChanged: (v) => _changed(() => lang['message'] = v),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Super Admins add partners (with an optional logo). Nothing shows publicly until one is visible.
class PartnersScreen extends StatefulWidget {
  const PartnersScreen({super.key});
  @override
  State<PartnersScreen> createState() => _PartnersScreenState();
}

class _PartnersScreenState extends State<PartnersScreen> {
  List<Map<String, dynamic>>? _items;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final d = await AdminScope.read(context).doc('general_settings/partners');
      final list = [
        for (final e in (d?['items'] as List?) ?? const [])
          if (e is Map) _copy(e),
      ];
      list.sort((a, b) => ((a['order'] as num?) ?? 0).compareTo((b['order'] as num?) ?? 0));
      if (mounted) setState(() => _items = list);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load partners. ${plainError(e)}');
    }
  }

  Future<bool> _store(List<Map<String, dynamic>> items) async {
    final data = AdminScope.read(context);
    for (var i = 0; i < items.length; i++) {
      items[i]['order'] = i;
    }
    try {
      await data.api.set('general_settings/partners', {'items': items, 'updatedAt': serverTime}, merge: true);
      if (mounted) setState(() => _items = items);
      return true;
    } catch (e) {
      if (mounted) toast(context, plainError(e));
      return false;
    }
  }

  Future<void> _edit([int? index]) async {
    final items = [..._items!];
    final cur = index == null ? <String, dynamic>{'id': 'p${DateTime.now().millisecondsSinceEpoch}', 'name': '', 'logo': '', 'url': '', 'description': '', 'visible': true} : _copy(items[index]);
    final result = await showAdminSheet<Map<String, dynamic>?>(
      context,
      (c) => AdminScope(
        data: AdminScope.read(context),
        child: _PartnerForm(item: cur, isNew: index == null),
      ),
    );
    if (result == null) return;
    if (result['__delete'] == true) {
      if (index != null) items.removeAt(index);
    } else if (index == null) {
      items.add(result);
    } else {
      items[index] = result;
    }
    if (await _store(items) && mounted) toast(context, result['__delete'] == true ? 'Partner removed.' : 'Saved.');
  }

  /// Partner details, like the website's Partner Logos info modal.
  Future<void> _view(int index) async {
    final canWrite = AdminScope.read(context).can('settings.write');
    final p = _items![index];
    final url = '${p['url'] ?? ''}'.trim();
    final hidden = p['visible'] == false;
    final pick = await showInfoSheet<String>(
      context,
      (c) => InfoSheet(
        kicker: 'Partner',
        title: '${p['name'] ?? ''}',
        image: '${p['logo'] ?? ''}',
        imageContain: true,
        chips: [hidden ? 'Hidden' : 'Shown on site'],
        facts: [InfoFact('Website', url, wide: true)],
        description: '${p['description'] ?? ''}',
        actions: [
          if (url.startsWith('http')) InfoAction(Icons.open_in_new_rounded, 'Visit', () => launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication)),
          if (canWrite) InfoAction(hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined, hidden ? 'Show' : 'Hide', () => Navigator.pop(c, 'toggle')),
          if (canWrite) InfoAction(Icons.edit_outlined, 'Edit', () => Navigator.pop(c, 'edit'), tone: InfoTone.primary),
          if (canWrite) InfoAction(Icons.delete_outline_rounded, 'Remove', () => Navigator.pop(c, 'remove'), tone: InfoTone.danger),
        ],
      ),
    );
    if (!mounted || pick == null) return;
    final items = [..._items!];
    switch (pick) {
      case 'edit':
        await _edit(index);
      case 'toggle':
        items[index] = {..._copy(items[index]), 'visible': hidden};
        if (await _store(items) && mounted) toast(context, hidden ? 'Shown on the site.' : 'Hidden from the site.');
      case 'remove':
        if (!await confirm(context, title: 'Remove ${p['name'] ?? 'this partner'}?', message: 'It disappears from the website and apps.', action: 'Remove', danger: true)) return;
        items.removeAt(index);
        if (await _store(items) && mounted) toast(context, 'Partner removed.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final canWrite = data.can('settings.write');
    final items = _items;
    return AdminPage(
      title: 'Partners',
      padBottom: 100,
      onRefresh: _load,
      fab: canWrite && items != null && items.length < 60 ? FabPill(label: 'Add partner', onTap: () => _edit()) : null,
      children: [
        const _Note('Partners appear on the website and apps only when at least one is set to visible. Logos are optional.'),
        if (_error != null)
          ErrorPanel(_error!, onRetry: _load)
        else if (items == null)
          const SkeletonCard(rows: 3)
        else if (items.isEmpty)
          const EmptyPanel('No partners yet. Nothing shows publicly.', icon: Icons.handshake_outlined)
        else
          CardList(
            spaced: true,
            children: [
              for (var i = 0; i < items.length; i++)
                Row2(
                  leading: ThumbImage('${items[i]['logo'] ?? ''}', icon: Icons.handshake_outlined, size: 52),
                  title: '${items[i]['name'] ?? ''}',
                  subtitle: '${items[i]['url'] ?? items[i]['description'] ?? ''}',
                  locked: !canWrite,
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusPill(items[i]['visible'] == false ? 'Hidden' : 'Visible'),
                      if (canWrite && items.length > 1)
                        IconButton(
                          tooltip: 'Move up',
                          visualDensity: VisualDensity.compact,
                          onPressed: i == 0
                              ? null
                              : () => _store(
                                  [...items]
                                    ..insert(i - 1, items[i])
                                    ..removeAt(i + 1),
                                ),
                          icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                        ),
                    ],
                  ),
                  onTap: () => _view(i),
                  onLongPress: canWrite ? () => _edit(i) : null,
                ),
            ],
          ),
      ],
    );
  }
}

class _PartnerForm extends StatefulWidget {
  const _PartnerForm({required this.item, required this.isNew});
  final Map<String, dynamic> item;
  final bool isNew;
  @override
  State<_PartnerForm> createState() => _PartnerFormState();
}

class _PartnerFormState extends State<_PartnerForm> {
  late final Map<String, dynamic> _p = widget.item;
  double? _progress;

  Future<void> _logo() async {
    final data = AdminScope.read(context);
    try {
      final files = await Uploads.pick(PickKind.image);
      if (files.isEmpty) return;
      setState(() => _progress = 0);
      final url = await data.uploads.upload(files.first, 'settings/partners', onProgress: (p) => mounted ? setState(() => _progress = p) : null);
      setState(() => _p['logo'] = url);
    } on UploadException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _progress = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.isNew ? 'Add partner' : 'Edit partner',
            style: const TextStyle(fontFamily: 'Agency', fontSize: 26, color: Brand.brownDark),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              ThumbImage('${_p['logo'] ?? ''}', icon: Icons.add_photo_alternate_outlined, size: 64),
              const SizedBox(width: 12),
              Expanded(
                child: _progress != null
                    ? LinearProgressIndicator(value: _progress, color: Brand.gold, backgroundColor: Brand.beige)
                    : Wrap(
                        spacing: 8,
                        children: [
                          OutlinedButton(onPressed: _logo, child: Text('${_p['logo'] ?? ''}'.isEmpty ? 'Add logo' : 'Change logo')),
                          if ('${_p['logo'] ?? ''}'.isNotEmpty) TextButton(onPressed: () => setState(() => _p['logo'] = ''), child: const Text('Remove')),
                        ],
                      ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _Input(label: 'Name *', max: 100, value: '${_p['name'] ?? ''}', onChanged: (v) => _p['name'] = v),
          _Input(label: 'Website link', value: '${_p['url'] ?? ''}', onChanged: (v) => _p['url'] = v.trim()),
          _Input(label: 'Short description', max: 240, value: '${_p['description'] ?? ''}', lines: 2, onChanged: (v) => _p['description'] = v),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _p['visible'] != false,
            activeThumbColor: Brand.gold,
            title: const Text(
              'Show publicly',
              style: TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
            ),
            onChanged: (v) => setState(() => _p['visible'] = v),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              if (!widget.isNew) ...[
                Expanded(
                  child: GoldButton(
                    'Remove',
                    outline: true,
                    danger: true,
                    onTap: () async {
                      if (await confirm(context, title: 'Remove this partner?', action: 'Remove', danger: true) && context.mounted) {
                        Navigator.pop(context, {'__delete': true});
                      }
                    },
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: GoldButton(
                  'Save',
                  onTap: _progress != null
                      ? null
                      : () {
                          if ('${_p['name'] ?? ''}'.trim().isEmpty) return toast(context, 'Please enter the partner\'s name.');
                          final url = '${_p['url'] ?? ''}'.trim();
                          if (url.isNotEmpty && !RegExp(r'^https?://\S+$', caseSensitive: false).hasMatch(url)) return toast(context, 'The website link must start with https://');
                          Navigator.pop(context, _p);
                        },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _Input extends StatelessWidget {
  const _Input({required this.label, required this.value, required this.onChanged, this.lines = 1, this.rtl = false, this.enabled = true, this.max});
  final int? max;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final int lines;
  final bool rtl;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(18)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Brand.muted),
        ),
        TextFormField(
          initialValue: value,
          enabled: enabled,
          onChanged: onChanged,
          minLines: lines,
          maxLength: max,
          maxLengthEnforcement: MaxLengthEnforcement.enforced,
          maxLines: lines == 1 ? 1 : null,
          textDirection: rtl ? TextDirection.rtl : null,
          textCapitalization: TextCapitalization.sentences,
          style: rtl
              ? (lines > 1
                    ? const TextStyle(fontFamily: 'Amiri', fontSize: 17, height: 1.8, color: Brand.brownDark)
                    : const TextStyle(fontFamily: 'Tajawal', fontSize: 15, height: 1.45, color: Brand.brownDark))
              : const TextStyle(fontSize: 15, color: Brand.brownDark, height: 1.45),
          decoration: InputDecoration(isDense: true, border: InputBorder.none, contentPadding: const EdgeInsets.only(top: 4), counterText: max != null && max! >= 300 ? null : ''),
        ),
      ],
    ),
  );
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(color: const Color(0xFFFDF0DE), borderRadius: BorderRadius.circular(16)),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(Icons.info_outline_rounded, size: 18, color: Color(0xFFB86600)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: 12.5, height: 1.45, color: Brand.brown)),
        ),
      ],
    ),
  );
}
