import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ui/theme.dart';
import '../../ui/widgets/lion.dart' show LionPainter;
import '../api.dart';
import '../data.dart';
import '../schema.dart';
import '../uploads.dart';
import '../video_upload.dart' show ChosenVideo, VideoQuality, VideoUploader;
import 'content_screen.dart' show titleOf;
import 'info_sheet.dart' show watDateTime;
import 'kit.dart';
import 'notify_screen.dart';
import 'scope.dart';
import 'video_field.dart';
import '../errors.dart';

/// One form for every content type: the fields come from [CollectionDef].
/// Files are uploaded first, then the item is saved through the website's
/// server (which checks permissions and keeps version history).
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.def, this.id, this.preset});
  final CollectionDef def;
  final String? id;

  /// Starting values for a new item, and a video to upload straight away (from a live).
  final EditorPreset? preset;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

/// What a new item starts with (used by "Save to website" after a live).
class EditorPreset {
  const EditorPreset({this.values = const {}, this.video, this.quality});
  final Map<String, dynamic> values;
  final ChosenVideo? video;
  final VideoQuality? quality;
}

class _EditorScreenState extends State<EditorScreen> {
  CollectionDef get def => widget.def;
  bool get creating => widget.id == null;

  final Map<String, dynamic> _v = {};
  final Map<String, TextEditingController> _text = {};
  final Map<String, PickedFile> _files = {};
  final Map<String, List<PickedFile>> _batch = {};
  final Map<String, List<Map<String, dynamic>>> _parents = {};
  double? _progress;
  String _progressLabel = '';
  bool _loading = true;
  bool _saving = false;
  String? _error;
  String _status = 'Published';
  DateTime? _publishAt;
  bool _notify = false;

  /// When app users were last told about this item (set by the website after a send).
  DateTime? _notifiedAt;
  bool _videoBusy = false;

  /// Notification title and message: filled in from the item; typing here replaces them.
  final _pushTitle = TextEditingController();
  final _pushBody = TextEditingController();

  /// An older video or episode that still plays from YouTube (no new YouTube links: owner, 22 Dec).
  bool _ytLegacy = false;

  /// The item's status when the form opened, and whether the notify switch was touched.
  String _origStatus = '';
  bool _notifyTouched = false;

  /// What the form held when it opened, to ask before leaving with unsaved changes.
  String _snap = '';
  String _snapshot() => [_v.toString(), for (final e in _text.entries) '${e.key}=${e.value.text}', _files.keys.join(','), _batch.keys.join(','), _status, '$_publishAt'].join('|');
  bool get _dirty => !_loading && _error == null && _snap.isNotEmpty && _snapshot() != _snap;

  /// Typing is kept on the phone every few seconds, so a crash, a call or a flat battery never
  /// loses it; the next time this form opens, it offers to bring it back.
  Timer? _keepTimer;
  String _kept = '';
  String get _draftKey => 'editor_draft:${def.id}:${widget.id ?? 'new'}';
  String _texts() => jsonEncode({for (final e in _text.entries) e.key: e.value.text});

