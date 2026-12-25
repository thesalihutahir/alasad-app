import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show compute, kIsWeb;
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:webview_flutter/webview_flutter.dart';

import '../../config.dart';
import '../../ui/theme.dart';
import '../api.dart';
import '../data.dart';
import '../errors.dart';
import '../uploads.dart';
import 'kit.dart';
import 'scope.dart';

/// Quote flyers, as on the web admin: type the words, see the flyer, then save it to the phone,
/// share it or put it in the gallery (album "Quotes").
///
/// The drawing is the website's own (the page /flyer-render, in a hidden web view), so new
/// designs, such as a new Ramadan design each year, need no new app.
class FlyerScreen extends StatefulWidget {
  const FlyerScreen({super.key});
  @override
  State<FlyerScreen> createState() => _FlyerScreenState();
}

class _FlyerScreenState extends State<FlyerScreen> {
  static const _album = 'Quotes';
  static const _gallery = MethodChannel('alasad/live');

  late final WebViewController _web;
  final _quote = TextEditingController();
  final _second = TextEditingController();
  final _name = TextEditingController();

  /// From the page: [{id, label, kind, sizes, modes, needsPhoto}].
  List<Map<String, dynamic>>? _designs;
  String _design = '';
  String _mode = 'light';
  String _size = 'auto';
  DateTime _date = DateTime.now();
  int _shift = 0;
  bool _showDate = true;
  int _ramadanDay = 0; // 0 = from the date
  double _zoom = 1;
  double _dx = 0;
  double _dy = 0;

  // The speaker's picture: a new one from the phone, or one used before (a link).
  PickedFile? _photoFile;
  String _photoUrl = '';
  String _photoData = '';
  Map<String, List<String>> _people = const {};

  Uint8List? _png;
  String? _problem;
  String? _pageError;
  bool _rendering = false;
  bool _toSite = true;

  /// Social places that take pictures (GET /api/admin/social), and which are on (all off each time).
  List<Map<String, dynamic>> _social = const [];
  final Set<String> _socialOn = {};
  String _busy = '';
  double? _progress;
  Timer? _debounce;
  int _ask = 0;
  final Map<int, Completer<String>> _waiting = {};

  @override
  void initState() {
    super.initState();
    for (final c in [_quote, _second, _name]) {
      c.addListener(_changed);
    }
    if (kIsWeb) return;
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..addJavaScriptChannel('AefFlyer', onMessageReceived: _fromPage)
      ..setNavigationDelegate(
        NavigationDelegate(
          onPageFinished: (_) => _whenReady(),
          onHttpError: (e) {
            if ((e.response?.statusCode ?? 0) >= 400 && mounted) setState(() => _pageError = 'Quote flyers need a website update that is not published yet.');
          },
          onWebResourceError: (e) {
            if (e.isForMainFrame == true && mounted) setState(() => _pageError = 'The flyer designs could not be loaded. Check the connection and try again.');
          },
          onNavigationRequest: (r) => r.url.startsWith('${AppConfig.siteUrl}/flyer-render') ? NavigationDecision.navigate : NavigationDecision.prevent,
        ),
      )
      ..loadRequest(Uri.parse('${AppConfig.siteUrl}/flyer-render'));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadPeople();
      _loadSocial();
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    for (final c in [_quote, _second, _name]) {
      c.dispose();
    }
    super.dispose();
  }

  // ---- The page --------------------------------------------------------------------------------

  void _fromPage(JavaScriptMessage m) {
    try {
      final r = (jsonDecode(m.message) as Map).cast<String, dynamic>();
      final c = _waiting.remove(r['id']);
      if (c == null) return;
      if (r['error'] != null) {
        c.completeError('${r['error']}');
      } else {
        c.complete(r['value'] is String ? r['value'] as String : jsonEncode(r['value']));
      }
    } catch (_) {}
  }