  Future<void> _keep() async {
    if (!_dirty || _saving) return;
    final t = _texts();
    if (t == _kept) return;
    _kept = t;
    try {
      await (await SharedPreferences.getInstance()).setString(_draftKey, jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'texts': jsonDecode(t)}));
    } catch (_) {}
  }

  Future<void> _dropKept() async {
    _keepTimer?.cancel();
    try {
      await (await SharedPreferences.getInstance()).remove(_draftKey);
    } catch (_) {}
  }

  Future<void> _offerKept() async {
    Map<String, dynamic>? d;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_draftKey);
      if (raw != null) d = (jsonDecode(raw) as Map).cast<String, dynamic>();
    } catch (_) {}
    final texts = d?['texts'] is Map ? (d!['texts'] as Map).cast<String, dynamic>() : null;
    if (texts == null || !mounted) return;
    final differs = texts.entries.any((e) => _text[e.key] != null && _text[e.key]!.text != '${e.value}');
    if (!differs) return _dropKept();
    final at = DateTime.fromMillisecondsSinceEpoch((d!['at'] as num?)?.toInt() ?? 0);
    final yes = await confirm(
      context,
      title: 'Bring back your unsaved writing?',
      message: 'This form was left without saving on ${watDateTime(at)}. Bring back what you typed then?',
      action: 'Bring it back',
    );
    if (!mounted) return;
    if (!yes) return _dropKept();
    setState(() {
      texts.forEach((k, v) => _text[k]?.text = '$v');
    });
    _kept = _texts();
    toast(context, 'Your writing is back. Save when you are ready.');
  }

  static const _groups = {'audio_series', 'video_playlists', 'podcast_shows', 'ebook_collections', 'gallery_albums', 'gallery_photos'};

  bool get _hasVideo => def.fields.any((f) => f.type == F.video);

  static const _textTypes = {F.text, F.multiline, F.markdown, F.number, F.youtube, F.tags};

  @override
  void initState() {
    super.initState();
    // On for new content; off for groups and photos, and when editing (agreed with the website).
    _notify = creating && pushPresetFor(def.id) != null && !_groups.contains(def.id);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _keepTimer?.cancel();
    for (final c in _text.values) {
      c.dispose();
    }
    _pushTitle.dispose();
    _pushBody.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final data = AdminScope.read(context);
    try {
      Map<String, dynamic> doc = {};
      if (!creating) {
        doc = await data.doc('${def.id}/${widget.id}') ?? (def.settings ? <String, dynamic>{} : throw 'This item no longer exists.');
        final bank = doc['bankDetails'];
        if (bank is Map) doc.addAll(bank.cast<String, dynamic>());
      }
      for (final f in def.fields) {
        var value = creating ? (widget.preset?.values[f.key] ?? f.initial) : _read(doc, f.key);
        if (value == null && def.settings) value = f.initial;
        if (creating && f.type == F.date) value = _ymd(DateTime.now());
        if (value is DateTime && f.type == F.date) value = _ymd(value);
        if (f.type == F.tags && value is List) value = value.join(', ');
        if (f.type == F.multiSelect) value = value is List ? value.map((e) => '$e').toList() : <String>[];
        if (f.type == F.video) value = value is Map ? value.cast<String, dynamic>() : null;
        _v[f.key] = value;
        if (_textTypes.contains(f.type)) _text[f.key] = TextEditingController(text: value == null ? '' : '$value');
        if (f.relationTitleKey.isNotEmpty) _v[f.relationTitleKey] = doc[f.relationTitleKey];
      }
      // Keep file details the form doesn't show (file name, size...).
      for (final k in ['fileName', 'fileSize', 'fileFormat']) {
        if (doc.containsKey(k)) _v[k] = doc[k];
      }
      if (_hasVideo) {
        _v['thumbnail'] = '${doc['thumbnail'] ?? ''}';
        if (doc['thumbnailFromVideo'] == true) _autoCover = '${doc['thumbnail'] ?? ''}';
      }
      _ytLegacy = !creating && '${doc['url'] ?? ''}'.trim().isNotEmpty && def.fields.any((f) => f.type == F.youtube);
      if (def.publish) {
        _status = creating ? 'Published' : '${doc['status'] ?? 'Published'}';
        if (!['Published', 'Draft', 'Scheduled'].contains(_status)) _status = 'Published';
        _publishAt = asDate(doc['publishAt'])?.toLocal();
      }
      for (final f in def.fields.where((f) => f.type == F.relation)) {
        _parents[f.relation] = await data.list(f.relation).catchError((_) => <Map<String, dynamic>>[]);
      }
      _origStatus = creating ? '' : _status;
      // "Notify app users" starts as on the website: on for new things, on for a draft's first
      // publication, and as planned for a scheduled item.
      if (pushPresetFor(def.id) != null) {
        final planned = doc['notifyOnPublish'] is Map ? (doc['notifyOnPublish'] as Map).cast<String, dynamic>() : null;
        _notifiedAt = asDate(doc['notifiedAt'])?.toLocal();
        if (!creating && _status == 'Scheduled') {
          _notify = planned != null;
          if (planned != null) {
            _pushTitle.text = '${planned['title'] ?? ''}';
            _pushBody.text = '${planned['body'] ?? ''}';
          }
        } else {
          _notify = !_groups.contains(def.id) && (creating || _origStatus == 'Draft') && _notifiedAt == null;
        }
      }
      if (mounted) {
        setState(() => _loading = false);
        _snap = _snapshot();
        await _offerKept();
        _keepTimer = Timer.periodic(const Duration(seconds: 4), (_) => _keep());
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = plainError(e);
          _loading = false;
        });
      }
    }
  }

  static Object? _read(Map<String, dynamic> doc, String key) {
    Object? cur = doc;
    for (final part in key.split('.')) {
      if (cur is Map) {
        cur = cur[part];
      } else {
        return null;
      }
    }
    return cur;
  }

  /// {"hero.headline": x} -> {"hero": {"headline": x}}
  static Map<String, dynamic> _nest(Map<String, dynamic> flat) {
    final out = <String, dynamic>{};
    flat.forEach((k, v) {
      final parts = k.split('.');
      var m = out;
      for (final p in parts.take(parts.length - 1)) {
        m = (m[p] ??= <String, dynamic>{}) as Map<String, dynamic>;
      }
      m[parts.last] = v;
    });
    return out;
  }

  static String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  String _str(String key) => _text[key]?.text.trim() ?? '${_v[key] ?? ''}';

  /// Several audio files chosen at once: one track each, titled from its file name.
  bool get _audioBatch => def.fields.any((f) => f.type == F.audio && (_batch[f.key]?.length ?? 0) > 1);

  bool _has(FieldDef f) {
    if (f.type == F.video) return _v[f.key] is Map;
    if (f.key == 'title' && _audioBatch) return true;
    if (f.isUpload) return _files.containsKey(f.key) || (_batch[f.key]?.isNotEmpty ?? false) || '${_v[f.key] ?? ''}'.isNotEmpty;
    return _str(f.key).isNotEmpty;
  }

  Future<void> _save({bool draft = false}) async {
    final data = AdminScope.read(context);
    FocusScope.of(context).unfocus();
    if (_videoBusy) {
      toast(context, 'Please wait until the video has finished uploading.');
      return;
    }
    for (final f in def.fields) {
      if (f.required && !_has(f)) {
        toast(context, '${f.label} is required.');
        return;
      }
    }
    final status = draft ? 'Draft' : _status;
    if (def.settings && _v['maintenanceMode'] == true) {
      final ok = await confirm(
        context,
        title: 'Put the public website in maintenance mode?',
        message: 'Visitors will see a "We\u2019ll be right back" page instead of the website. The Admin stays available.',
        action: 'Save',
        danger: true,
      );
      if (!ok || !mounted) return;
    }
    if (def.publish && status == 'Scheduled' && (_publishAt == null || _publishAt!.isBefore(DateTime.now()))) {
      toast(context, 'Choose a future date and time to publish.');
      return;
    }
    setState(() => _saving = true);
    try {
      final payload = <String, dynamic>{};
      for (final f in def.fields) {
        if (f.isUpload) continue;
        if (f.type == F.video) {
          payload[f.key] = _v[f.key] is Map ? _v[f.key] : null;
          continue;
        }
        if (_text.containsKey(f.key)) {
          payload[f.key] = _text[f.key]!.text.trim();
        } else {
          payload[f.key] = _v[f.key] ?? '';
        }
        if (f.relationTitleKey.isNotEmpty) payload[f.relationTitleKey] = _v[f.relationTitleKey] ?? '';
      }
      for (final k in ['fileName', 'fileSize', 'fileFormat']) {
        if (_v.containsKey(k)) payload[k] = _v[k];
      }
      if (_hasVideo) {
        payload['thumbnail'] = _v['thumbnail'] ?? '';
        payload['thumbnailFromVideo'] = _files['thumbnail'] == null && _autoCover.isNotEmpty && payload['thumbnail'] == _autoCover;
      }
      if (def.publish) {
        payload['status'] = status;
        payload['publishAt'] = status == 'Scheduled' ? ts(_publishAt!) : null;
      }

      // Upload new files (one at a time, with progress).
      final batchField = def.fields.where((f) => _batch[f.key]?.isNotEmpty ?? false).firstOrNull;
      for (final f in def.fields.where((f) => f.isUpload)) {
        final file = _files[f.key];
        if (file == null) {
          payload[f.key] = _v[f.key] ?? '';
          continue;
        }
        payload[f.key] = await _upload(data, f, file);
        f.onFile?.call(file, payload);
      }
      def.beforeSave?.call(payload, creating);
      if (creating && !def.settings) payload.addAll(def.onCreate);

      // The notification (website PR 22): sent now when published, or saved with a scheduled item
      // and sent by the website when it goes live.
      final preset = pushPresetFor(def.id);
      Map<String, dynamic>? push;
      if (preset != null && _notify && status != 'Draft' && data.can('push.send')) {
        final m = preset.message({...payload, 'id': widget.id ?? ''}, def);
        final img = '${m['image'] ?? ''}';
        push = {
          'title': _pushTitle.text.trim().isEmpty ? m['title'] : _pushTitle.text.trim(),
          'body': _pushBody.text.trim().isEmpty ? m['body'] : _pushBody.text.trim(),
          'image': img.startsWith('https://') ? img : '',
        };
      }
      if (def.publish && preset != null) payload['notifyOnPublish'] = status == 'Scheduled' ? push : null;

      String id = widget.id ?? '';
      if (batchField != null && creating) {
        // Gallery: one item per chosen photo.
        final files = _batch[batchField.key]!;
        for (var i = 0; i < files.length; i++) {
          final url = await _upload(data, batchField, files[i], index: i + 1, total: files.length);
          // One notification for the whole batch, about the first photo (as on the website).
          if (i == 0 && push != null && batchField.type == F.image) push['image'] = url;
          final planned = i == 0 && status == 'Scheduled' ? push : null;
          final audio = batchField.type == F.audio;
          final each = <String, dynamic>{...payload, batchField.key: url};
          if (audio) {
            // Each track takes its title from its file name (plus file name and size).
            each['title'] = '';
            batchField.onFile?.call(files[i], each);
          } else {
            each['name'] = files[i].name;
          }
          final newId = await data.api.create(def.id, {...each, 'createdAt': serverTime, if (payload.containsKey('notifyOnPublish')) 'notifyOnPublish': planned});
          if (i == 0) {
            id = newId;
            payload[batchField.key] = url;
          }
        }
      } else if (def.settings) {
        await data.api.set('${def.id}/$id', {..._nest(payload), 'updatedAt': serverTime}, merge: true);
      } else if (creating) {
        id = await data.api.create(def.id, {...payload, 'createdAt': serverTime});
      } else {
        await data.api.update('${def.id}/$id', payload);
      }

      // Send now (the website works out the page and remembers when it was sent).
      var told = '';
      if (push != null && status == 'Published' && id.isNotEmpty) {
        try {
          await data.api.post('/api/admin/push', {
            ...push,
            'item': {'collection': def.id, 'id': id},
          });
          told = ' App users have been notified.';
        } catch (e) {
          told = ' But the notification was not sent: ${plainError(e)} You can send it from App notifications.';
        }
      } else if (push != null && status == 'Scheduled') {
        told = ' App users will be notified at that time.';
      }
      data.invalidate(def.id);
      if (_hasVideo) await VideoUploader.clearRecord();
      await _dropKept();
      if (!mounted) return;
      // As on the website: a confirmation, with "Add another" for new items.
      _saving = false;
      final again = await _savedSheet(status, told);
      if (!mounted) return;
      if (again) {
        Navigator.pushReplacement(context, MaterialPageRoute(builder: (_) => EditorScreen(def: def)));
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) toast(context, e is String ? e : plainError(e));
    } finally {
      if (mounted) {
        setState(() {
          _saving = false;
          _progress = null;
        });
      }
    }
  }

  Future<bool> _savedSheet(String status, String told) async {
    final name = def.label;
    final (title, text) = switch (status) {
      _ when def.settings => ('Changes saved', 'The website is up to date.'),
      'Draft' => ('Draft saved', 'Only administrators can see it for now.'),
      'Scheduled' => ('$name scheduled', 'It goes live by itself at the time you chose.$told'),
      _ when !creating => ('Changes saved', 'It is up to date on the website and in the app.$told'),
      _ => ('$name published', 'It is now on the website and in the app.$told'),
    };
    final r = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      isDismissible: false,
      enableDrag: false,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 12, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 22),
              const IconBubble(Icons.check_rounded, size: 60),
              const SizedBox(height: 14),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontFamily: 'Agency', fontSize: 26, fontWeight: FontWeight.w700, color: Brand.brownDark),
              ),
              const SizedBox(height: 6),
              Text(
                text,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: Brand.muted, height: 1.45),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 52,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          backgroundColor: Brand.sand,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                        ),
                        onPressed: () => Navigator.pop(c, true),
                        child: const Text(
                          'Add another',
                          style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                  if (creating && !def.settings) const SizedBox(width: 10),
                  Expanded(child: GoldButton('Done', onTap: () => Navigator.pop(c, false))),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return r ?? false;
  }

  Future<String> _upload(AdminData data, FieldDef f, PickedFile file, {int index = 0, int total = 0}) async {
    setState(() {
      _progress = 0;
      _progressLabel = total > 1 ? 'Uploading $index of $total' : 'Uploading ${file.name}';
    });
    return data.uploads.upload(
      file,
      f.folder,
      attachment: f.type == F.audio,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );
  }

  Future<void> _pick(FieldDef f) async {
    try {
      final batch = creating && ((def.batchImage && f.type == F.image) || f.type == F.audio);
      final files = await Uploads.pick(
        f.pickKind,
        multiple: batch,
        onPrepare: (label, p) {
          if (!mounted) return;
          setState(() {
            if (label.isEmpty) {
              _progress = null;
            } else {
              _progressLabel = label;
              _progress = p ?? 0;
            }
          });
        },
      );
      if (files.isEmpty) return;
      setState(() {
        if (batch && (f.type == F.image || files.length > 1)) {
          _batch[f.key] = files;
          _files.remove(f.key);
        } else {
          _batch.remove(f.key);
          _files[f.key] = files.first;
          final probe = <String, dynamic>{'title': _str('title')};
          f.onFile?.call(files.first, probe);
          if (_text.containsKey('title') && _text['title']!.text.trim().isEmpty && '${probe['title'] ?? ''}'.isNotEmpty) _text['title']!.text = '${probe['title']}';
        }
      });
    } on UploadException catch (e) {
      if (mounted) toast(context, e.message);
    } catch (e) {
      if (mounted) toast(context, 'Could not open the file: ${plainError(e)}');
    } finally {
      if (mounted && _progress != null && !_saving) setState(() => _progress = null);
    }
  }

  Future<void> _delete() async {
    final data = AdminScope.read(context);
    final ok = await confirm(
      context,
      title: 'Delete this ${def.label.toLowerCase()}?',
      message: const {'team_members', 'leadership_members'}.contains(def.id) ? 'This cannot be undone.' : 'It moves to the Trash, where it can be restored for 30 days.',
      action: 'Delete',
      danger: true,
    );
    if (!ok) return;
    try {
      await data.api.delete('${def.id}/${widget.id}');
      data.invalidate(def.id);
      if (mounted) {
        toast(context, 'Moved to Trash.');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final canWrite = data.can(def.writeCap);
    final title = def.settings ? def.label : (creating ? 'New ${def.label.toLowerCase()}' : 'Edit ${def.label.toLowerCase()}');
    return PopScope(
      // Back and Close ask first while a video uploads or when there are unsaved changes (as on the website).
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        var leave = true;
        if (_videoBusy) {
          leave = await confirm(context, title: 'Stop the video upload?', message: 'The video is still being prepared or uploaded. Leaving stops it.', action: 'Leave', danger: true);
        } else if (_dirty) {
          leave = await confirm(
            context,
            title: 'Leave without saving?',
            message: 'Your changes are not on the website. What you typed stays on this phone, and you can bring it back the next time you open this.',
            action: 'Leave',
            danger: true,
          );
          if (leave) await _keep();
        }
        if (leave && context.mounted) {
          if (_videoBusy) setState(() => _videoBusy = false);
          Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: Brand.sand,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Row(
                  children: [
                    RoundButton(icon: Icons.close_rounded, tooltip: 'Close', onTap: () => Navigator.maybePop(context)),
                    Expanded(
                      child: Text(
                        title,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16, color: Brand.brownDark),
                      ),
                    ),
                    if (!creating && !def.settings && canWrite && !_loading && _error == null)
                      PopupMenuButton<String>(
                        color: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        icon: const Icon(Icons.more_horiz_rounded, color: Brand.brownDark),
                        onSelected: (v) {
                          if (v == 'delete') _delete();
                          if (v == 'history') pushFull(context, _HistoryScreen(def: def, id: widget.id!)).then((r) => r == true ? _reload() : null);
                        },
                        itemBuilder: (_) => [
                          if (def.publish) const PopupMenuItem(value: 'history', child: Text('Version history')),
                          const PopupMenuItem(
                            value: 'delete',
                            child: Text('Delete', style: TextStyle(color: Color(0xFFB54A2A))),
                          ),
                        ],
                      )
                    else
                      const SizedBox(width: 44),
                  ],
                ),
              ),
              Expanded(child: _body(canWrite)),
              if (!_loading && _error == null && canWrite) ListenableBuilder(listenable: Listenable.merge(_text.values.toList()), builder: (_, _) => _bottomBar()),
            ],
          ),
        ),
      ),
    );
  }

  void _reload() {
    setState(() {
      _loading = true;
      _files.clear();
    });
    _load();
  }

  Widget _body(bool canWrite) {
    if (_loading) return const Padding(padding: EdgeInsets.all(20), child: SkeletonCard(rows: 5));
    if (_error != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: ErrorPanel(_error!, onRetry: _reload),
      );
    }
    // New YouTube links are no longer offered; an older item keeps its link (shown read-only).
    final fields = def.fields.where((f) => f.type != F.youtube || _ytLegacy).toList();
    final children = <Widget>[];
    if (!canWrite) {
      children.add(
        Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(color: const Color(0xFFFDF0DE), borderRadius: BorderRadius.circular(16)),
          child: const Row(
            children: [
              Icon(Icons.lock_outline_rounded, size: 18, color: Color(0xFFB86600)),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'View only. Only Super Admins can change this.',
                  style: TextStyle(color: Color(0xFFB86600), fontWeight: FontWeight.w700, fontSize: 12.5),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_progress != null) children.add(_progressCard());
    // Sections in the website's order: file, details, cover, when, organise, publish, notify, search.
    final groups = <String, List<FieldDef>>{};
    for (final f in fields) {
      groups.putIfAbsent(_sectionOf(f), () => []).add(f);
    }
    List<Widget> rows(List<FieldDef> list) {
      final out = <Widget>[];
      for (var i = 0; i < list.length; i++) {
        final f = list[i];
        if (out.isNotEmpty) out.add(const SizedBox(height: 14));
        if (f.half && i + 1 < list.length && list[i + 1].half && !_segmented(f) && !_segmented(list[i + 1])) {
          out.add(
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: _field(f, canWrite)),
                const SizedBox(width: 10),
                Expanded(child: _field(list[i + 1], canWrite)),
              ],
            ),
          );
          i++;
        } else {
          out.add(_field(f, canWrite));
        }
      }
      return out;
    }

    Widget? section(String key) {
      final list = groups[key];
      if (list == null || list.isEmpty) return null;
      final (title, icon, note) = _sectionHead(key, list);
      return FormSection(title: title, icon: icon, note: note, children: rows(list));
    }

    for (final k in ['file', 'details', 'listen', 'cover', 'when', 'organise']) {
      final w = section(k);
      if (w != null) children.add(w);
    }
    if (def.publish) children.add(_publishing(canWrite));
    final preset = pushPresetFor(def.id);
    if (preset != null && canWrite && AdminScope.read(context).can('push.send')) {
      final t = _text[def.titleField];
      children.add(t == null ? _notifyCard(preset) : ListenableBuilder(listenable: t, builder: (_, _) => _notifyCard(preset)));
      children.add(const SizedBox(height: 14));
    }
    final seo = section('search');
    if (seo != null) children.add(seo);
    return ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 30), children: children);
  }

  /// Fields shown inside section cards, so a file field needs no label of its own.
  bool get _sectioned => !def.settings;

  bool get _hasFile => def.fields.any((f) => f.type == F.video || f.type == F.audio || f.type == F.pdf);

  bool _segmented(FieldDef f) =>
      f.type == F.select && f.options.isNotEmpty && f.options.length <= 3 && f.options.every((o) => o.length <= 12) && (('${_v[f.key] ?? ''}').isEmpty || f.options.contains('${_v[f.key]}'));

  String _sectionOf(FieldDef f) {
    if (def.settings) return 'details';
    if (f.key.startsWith('seo')) return 'search';
    switch (f.type) {
      case F.audio when def.fields.any((x) => x.type == F.video):
        return 'listen';
      case F.video || F.audio || F.pdf || F.youtube:
        return 'file';
      case F.image:
        return _hasFile
            ? 'cover'
            : (def.fields.where((x) => x.type == F.image).length == 1 && f.key != 'cover' && f.key != 'coverImage' && f.key != 'featuredImage' && f.key != 'coverUrl' ? 'file' : 'cover');
      case F.time:
        return 'when';
      case F.date when f.key == 'eventDate':
        return 'when';
      case F.select || F.relation || F.date || F.tags || F.multiSelect:
        return 'organise';
      default:
        return f.key == 'author' || f.key == 'imageAlt' ? 'organise' : 'details';
    }
  }

  (String, IconData, String?) _sectionHead(String key, List<FieldDef> list) => switch (key) {
    'file' => switch (list.first.type) {
      F.video || F.youtube => ('Video', Icons.movie_outlined, null),
      F.audio => ('Audio', Icons.graphic_eq_rounded, null),
      F.pdf => ('File', Icons.picture_as_pdf_outlined, null),
      _ => ('Photo', Icons.image_outlined, null),
    },
    'cover' =>
      def.fields.any((f) => f.type == F.video)
          ? ('Cover picture', Icons.image_outlined, "Taken from the video if you don't choose one.")
          : (_hasFile ? 'Cover picture' : 'Picture', Icons.image_outlined, null),
    'listen' => ('Audio version', Icons.mic_none_rounded, 'Optional. For people who prefer to listen.'),
    'when' => ('When', Icons.calendar_today_outlined, null),
    'organise' => ('Organise', Icons.folder_open_outlined, null),
    'search' => ('Search and sharing', Icons.search_rounded, 'Optional. For Google and WhatsApp.'),
    _ => (def.settings ? def.label : 'Details', Icons.description_outlined, null),
  };

  bool _editPush = false;

  /// The cover taken from the video in this session, so removing a chosen cover goes back to it.
  String _autoCover = '';
  int _autoCoverToken = 0;

  /// A video's cover: big, with "From the video" when it was made automatically (as on the website).
  Widget _videoCover(FieldDef f, bool enabled) {
    final pending = _files[f.key];
    final current = '${_v[f.key] ?? ''}';
    final fromVideo = pending == null && current.isNotEmpty && current == _autoCover;
    final making = pending == null && current.isEmpty && _v['videoFile'] is Map && _videoBusy;
    if (pending == null && current.isEmpty) {
      if (making) {
        return AspectRatio(
          aspectRatio: 16 / 9,
          child: Container(
            decoration: BoxDecoration(color: const Color(0xFFF8F6F2), borderRadius: BorderRadius.circular(16)),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Brand.gold)),
                SizedBox(height: 8),
                Text('Taking a picture from the video', style: TextStyle(fontSize: 12, color: Brand.muted)),
              ],
            ),
          ),
        );
      }
      return DropArea(icon: Icons.add_photo_alternate_outlined, title: 'Choose a picture', onTap: enabled && !_saving ? () => _pick(f) : null);
    }
    final canRevert = !fromVideo && _v['videoFile'] is Map;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          fit: StackFit.expand,
          children: [
            pending != null ? Image.file(pending.file, fit: BoxFit.cover) : CoverImage(current),
            if (fromVideo)
              Positioned(
                left: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: const Color(0xCC2B1D0D), borderRadius: BorderRadius.circular(20)),
                  child: const Text(
                    'From the video',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
              ),
            if (enabled)
              Positioned(
                right: 8,
                bottom: 8,
                child: Row(
                  children: [
                    _CoverButton(icon: Icons.sync_rounded, label: 'Change', onTap: _saving ? null : () => _pick(f)),
                    if (canRevert) ...[
                      const SizedBox(width: 6),
                      _CoverButton(
                        icon: Icons.close_rounded,
                        tooltip: 'Remove the picture',
                        onTap: _saving
                            ? null
                            : () => setState(() {
                                // Back to the picture from the video (made again if needed), as on the website.
                                _files.remove(f.key);
                                if (_autoCover.isNotEmpty) {
                                  _v[f.key] = _autoCover;
                                } else {
                                  _v[f.key] = '';
                                  _autoCoverToken++;
                                }
                              }),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// "Notify app users", worded and coloured like the website's Admin.
  Widget _notifyCard(PushPreset preset) {
    final title = _str(def.titleField).isEmpty ? 'The title appears here' : _str(def.titleField);
    final auto = preset.message({..._v, def.titleField: title, 'id': widget.id ?? ''}, def);
    final msg = {'title': _pushTitle.text.trim().isEmpty ? auto['title'] : _pushTitle.text.trim(), 'body': _pushBody.text.trim().isEmpty ? auto['body'] : _pushBody.text.trim()};
    final draft = _status == 'Draft' && def.publish;
    final on = _notify && !draft;
    final sub = draft
        ? 'Not for drafts. You can notify when you publish.'
        : _status == 'Scheduled'
        ? 'Sent to everyone when it goes live.'
        : 'Sent to everyone as soon as you ${creating || _origStatus == 'Draft' || _origStatus == 'Scheduled' ? 'publish' : 'save'}.';
    final fg = on ? Colors.white : Brand.brownDark;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: on ? Brand.brownDark : Colors.white, borderRadius: BorderRadius.circular(22)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: on ? Colors.white.withValues(alpha: 0.08) : const Color(0xFFFBF3E7), shape: BoxShape.circle),
                child: const Icon(Icons.notifications_active_outlined, size: 20, color: Brand.gold),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Notify app users',
                      style: TextStyle(fontFamily: 'Agency', fontSize: 21, fontWeight: FontWeight.w700, color: fg),
                    ),
                    Text(sub, style: TextStyle(fontSize: 12, color: on ? Colors.white.withValues(alpha: 0.7) : Brand.muted)),
                  ],
                ),
              ),
              Switch(
                value: on,
                activeThumbColor: Colors.white,
                activeTrackColor: Brand.gold,
                onChanged: draft
                    ? null
                    : (v) => setState(() {
                        _notify = v;
                        _notifyTouched = true;
                      }),
              ),
            ],
          ),
          if (_notifiedAt != null)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                'Users were last notified on ${watDateTime(_notifiedAt!)}.${on ? ' They will get another notification.' : ''}',
                style: TextStyle(fontSize: 12, color: on ? const Color(0xFFF0A64A) : Brand.muted),
              ),
            ),
          AnimatedSize(
            duration: const Duration(milliseconds: 200),
            alignment: Alignment.topCenter,
            child: !on
                ? const SizedBox(width: double.infinity)
                : Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                    child: _editPush
                        ? Column(
                            children: [
                              _pushInput('Title', _pushTitle, '${auto['title']}', pushLimits.title),
                              const SizedBox(height: 8),
                              _pushInput('Message', _pushBody, '${auto['body']}', pushLimits.body, lines: 2),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: () => setState(() => _editPush = false),
                                  child: const Text(
                                    'Done',
                                    style: TextStyle(color: Brand.gold, fontWeight: FontWeight.w700),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : GestureDetector(
                            onTap: () => setState(() => _editPush = true),
                            child: Column(
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      padding: const EdgeInsets.all(5),
                                      decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle),
                                      child: CustomPaint(
                                        painter: LionPainter(draw: 1, fill: 1, fillColor: Colors.white, strokeColor: Colors.white),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text('Al-Asad · now', style: TextStyle(fontSize: 10.5, color: Brand.muted)),
                                          const SizedBox(height: 2),
                                          Text(
                                            '${msg['title']}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.brownDark),
                                          ),
                                          if ('${msg['body']}'.isNotEmpty)
                                            Text(
                                              '${msg['body']}',
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 12, color: Brand.muted, height: 1.3),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'Tap to change the text',
                                  style: TextStyle(fontSize: 12, color: Brand.gold, fontWeight: FontWeight.w700),
                                ),
                              ],
                            ),
                          ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _pushInput(String label, TextEditingController c, String auto, int max, {int lines = 1}) => TextField(
    controller: c,
    maxLength: max,
    minLines: lines,
    maxLines: lines + 1,
    onChanged: (_) => setState(() {}),
    style: const TextStyle(fontSize: 13.5, color: Brand.brownDark),
    decoration: InputDecoration(
      isDense: true,
      labelText: label,
      hintText: auto.isEmpty ? 'Optional' : auto,
      floatingLabelBehavior: FloatingLabelBehavior.always,
      filled: true,
      fillColor: Colors.white,
      counterStyle: const TextStyle(fontSize: 10.5, color: Brand.muted),
      contentPadding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Brand.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Brand.line),
      ),
    ),
  );

  Widget _progressCard() {
    final p = (_progress ?? 0).clamp(0.0, 1.0);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: Brand.brownDark, borderRadius: BorderRadius.circular(24)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBubble(Icons.cloud_upload_outlined, dark: true),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _progressLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Brand.sand, fontWeight: FontWeight.w700, fontSize: 13.5),
                    ),
                    Text('${(p * 100).round()}%', style: TextStyle(color: Brand.sand.withValues(alpha: 0.6), fontSize: 11.5)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: p, minHeight: 6, color: Brand.gold, backgroundColor: Brand.sand.withValues(alpha: 0.15)),
          ),
          const SizedBox(height: 8),
          Text('Keeps uploading if you switch apps', style: TextStyle(color: Brand.sand.withValues(alpha: 0.5), fontSize: 11)),
        ],
      ),
    );
  }

  Widget _field(FieldDef f, bool enabled) {
    switch (f.type) {
      case F.youtube when _ytLegacy && _v['videoFile'] == null:
        return _Box(
          child: Row(
            children: [
              const IconBubble(Icons.smart_display_outlined, size: 40),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Plays from YouTube',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark),
                    ),
                    Text(
                      'Until you upload the video file above. ${_str(f.key)}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: Brand.muted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      case F.youtube when _ytLegacy:
        return _Box(
          child: const Text('Visitors now watch the uploaded video instead of YouTube.', style: TextStyle(fontSize: 12, color: Brand.muted)),
        );
      case F.text:
      case F.number:
      case F.youtube:
      case F.tags:
      case F.multiline:
      case F.markdown:
        final multi = f.type == F.multiline || f.type == F.markdown;
        return _Box(
          label: f.label,
          required: f.required,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _text.putIfAbsent(f.key, () => TextEditingController(text: '${_v[f.key] ?? ''}')),
                builder: (context, v, _) {
                  // Arabic: right to left; Amiri for long text, Tajawal for short lines (owner's rule).
                  final ar = RegExp(r'[\u0600-\u06FF]').hasMatch(v.text);
                  return TextField(
                    controller: _text[f.key],
                    enabled: enabled,
                    keyboardType: f.type == F.number ? TextInputType.number : (f.type == F.youtube ? TextInputType.url : (multi ? TextInputType.multiline : TextInputType.text)),
                    minLines: f.type == F.markdown ? 8 : (multi ? 3 : 1),
                    maxLines: multi ? null : 1,
                    textCapitalization: f.type == F.youtube ? TextCapitalization.none : TextCapitalization.sentences,
                    textDirection: ar ? TextDirection.rtl : null,
                    style: ar
                        ? (multi
                              ? const TextStyle(fontFamily: 'Amiri', fontSize: 17, height: 1.8, color: Brand.brownDark)
                              : const TextStyle(fontFamily: 'Tajawal', fontSize: 15, height: 1.4, color: Brand.brownDark))
                        : const TextStyle(fontSize: 15, color: Brand.brownDark, height: 1.4),
                    decoration: InputDecoration(
                      isDense: true,
                      border: InputBorder.none,
                      hintText: f.hint.isNotEmpty ? f.hint : (f.type == F.markdown ? 'Write here. **bold**, *italic*, # headings and - lists work.' : null),
                      hintStyle: const TextStyle(color: Color(0xFFBCAE9A), fontSize: 14),
                      contentPadding: EdgeInsets.zero,
                    ),
                  );
                },
              ),
            ],
          ),
        );
      case F.select:
        final opts = [...f.options];
        final cur = '${_v[f.key] ?? ''}';
        if (cur.isNotEmpty && !opts.contains(cur)) opts.insert(0, cur);
        if (_segmented(f)) {
          return _Box(
            label: f.label,
            required: f.required,
            plain: true,
            child: Segmented(options: [for (final o in opts) (o, o, null)], value: cur, enabled: enabled, onChanged: (v) => setState(() => _v[f.key] = v)),
          );
        }
        return _Tap(
          label: f.label,
          value: cur.isEmpty ? 'Choose' : cur,
          enabled: enabled,
          onTap: () async {
            final v = await _choose(f.label, opts, cur);
            if (v != null) setState(() => _v[f.key] = v);
          },
        );
      case F.relation:
        final parents = _parents[f.relation] ?? const [];
        final pDef = collections[f.relation];
        String label(Map<String, dynamic> d) => pDef == null ? '${d['title'] ?? ''}' : titleOf(pDef, d);
        final cur = '${_v[f.key] ?? ''}';
        final shown = f.relationById ? (parents.where((d) => d['id'] == cur).map(label).firstOrNull ?? '${_v[f.relationTitleKey] ?? ''}') : cur;
        return _Tap(
          label: f.label,
          value: shown.isEmpty || shown == 'Stream' ? f.hint : shown,
          muted: shown.isEmpty,
          enabled: enabled,
          onTap: () async {
            final names = [f.hint, ...parents.map(label)];
            final v = await _choose(f.label, names, shown.isEmpty ? f.hint : shown);
            if (v == null) return;
            setState(() {
              if (v == f.hint) {
                _v[f.key] = '';
                if (f.relationTitleKey.isNotEmpty) _v[f.relationTitleKey] = '';
              } else if (f.relationById) {
                final p = parents.firstWhere((d) => label(d) == v);
                _v[f.key] = p['id'];
                _v[f.relationTitleKey] = v;
              } else {
                _v[f.key] = v;
              }
            });
          },
        );
      case F.date:
        final cur = '${_v[f.key] ?? ''}';
        return _Tap(
          label: f.label,
          value: cur.isEmpty ? 'Choose' : cur,
          icon: Icons.calendar_today_outlined,
          enabled: enabled,
          onTap: () async {
            final d = await showDatePicker(context: context, initialDate: DateTime.tryParse(cur) ?? DateTime.now(), firstDate: DateTime(2000), lastDate: DateTime(2100));
            if (d != null) setState(() => _v[f.key] = _ymd(d));
          },
        );
      case F.time:
        final cur = '${_v[f.key] ?? ''}';
        return _Tap(
          label: f.label,
          value: cur.isEmpty ? 'Choose' : cur,
          icon: Icons.schedule_rounded,
          enabled: enabled,
          onTap: () async {
            final parts = cur.split(':');
            final t = await showTimePicker(
              context: context,
              initialTime: TimeOfDay(hour: int.tryParse(parts.first) ?? 10, minute: int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0),
            );
            if (t != null) setState(() => _v[f.key] = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}');
          },
        );
      case F.toggle:
        return _Box(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  f.label,
                  style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.brownDark),
                ),
              ),
              Switch(value: _v[f.key] == true, activeTrackColor: Brand.gold, onChanged: enabled ? (v) => setState(() => _v[f.key] = v) : null),
            ],
          ),
        );
      case F.multiSelect:
        final cur = (_v[f.key] as List<String>?) ?? <String>[];
        return _Box(
          label: f.label,
          plain: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final o in f.options)
                    FilterChip(
                      label: Text(o, style: TextStyle(fontSize: 12, color: cur.contains(o) ? Colors.white : Brand.brownDark)),
                      selected: cur.contains(o),
                      onSelected: enabled ? (on) => setState(() => _v[f.key] = on ? [...cur, o] : cur.where((x) => x != o).toList()) : null,
                    ),
                ],
              ),
            ],
          ),
        );
      case F.image:
      case F.audio:
      case F.pdf:
        return _fileField(f, enabled);
      case F.video:
        return VideoFileField(
          value: _v[f.key] is Map ? (_v[f.key] as Map).cast<String, dynamic>() : null,
          thumbnail: '${_v['thumbnail'] ?? ''}',
          enabled: enabled && !_saving,
          initialVideo: creating ? widget.preset?.video : null,
          initialQuality: widget.preset?.quality,
          onChange: (v) => setState(() => _v[f.key] = v),
          // A cover chosen by hand always wins; the one taken from the video only fills an empty
          // or YouTube cover (same rule as the website's Admin).
          autoCoverToken: _autoCoverToken,
          onCover: (url, automatic) => setState(() {
            final cur = '${_v['thumbnail'] ?? ''}';
            // A new video file also replaces a cover that came from the old one (thumbnailFromVideo).
            final wasAuto = cur.isNotEmpty && cur == _autoCover;
            if (automatic) _autoCover = url;
            if (!automatic || cur.isEmpty || wasAuto || RegExp(r'ytimg\.com|img\.youtube\.com').hasMatch(cur)) _v['thumbnail'] = url;
          }),
          onBusy: (b) {
            if (mounted && b != _videoBusy) setState(() => _videoBusy = b);
          },
        );
    }
  }

  Widget _fileField(FieldDef f, bool enabled) {
    if (f.key == 'thumbnail' && _hasVideo) return _videoCover(f, enabled);
    final pending = _files[f.key];
    final batch = _batch[f.key];
    final current = '${_v[f.key] ?? ''}';
    final isImage = f.type == F.image;
    Widget preview;
    if (isImage) {
      preview = SizedBox(
        width: 84,
        height: 84,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: batch != null && batch.isNotEmpty
              ? Image.file(File(batch.first.file.path), fit: BoxFit.cover)
              : pending != null
              ? Image.file(pending.file, fit: BoxFit.cover)
              : ThumbImage(current.isEmpty ? null : current, size: 84),
        ),
      );
    } else {
      preview = IconBubble(f.type == F.audio ? Icons.graphic_eq_rounded : Icons.picture_as_pdf_outlined, size: 48);
    }
    final name = batch != null && batch.isNotEmpty
        ? (f.type == F.audio ? '${batch.length} audio files chosen' : '${batch.length} photo${batch.length == 1 ? '' : 's'} chosen')
        : pending?.name ?? (current.isEmpty ? 'No file yet' : '${_v['fileName'] ?? (isImage ? 'Current image' : 'Current file')}');
    final detail = batch != null && batch.length > 1 && f.type == F.audio
        ? 'One track each, titled from its file name. The details below apply to all of them.'
        : pending != null
        ? pending.sizeLabel
        : (current.isEmpty ? (isImage ? 'JPG, PNG or WEBP · up to 10 MB' : (f.type == F.audio ? 'MP3, M4A, WAV… · up to 50 MB' : 'PDF · up to 60 MB')) : '${_v['fileSize'] ?? 'Uploaded'}');
    if (current.isEmpty && pending == null && (batch == null || batch.isEmpty) && _sectioned) {
      return DropArea(
        icon: switch (f.type) {
          F.audio => Icons.graphic_eq_rounded,
          F.pdf => Icons.picture_as_pdf_outlined,
          _ => Icons.add_photo_alternate_outlined,
        },
        title: switch (f.type) {
          F.audio => 'Choose an audio file',
          F.pdf => 'Choose a PDF',
          _ => 'Choose a picture',
        },
        note: switch (f.type) {
          F.audio => 'MP3, M4A, WAV and others. It is made smaller before upload.',
          F.pdf => 'Up to 60 MB.',
          _ => 'JPG, PNG or WEBP, up to 10 MB.',
        },
        onTap: enabled && !_saving ? () => _pick(f) : null,
      );
    }
    return _Box(
      label: _sectioned ? null : f.label,
      required: f.required,
      child: Row(
        children: [
          preview,
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Brand.brownDark),
                ),
                Text(detail, style: const TextStyle(fontSize: 11.5, color: Brand.muted)),
              ],
            ),
          ),
          if (enabled)
            TextButton(
              onPressed: _saving ? null : () => _pick(f),
              child: Text(
                current.isEmpty && pending == null && batch == null ? 'Choose' : 'Replace',
                style: const TextStyle(color: Brand.gold, fontWeight: FontWeight.w700),
              ),
            ),
        ],
      ),
    );
  }

  /// Publish: Now / Later / Draft, worded like the website's Admin.
  Widget _publishing(bool enabled) {
    const opts = [('Published', 'Now', Icons.public_rounded), ('Scheduled', 'Later', Icons.event_outlined), ('Draft', 'Draft', Icons.visibility_off_outlined)];
    final help = switch (_status) {
      'Scheduled' => 'It goes live by itself at the time you choose.',
      'Draft' => 'Only administrators can see it.',
      _ => 'Everyone can see it.',
    };
    return FormSection(
      title: 'Publish',
      children: [
        Segmented(
          options: opts,
          value: _status,
          enabled: enabled,
          onChanged: (value) => setState(() {
            // A draft published for the first time notifies by default (as on the website).
            if (value == 'Published' && _origStatus == 'Draft' && !_notifyTouched && pushPresetFor(def.id) != null && !_groups.contains(def.id)) _notify = true;
            _status = value;
          }),
        ),
        const SizedBox(height: 8),
        Text(help, style: const TextStyle(fontSize: 12, color: Brand.muted)),
        if (_status == 'Scheduled') ...[
          const SizedBox(height: 10),
          GestureDetector(
            onTap: enabled ? _pickPublishAt : null,
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Brand.line),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_available_outlined, size: 18, color: Brand.gold),
                  const SizedBox(width: 8),
                  Text(
                    _publishAt == null ? 'Choose date and time' : '${_ymd(_publishAt!)} at ${_publishAt!.hour.toString().padLeft(2, '0')}:${_publishAt!.minute.toString().padLeft(2, '0')}',
                    style: TextStyle(fontWeight: FontWeight.w700, color: _publishAt == null ? Brand.muted : Brand.brownDark),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _pickPublishAt() async {
    final now = DateTime.now();
    final d = await showDatePicker(context: context, initialDate: _publishAt ?? now, firstDate: now, lastDate: now.add(const Duration(days: 365)));
    if (d == null || !mounted) return;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_publishAt ?? now.add(const Duration(hours: 1))));
    if (t == null) return;
    setState(() => _publishAt = DateTime(d.year, d.month, d.day, t.hour, t.minute));
  }

  /// What is still missing before the item can be saved (shown above the button, as on the website).
  List<String> _missing() {
    final out = <String>[];
    for (final f in def.fields) {
      if (f.required && !_has(f)) out.add('a ${f.label.toLowerCase().replaceAll(' *', '')}');
    }
    if (_hasVideo && def.fields.any((f) => f.type == F.video) && _v['videoFile'] is! Map && !_ytLegacy) out.add('a video');
    return out;
  }

  Widget _bottomBar() {
    final sends = _notify && _status != 'Draft' && pushPresetFor(def.id) != null && AdminScope.read(context).can('push.send');
    final label = !def.publish
        ? (creating ? (sends ? 'Create and notify' : 'Create') : (sends ? 'Save and notify' : 'Save changes'))
        : switch (_status) {
            'Scheduled' => 'Schedule',
            'Draft' => 'Save draft',
            _ => creating || _origStatus == 'Draft' ? (sends ? 'Publish and notify' : 'Publish') : (sends ? 'Save and notify' : 'Save changes'),
          };
    final missing = _missing();
    final note = _videoBusy ? 'Waiting for the video to finish uploading' : (missing.isNotEmpty ? 'Still needed: ${missing.join(', ')}' : (_dirty ? 'Not saved yet' : ''));
    final showDraft = def.publish && _status != 'Draft' && (creating || _origStatus == 'Draft');
    return Container(
      padding: EdgeInsets.fromLTRB(20, note.isEmpty ? 10 : 6, 20, 12),
      color: Brand.sand,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (note.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(note, style: const TextStyle(fontSize: 12, color: Brand.muted)),
            ),
          Row(
            children: [
              if (showDraft) ...[
                SizedBox(
                  height: 52,
                  child: TextButton(
                    style: TextButton.styleFrom(
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
                    ),
                    onPressed: _saving ? null : () => _save(draft: true),
                    child: const Text(
                      'Save draft',
                      style: TextStyle(color: Brand.brownDark, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
              ],
              Expanded(
                child: GoldButton(label, icon: sends ? Icons.send_rounded : null, busy: _saving, onTap: () => _save()),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<String?> _choose(String title, List<String> options, String current) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: Brand.sand,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      builder: (c) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * 0.7),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: Brand.line, borderRadius: BorderRadius.circular(2)),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  title,
                  style: const TextStyle(fontFamily: 'Agency', fontSize: 24, color: Brand.brownDark),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    for (final o in options)
                      ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        tileColor: o == current ? Colors.white : null,
                        title: Text(
                          o,
                          style: TextStyle(fontWeight: o == current ? FontWeight.w700 : FontWeight.w400, color: Brand.brownDark),
                        ),
                        trailing: o == current ? const Icon(Icons.check_rounded, color: Brand.gold) : null,
                        onTap: () => Navigator.pop(c, o),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// One input, with its label above it (as on the website's Admin).
class _Box extends StatelessWidget {
  const _Box({required this.child, this.label, this.required = false, this.plain = false});
  final Widget child;
  final String? label;
  final bool required;

  /// No input border (segmented buttons, chips).
  final bool plain;
  @override
  Widget build(BuildContext context) {
    final box = plain
        ? child
        : Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Brand.line),
            ),
            child: child,
          );
    if (label == null) return box;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _Label(label!, required: required),
        const SizedBox(height: 7),
        box,
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.required = false});
  final String text;
  final bool required;
  @override
  Widget build(BuildContext context) {
    final m = RegExp(r'^(.*?)\s*(\((?:optional|for screen readers)\))\s*$', caseSensitive: false).firstMatch(text);
    final main = m?.group(1) ?? text;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: main),
          if (m != null)
            TextSpan(
              text: ' ${m.group(2)}',
              style: const TextStyle(fontWeight: FontWeight.w400, color: Brand.muted),
            ),
          if (required)
            const TextSpan(
              text: ' *',
              style: TextStyle(color: Color(0xFFC0392B)),
            ),
        ],
      ),
      style: const TextStyle(fontSize: 13.5, color: Brand.brownDark, fontWeight: FontWeight.w700),
    );
  }
}

class _Tap extends StatelessWidget {
  const _Tap({required this.label, required this.value, required this.onTap, this.icon = Icons.expand_more_rounded, this.enabled = true, this.muted = false});
  final String label;
  final String value;
  final VoidCallback onTap;
  final IconData icon;
  final bool enabled;
  final bool muted;
  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: enabled ? onTap : null,
    child: _Box(
      label: label,
      child: Row(
        children: [
          Expanded(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 15, color: muted ? Brand.muted : Brand.brownDark),
            ),
          ),
          Icon(icon, size: 18, color: const Color(0xFFC9BBA6)),
        ],
      ),
    ),
  );
}