  /// Runs [expr] (a value or a promise) on the page and returns it as text.
  Future<String> _call(String expr, {Duration timeout = const Duration(seconds: 40)}) {
    final id = ++_ask;
    final c = _waiting[id] = Completer<String>();
    _web.runJavaScript(
      '(function(){try{Promise.resolve($expr).then(function(v){AefFlyer.postMessage(JSON.stringify({id:$id,value:v}))},'
      'function(e){AefFlyer.postMessage(JSON.stringify({id:$id,error:String(e&&e.message||e)}))})}'
      'catch(e){AefFlyer.postMessage(JSON.stringify({id:$id,error:String(e&&e.message||e)}))}})()',
    );
    return c.future.timeout(
      timeout,
      onTimeout: () {
        _waiting.remove(id);
        throw 'The flyer took too long to draw. Please try again.';
      },
    );
  }

  Future<void> _whenReady() async {
    for (var i = 0; i < 30 && mounted && _designs == null; i++) {
      final has = await _web.runJavaScriptReturningResult('typeof window.aefFlyer === "object" ? 1 : 0').catchError((Object _) => 0);
      if ('$has' == '1') {
        try {
          final list = jsonDecode(await _call('window.aefFlyer.designs()')) as List;
          if (!mounted) return;
          setState(() {
            _designs = [
              for (final d in list)
                if (d is Map) d.cast<String, dynamic>(),
            ];
            _design = _designs!.isEmpty ? '' : '${_designs!.first['id']}';
            _pageError = _designs!.isEmpty ? 'No flyer designs yet.' : null;
          });
          _changed();
        } catch (e) {
          if (mounted) setState(() => _pageError = plainError(e));
        }
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    if (mounted && _designs == null) setState(() => _pageError ??= 'Quote flyers need a website update that is not published yet.');
  }

  Map<String, dynamic> get _chosen => _designs?.firstWhere((d) => d['id'] == _design, orElse: () => const {}) ?? const {};
  List<String> _list(Object? v) => [for (final x in (v as List? ?? const [])) '$x'];
  String _iso(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> get _json => {
    'design': _design,
    if (_list(_chosen['modes']).length > 1) 'mode': _mode,
    'size': _size,
    'quote': _quote.text,
    'second': _second.text,
    'name': _name.text,
    'day': _iso(_date),
    'shift': _shift,
    if (!_showDate) 'date': '',
    if (_ramadanDay > 0) 'ramadanDay': _ramadanDay,
    'zoom': _zoom,
    'dx': _dx,
    'dy': _dy,
  };

  void _changed() {
    if (kIsWeb) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 650), _render);
  }

  Future<void> _render() async {
    if (_designs == null || _design.isEmpty || !mounted) return;
    final json = {..._json};
    if (_quote.text.trim().isEmpty) json['quote'] = 'The words you type appear here.';
    if (_name.text.trim().isEmpty) json['name'] = 'Name';
    setState(() => _rendering = true);
    try {
      final url = await _call('(function(){var j=${jsonEncode(json)};j.photo=window.__aefPhoto||"";return window.aefFlyer.render(j);})()');
      final comma = url.indexOf(',');
      if (!url.startsWith('data:image/') || comma < 0) throw 'The flyer could not be drawn.';
      final png = base64Decode(url.substring(comma + 1));
      if (mounted) {
        setState(() {
          _png = png;
          _problem = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _problem = e is String ? e : plainError(e));
    } finally {
      if (mounted) setState(() => _rendering = false);
    }
  }

  Future<void> _setPhoto(Uint8List? bytes, String mime) async {
    _photoData = bytes == null ? '' : 'data:$mime;base64,${base64Encode(bytes)}';
    await _web.runJavaScript('window.__aefPhoto=${jsonEncode(_photoData)};');
    _zoom = 1;
    _dx = _dy = 0;
    _changed();
  }

  // ---- People and pictures used before --------------------------------------------------------

  Future<void> _loadPeople() async {
    try {
      final docs = await AdminScope.read(context).list('gallery_photos');
      final out = <String, List<String>>{};
      for (final d in docs) {
        final f = d['flyer'];
        if (f is! Map) continue;
        final name = '${f['name'] ?? ''}'.trim();
        final url = '${f['photoUrl'] ?? ''}';
        if (name.isEmpty) continue;
        final l = out.putIfAbsent(name, () => []);
        if (url.startsWith('https://') && !l.contains(url)) l.add(url);
      }
      if (mounted) setState(() => _people = out);
    } catch (_) {}
  }

  Future<void> _loadSocial() async {
    try {
      final r = await AdminScope.read(context).api.get('/api/admin/social');
      final list = [
        for (final x in (r['platforms'] as List? ?? const []))
          if (x is Map && (x['kinds'] as List? ?? const []).contains('image')) x.cast<String, dynamic>(),
      ];
      if (mounted) setState(() => _social = list);
    } catch (_) {}
  }

  Future<void> _usePhotoUrl(String url) async {
    setState(() => _busy = 'photo');
    try {
      final r = await http.get(Uri.parse(url)).timeout(const Duration(seconds: 40));
      if (r.statusCode != 200) throw 'That picture could not be loaded.';
      _photoFile = null;
      _photoUrl = url;
      await _setPhoto(r.bodyBytes, r.headers['content-type'] ?? 'image/jpeg');
    } catch (e) {
      if (mounted) toast(context, e is String ? e : plainError(e));
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _pickPhoto() async {
    try {
      final files = await Uploads.pick(PickKind.image);
      if (files.isEmpty) return;
      final f = files.first;
      final bytes = f.inMemory ? f.bytes! : await f.file.readAsBytes();
      setState(() {
        _photoFile = f;
        _photoUrl = '';
      });
      await _setPhoto(bytes, f.mime);
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    }
  }

  void _choosePerson(String name) {
    _name.text = name;
    final urls = _people[name] ?? const [];
    if (urls.isNotEmpty) _usePhotoUrl(urls.first);
  }

  // ---- Save, share, post ----------------------------------------------------------------------

  String get _fileName {
    final ramadan = '${_chosen['kind'] ?? ''}' == 'ramadan' || _design.startsWith('ramadan');
    return 'AEF-${ramadan ? 'ramadan' : 'quote'}-${_iso(_date)}.png';
  }

  bool _check() {
    if (_png == null || _problem != null) {
      toast(context, _problem ?? 'Wait for the flyer to appear first.');
      return false;
    }
    if (_quote.text.trim().isEmpty || _name.text.trim().isEmpty) {
      toast(context, 'Type the quote and the name first.');
      return false;
    }
    return true;
  }

  Future<void> _save() async {
    if (!_check()) return;
    setState(() => _busy = 'save');
    try {
      final where = await _gallery.invokeMethod<String>('pictureToGallery', {'bytes': _png, 'name': _fileName, 'mime': 'image/png'});
      if (mounted) toast(context, 'Saved to ${where ?? 'the Gallery'}');
    } on PlatformException {
      await _share();
    } finally {
      if (mounted) setState(() => _busy = '');
    }
  }

  Future<void> _share() async {
    if (!_check()) return;
    final dir = await getTemporaryDirectory();
    final f = File('${dir.path}/$_fileName');
    await f.writeAsBytes(_png!);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(f.path, mimeType: 'image/png')],
        text: _caption(),
      ),
    );
  }

  String _caption() {
    final words = _quote.text.replaceAll('*', '').trim();
    return '"$words"\n— ${_name.text.trim()}\n\nAl-Asad Education Foundation · alasadfoundation.org';
  }

  Future<void> _post() async {
    if (!_check()) return;
    final data = AdminScope.read(context);
    setState(() {
      _busy = 'post';
      _progress = 0;
    });
    try {
      // The flyer as a JPG (smaller), like the web admin.
      final jpg = await compute(encodePhotoJpegBytes, (_png!, 2048, 90));
      if (jpg == null) throw 'The flyer could not be prepared.';
      var photoUrl = _photoUrl;
      if (_photoFile != null) {
        photoUrl = await data.uploads.upload(_photoFile!, 'gallery');
        _photoUrl = photoUrl;
        _photoFile = null;
      }
      final url = await data.uploads.upload(
        PickedFile(name: _fileName.replaceAll('.png', '.jpg'), size: jpg.length, mime: 'image/jpeg', bytes: jpg),
        'gallery',
        onProgress: (p) => mounted ? setState(() => _progress = p) : null,
      );
      String itemId = '';
      if (_toSite) itemId = await _toGallery(data, url, photoUrl);
      var told = _toSite ? 'Posted to the gallery, album "$_album".' : '';
      if (_socialOn.isNotEmpty) {
        try {
          final r = await data.api.post('/api/admin/social/post', {
            'media': {'kind': 'image', 'url': url},
            'title': _name.text.trim(),
            'caption': _caption(),
            'platforms': _socialOn.toList(),
            if (itemId.isNotEmpty) 'item': {'collection': 'gallery_photos', 'id': itemId},
          });
          final lines = [
            for (final x in (r['results'] as List? ?? const []))
              if (x is Map)
                '${_social.where((p) => p['id'] == x['id']).firstOrNull?['label'] ?? x['id']}: ${x['ok'] == true ? 'posted' : 'not posted'}${'${x['note'] ?? ''}'.isEmpty ? '' : ' (${x['note']})'}',
          ];
          told = [told, ...lines].where((l) => l.isNotEmpty).join('\n');
        } catch (e) {
          told = [told, 'Social media: ${plainError(e)}'].where((l) => l.isNotEmpty).join('\n');
        }
      }
      if (mounted) toast(context, told);
    } catch (e) {
      if (mounted) toast(context, e is String ? e : plainError(e));
    } finally {
      if (mounted) {
        setState(() {
          _busy = '';
          _progress = null;
        });
      }
    }
  }

  /// Puts the flyer in the gallery (album "Quotes", made if missing). Returns the new item's id.
  Future<String> _toGallery(AdminData data, String url, String photoUrl) async {
    {
      final albums = await data.list('gallery_albums', force: true);
      final album = albums.where((a) => a['title'] == _album).firstOrNull;
      String albumId;
      if (album == null) {
        albumId = await data.api.create('gallery_albums', {'title': _album, 'description': 'Words of our scholars.', 'cover': url, 'status': 'Active', 'photoCount': 0, 'createdAt': serverTime});
        data.invalidate('gallery_albums');
      } else {
        albumId = '${album['id']}';
      }
      final words = _quote.text.replaceAll('*', '').replaceAll(RegExp(r'\s+'), ' ').trim();
      final name = '${_name.text.trim()}: $words';
      final id = await data.api.create('gallery_photos', {
        'url': url,
        'name': name.length > 300 ? name.substring(0, 300) : name,
        'alt': words.length > 140 ? words.substring(0, 140) : words,
        'albumId': albumId,
        'albumTitle': _album,
        'status': 'Published',
        'publishAt': null,
        'createdAt': serverTime,
        'flyer': {
          'kind': '${_chosen['kind'] ?? (_design.startsWith('ramadan') ? 'ramadan' : 'weekly')}',
          'design': _design,
          'mode': _mode,
          'quote': _quote.text,
          'second': _second.text,
          'name': _name.text.trim(),
          'date': _iso(_date),
          'shift': _shift,
          'showDate': _showDate,
          'day': _ramadanDay,
          'photoUrl': photoUrl,
          'zoom': _zoom,
          'dx': _dx,
          'dy': _dy,
        },
      });
      data.invalidate('gallery_photos');
      return id;
    }
  }

  // ---- Screen ---------------------------------------------------------------------------------

  Widget _chips<T>(List<(T, String)> items, T value, void Function(T) on) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final (v, label) in items)
        ChoiceChip(
          label: Text(label),
          selected: v == value,
          selectedColor: Brand.gold.withValues(alpha: 0.18),
          onSelected: (_) {
            setState(() => on(v));
            _changed();
          },
        ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return AdminPage(
        title: 'Quote flyers',
        children: [
          EmptyPanel('On iPhone and iPad, quote flyers open in the web admin.', icon: Icons.format_quote_rounded),
          GoldButton(
            'Open quote flyers',
            icon: Icons.open_in_new_rounded,
            onTap: () => launchUrl(Uri.parse('${AppConfig.siteUrl}/admin/flyers'), webOnlyWindowName: '_blank'),
          ),
        ],
      );
    }
    final modes = _list(_chosen['modes']);
    final sizes = _list(_chosen['sizes']);
    const sizeLabel = {'square': 'Square', 'portrait': 'Instagram (tall)', 'story': 'Status / Story'};
    return Stack(
      children: [
        // The website's drawing page, out of sight.
        Positioned(
          left: 0,
          top: 0,
          width: 2,
          height: 2,
          child: Opacity(opacity: 0.01, child: WebViewWidget(controller: _web)),
        ),
        AdminPage(
          title: 'Quote flyers',
          padBottom: 40,
          children: [
            if (_busy == 'post') LinearProgressIndicator(value: _progress, color: Brand.gold, minHeight: 2),
            if (_pageError != null)
              ErrorPanel(
                _pageError!,
                onRetry: () {
                  setState(() => _pageError = null);
                  _web.reload();
                },
              )
            else if (_designs == null)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator(color: Brand.gold)),
              )
            else ...[
              _preview(),
              const SizedBox(height: 14),
              FormSection(
                title: 'Design',
                icon: Icons.dashboard_customize_outlined,
                children: [
                  _chips([for (final d in _designs!) ('${d['id']}', '${d['label'] ?? d['id']}')], _design, (v) {
                    _design = v;
                    _size = 'auto';
                  }),
                  if (modes.length > 1) ...[
                    const SizedBox(height: 10),
                    _chips([for (final m in modes) (m, m == 'dark' ? 'Dark' : (m == 'light' ? 'Light' : m))], _mode, (v) => _mode = v),
                  ],
                  if (sizes.length > 1) ...[
                    const SizedBox(height: 10),
                    _chips([('auto', 'Automatic'), for (final s in sizes) (s, sizeLabel[s] ?? s)], _size, (v) => _size = v),
                  ],
                ],
              ),
              FormSection(
                title: 'The words',
                icon: Icons.format_quote_rounded,
                note: 'Put *stars* around words to highlight them. A long quote or a translation makes the flyer tall automatically.',
                children: [
                  TextField(
                    controller: _quote,
                    minLines: 3,
                    maxLines: 8,
                    decoration: const InputDecoration(labelText: 'Quote'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _second,
                    minLines: 1,
                    maxLines: 6,
                    decoration: const InputDecoration(labelText: 'Translation (optional)'),
                  ),
                ],
              ),
              FormSection(
                title: 'Who said it',
                icon: Icons.person_outline_rounded,
                children: [
                  if (_people.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [for (final n in _people.keys) ActionChip(label: Text(n), onPressed: () => _choosePerson(n))],
                    ),
                    const SizedBox(height: 10),
                  ],
                  TextField(
                    controller: _name,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: GoldButton(
                          _photoData.isEmpty ? 'Choose a picture' : 'Change the picture',
                          icon: Icons.add_photo_alternate_outlined,
                          outline: true,
                          busy: _busy == 'photo',
                          onTap: _busy.isEmpty ? _pickPhoto : null,
                        ),
                      ),
                    ],
                  ),
                  if ((_people[_name.text.trim()] ?? const []).length > 1) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 56,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: [
                          for (final u in _people[_name.text.trim()]!)
                            GestureDetector(
                              onTap: () => _usePhotoUrl(u),
                              child: Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: ThumbImage(u, size: 56)),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                  if (_photoData.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Icon(Icons.zoom_in_rounded, color: Brand.gold, size: 20),
                        Expanded(
                          child: Slider(value: _zoom, min: 1, max: 2.5, activeColor: Brand.gold, onChanged: (v) => setState(() => _zoom = v), onChangeEnd: (_) => _changed()),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        for (final (icon, x, y) in [
                          (Icons.arrow_back_rounded, -0.06, 0.0),
                          (Icons.arrow_upward_rounded, 0.0, -0.06),
                          (Icons.arrow_downward_rounded, 0.0, 0.06),
                          (Icons.arrow_forward_rounded, 0.06, 0.0),
                        ])
                          IconButton(
                            icon: Icon(icon, color: Brand.brown),
                            onPressed: () {
                              setState(() {
                                _dx = (_dx + x).clamp(-1.0, 1.0);
                                _dy = (_dy + y).clamp(-1.0, 1.0);
                              });
                              _changed();
                            },
                          ),
                      ],
                    ),
                  ],
                ],
              ),
              FormSection(
                title: 'Date',
                icon: Icons.calendar_today_outlined,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          MaterialLocalizations.of(context).formatMediumDate(_date),
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                        ),
                      ),
                      TextButton(
                        onPressed: () async {
                          final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2020), lastDate: DateTime(2100));
                          if (d == null) return;
                          setState(() => _date = d);
                          _changed();
                        },
                        child: const Text('Change'),
                      ),
                    ],
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _showDate,
                    activeThumbColor: Colors.white,
                    activeTrackColor: Brand.gold,
                    title: const Text('Show the date on the flyer'),
                    onChanged: (v) {
                      setState(() => _showDate = v);
                      _changed();
                    },
                  ),
                  const Text('Islamic date', style: TextStyle(fontSize: 12.5, color: Brand.muted)),
                  const SizedBox(height: 6),
                  _chips([(-1, 'One day earlier'), (0, 'As calculated'), (1, 'One day later')], _shift, (v) => _shift = v),
                  if ('${_chosen['kind'] ?? ''}' == 'ramadan' || _design.startsWith('ramadan')) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Expanded(
                          child: Text('Day of Ramadan', style: TextStyle(fontSize: 14, color: Brand.brownDark)),
                        ),
                        DropdownButton<int>(
                          value: _ramadanDay,
                          items: [
                            const DropdownMenuItem(value: 0, child: Text('From the date')),
                            for (var i = 1; i <= 30; i++) DropdownMenuItem(value: i, child: Text('Day $i')),
                          ],
                          onChanged: (v) {
                            setState(() => _ramadanDay = v ?? 0);
                            _changed();
                          },
                        ),
                      ],
                    ),
                  ],
                ],
              ),
              FormSection(
                title: 'Use it',
                icon: Icons.ios_share_rounded,
                children: [
                  GoldButton('Save to phone', icon: Icons.download_rounded, busy: _busy == 'save', onTap: _busy.isEmpty ? _save : null),
                  const SizedBox(height: 10),
                  GoldButton('Share (WhatsApp, Facebook…)', icon: Icons.share_rounded, outline: true, onTap: _busy.isEmpty ? _share : null),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _toSite,
                    activeThumbColor: Colors.white,
                    activeTrackColor: Brand.gold,
                    title: const Text('Website and app'),
                    subtitle: const Text('In the gallery, album "Quotes"'),
                    onChanged: (v) => setState(() => _toSite = v),
                  ),
                  for (final p in _social)
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: _socialOn.contains(p['id']),
                      activeThumbColor: Colors.white,
                      activeTrackColor: Brand.gold,
                      title: Text('${p['label'] ?? p['id']}'),
                      subtitle: p['ready'] == true ? null : Text('${p['note'] ?? 'Not connected yet'}', style: const TextStyle(fontSize: 12)),
                      onChanged: p['ready'] == true ? (v) => setState(() => v ? _socialOn.add('${p['id']}') : _socialOn.remove('${p['id']}')) : null,
                    ),
                  if (_toSite || _socialOn.isNotEmpty)
                    GoldButton(_socialOn.isEmpty ? 'Post to the gallery' : 'Post', icon: Icons.public_rounded, dark: true, busy: _busy == 'post', onTap: _busy.isEmpty ? _post : null),
                ],
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _preview() => Container(
    decoration: BoxDecoration(color: const Color(0xFFF3EEE6), borderRadius: BorderRadius.circular(18)),
    padding: const EdgeInsets.all(10),
    constraints: const BoxConstraints(minHeight: 220),
    child: Stack(
      alignment: Alignment.center,
      children: [
        if (_png != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: Image.memory(_png!, gaplessPlayback: true, fit: BoxFit.contain),
          )
        else if (!_rendering)
          const Text('The flyer appears here', style: TextStyle(color: Brand.muted)),
        if (_rendering) const CircularProgressIndicator(color: Brand.gold),
        if (_problem != null)
          Positioned(
            left: 8,
            right: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xFFB54A2A), borderRadius: BorderRadius.circular(10)),
              child: Text(_problem!, style: const TextStyle(color: Colors.white, fontSize: 12.5)),
            ),
          ),
      ],
    ),
  );
}