/// English / Hausa / Arabic style buttons in one row.
class Segmented extends StatelessWidget {
  const Segmented({super.key, required this.options, required this.value, required this.onChanged, this.enabled = true});
  final List<(String, String, IconData?)> options;
  final String value;
  final ValueChanged<String> onChanged;
  final bool enabled;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: Brand.sand, borderRadius: BorderRadius.circular(14)),
    child: Row(
      children: [
        for (final (v, label, icon) in options)
          Expanded(
            child: GestureDetector(
              onTap: enabled
                  ? () {
                      HapticFeedback.selectionClick();
                      onChanged(v);
                    }
                  : null,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: v == value ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(11),
                  boxShadow: v == value ? const [BoxShadow(color: Color(0x14000000), blurRadius: 6, offset: Offset(0, 2))] : null,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    if (icon != null) ...[Icon(icon, size: 16, color: v == value ? Brand.gold : Brand.muted), const SizedBox(width: 6)],
                    Text(
                      label,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: v == value ? Brand.brownDark : Brand.muted),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Earlier saved versions of an item, with "Restore".
class _HistoryScreen extends StatefulWidget {
  const _HistoryScreen({required this.def, required this.id});
  final CollectionDef def;
  final String id;
  @override
  State<_HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<_HistoryScreen> {
  List<Map<String, dynamic>>? _rows;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    try {
      final r = await AdminScope.read(context).api.get('/api/admin/revisions?path=${Uri.encodeQueryComponent('${widget.def.id}/${widget.id}')}');
      setState(() => _rows = [for (final x in (r['revisions'] as List? ?? const [])) (x as Map).cast<String, dynamic>()]);
    } catch (e) {
      setState(() => _error = plainError(e));
    }
  }

  Future<void> _restore(Map<String, dynamic> rev) async {
    final data = AdminScope.read(context);
    if (!await confirm(context, title: 'Restore this version?', message: 'The current version is kept in the history, so you can switch back.', action: 'Restore')) return;
    try {
      await data.api.write([
        {'op': 'restoreRevision', 'path': '${widget.def.id}/${widget.id}', 'revisionId': rev['id']},
      ]);
      data.invalidate(widget.def.id);
      if (mounted) {
        toast(context, 'Version restored.');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) toast(context, plainError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return AdminPage(
      title: 'Version history',
      padBottom: 30,
      children: [
        if (_error != null)
          ErrorPanel(_error!, onRetry: _load)
        else if (rows == null)
          const SkeletonCard(rows: 4)
        else if (rows.isEmpty)
          const EmptyPanel('No earlier versions yet.', icon: Icons.history_rounded)
        else
          CardList(
            children: [
              for (final r in rows)
                Row2(
                  leading: const IconBubble(Icons.history_rounded),
                  title: '${r['title'] ?? ''}'.isEmpty ? 'Saved version' : '${r['title']}',
                  subtitle: [r['savedBy'], ago(asDate(r['savedAt'])), r['action']].where((x) => '${x ?? ''}'.isNotEmpty).join(' · '),
                  trailing: TextButton(
                    onPressed: () => _restore(r),
                    child: const Text(
                      'Restore',
                      style: TextStyle(color: Brand.gold, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }
}

class _CoverButton extends StatelessWidget {
  const _CoverButton({required this.icon, required this.onTap, this.label, this.tooltip});
  final IconData icon;
  final String? label;
  final String? tooltip;
  final VoidCallback? onTap;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip ?? label ?? '',
    child: Material(
      color: Colors.white.withValues(alpha: 0.95),
      shape: const StadiumBorder(),
      elevation: 2,
      shadowColor: const Color(0x33000000),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: SizedBox(
          height: 36,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: label == null ? 9 : 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: label == null ? Brand.muted : Brand.brownDark),
                if (label != null) ...[
                  const SizedBox(width: 5),
                  Text(
                    label!,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Brand.brownDark),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
