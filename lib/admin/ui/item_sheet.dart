import 'package:cached_network_image/cached_network_image.dart';

import 'dart:ui' show ImageFilter;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../ui/theme.dart';
import '../../ui/widgets/aef_video_player.dart';
import '../data.dart';
import '../schema.dart';
import '../video_upload.dart' show fmtDuration, fmtSize, VideoUploader;
import 'content_screen.dart' show titleOf;
import 'editor_screen.dart';
import 'kit.dart';
import 'notify_screen.dart';
import 'scope.dart';
import '../errors.dart';

/// Shows everything about one item in a modal, with its actions on one row.
/// Returns true when the item changed (edited or deleted), so the list reloads.
Future<bool> showItemSheet(BuildContext context, CollectionDef def, Map<String, dynamic> item) async {
  HapticFeedback.selectionClick();
  final data = AdminScope.read(context);
  final r = await showAdminSheet<bool>(
    context,
    (c) => AdminScope(
      data: data,
      child: _ItemSheet(def: def, item: item),
    ),
    handle: false,
  );
  return r == true;
}

class _ItemSheet extends StatelessWidget {
  const _ItemSheet({required this.def, required this.item});
  final CollectionDef def;
  final Map<String, dynamic> item;

  String get _id => '${item['id']}';
  String? get _webPath => pushPresetFor(def.id)?.path(item);

  /// Video details: labels, then the title right above the player (Agency 16; Arabic Tajawal, right-aligned).
  List<Widget> _videoHeader(BuildContext context, Map<String, dynamic> video, List<String> chips, bool isAr) => [
    Row(
      children: [
        Expanded(
          child: Text(
            def.label.toUpperCase(),
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.8, color: Color(0xFFF0A64A)),
          ),
        ),
        IconButton(
          tooltip: 'Close',
          onPressed: () => Navigator.pop(context),
          style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.1)),
          icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
        ),
      ],
    ),
    if (chips.isNotEmpty)
      Align(
        alignment: Alignment.centerLeft,
        child: Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final c in chips)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                child: Text(
                  c,
                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
                ),
              ),
          ],
        ),
      ),
    const SizedBox(height: 8),
    // The title sits right above the player (Agency 16; Arabic Tajawal, right-aligned), as on the website.
    Padding(
      padding: const EdgeInsets.only(right: 8),
      child: SizedBox(
        width: double.infinity,
        child: Text(
          titleOf(def, item),
          textAlign: isAr ? TextAlign.right : TextAlign.left,
          textDirection: isAr ? TextDirection.rtl : null,
          style: TextStyle(fontFamily: isAr ? 'Tajawal' : 'Agency', fontWeight: FontWeight.w700, fontSize: 16, height: 1.3, color: Colors.white),
        ),
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final canWrite = data.can(def.writeCap);
    final status = '${item['status'] ?? ''}';
    final image = def.imageField.isEmpty ? '' : '${item[def.imageField] ?? ''}';
    final preset = pushPresetFor(def.id);
    final canNotify = preset != null && data.can('push.send') && (status.isEmpty || status == 'Published');
    final web = _webPath;

    final facts = <(String, String)>[];
    String? longText;
    for (final f in def.fields) {
      final v = item[f.key];
      if (v == null || '$v'.trim().isEmpty || f.key == def.titleField || f.key == def.imageField || f.key == 'status') continue;
      switch (f.type) {
        case F.markdown:
        case F.multiline:
          longText ??= '$v';
        case F.toggle:
          facts.add((f.label, v == true ? 'Yes' : 'No'));
        case F.date:
          final d = asDate(v);
          facts.add((f.label, d == null ? '$v' : _date(d)));
        case F.image:
        case F.audio:
        case F.pdf:
          facts.add((f.label, '${item['fileName'] ?? 'Uploaded'}${item['fileSize'] != null ? ' · ${item['fileSize']}' : ''}'));
        case F.tags:
        case F.multiSelect:
          facts.add((f.label, v is List ? v.join(', ') : '$v'));
        case F.youtube:
          facts.add((f.label, 'YouTube · ${item['videoId'] ?? v}'));
        case F.video:
          if (v is Map) {
            final w = (v['width'] as num?)?.toInt() ?? 0;
            final h = (v['height'] as num?)?.toInt() ?? 0;
            facts.add((
              f.label,
              [
                'Uploaded',
                if ((v['duration'] as num? ?? 0) > 0) fmtDuration(v['duration'] as num),
                if ((v['size'] as num? ?? 0) > 0) fmtSize(v['size'] as num),
                if (w > 0 && h > 0) '${w < h ? w : h}p',
              ].join(' · '),
            ));
          }
        default:
          facts.add((f.label, '$v'));
      }
    }
    for (final k in const [('plays', 'Plays'), ('views', 'Views'), ('downloads', 'Downloads'), ('likes', 'Likes')]) {
      if (item[k.$1] is num) facts.add((k.$2, '${item[k.$1]}'));
    }
    final created = asDate(item['createdAt']);
    final updated = asDate(item['updatedAt']);

    final isAr = RegExp(r'[\u0600-\u06FF]').hasMatch(titleOf(def, item));
    final chips = [if (status.isNotEmpty) status, if ('${item['language'] ?? item['category'] ?? ''}'.isNotEmpty) '${item['language'] ?? item['category']}', if (!canWrite) 'View only'];
    // An uploaded video plays here; its cover is already the player's poster (as on the website).
    final video = item['videoFile'] is Map && '${(item['videoFile'] as Map)['key'] ?? ''}'.isNotEmpty ? (item['videoFile'] as Map).cast<String, dynamic>() : null;
    final allFacts = [...facts, if (created != null) ('Added', '${_date(created)} · ${ago(created)}'), if (updated != null) ('Last changed', '${_date(updated)} · ${ago(updated)}')];
    final actions = <Widget>[
      if (web != null) _Act(Icons.open_in_new_rounded, 'View on site', () => launchUrl(Uri.parse('${AppConfig.siteUrl}$web'), mode: LaunchMode.externalApplication)),
      if (web != null) _Act(Icons.share_outlined, 'Share', () => SharePlus.instance.share(ShareParams(text: '${titleOf(def, item)}\n${AppConfig.siteUrl}$web'))),
      if (canNotify)
        _Act(Icons.send_outlined, 'Notify', () {
          Navigator.pop(context);
          pushFull(context, NotifyScreen(preset: preset, item: item));
        }),
      if (canWrite && !def.settings) _Act(Icons.delete_outline_rounded, 'Trash', () => _delete(context, data), tone: _Tone.danger),
      _Act(canWrite ? Icons.edit_outlined : Icons.visibility_outlined, canWrite ? 'Edit' : 'Open', () async {
        final changed = await pushFull<bool>(context, EditorScreen(def: def, id: _id));
        if (context.mounted && changed == true) Navigator.pop(context, true);
      }, tone: _Tone.primary),
    ];

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // ---- dark header with the cover, like the website's info sheet ----
        Container(
          width: double.infinity,
          clipBehavior: Clip.antiAlias,
          decoration: const BoxDecoration(color: Brand.brownDark),
          child: Stack(
            children: [
              if (image.startsWith('http') && video == null)
                Positioned.fill(
                  child: Opacity(
                    opacity: 0.25,
                    child: ImageFiltered(
                      imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                      child: CachedNetworkImage(imageUrl: image, fit: BoxFit.cover, errorWidget: (_, _, _) => const SizedBox()),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 10, 18),
                child: Column(
                  children: [
                    Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.3), borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(height: 8),
                    if (video != null)
                      ..._videoHeader(context, video, chips, isAr)
                    else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (image.startsWith('http')) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(14),
                              child: SizedBox(
                                width: def.id == 'videos' ? 112 : 78,
                                height: 78,
                                child: CachedNetworkImage(
                                  imageUrl: image,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, _, _) => const ColoredBox(color: Color(0x22FFFFFF)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 14),
                          ],
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 4),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    def.label.toUpperCase(),
                                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.8, color: Color(0xFFF0A64A)),
                                  ),
                                  const SizedBox(height: 3),
                                  SizedBox(
                                    width: double.infinity,
                                    child: Text(
                                      titleOf(def, item),
                                      textAlign: isAr ? TextAlign.right : TextAlign.left,
                                      textDirection: isAr ? TextDirection.rtl : null,
                                      style: TextStyle(fontFamily: isAr ? 'Tajawal' : 'Agency', fontWeight: isAr ? FontWeight.w700 : null, fontSize: isAr ? 18 : 22, height: 1.15, color: Colors.white),
                                    ),
                                  ),
                                  const SizedBox(height: 7),
                                  Wrap(
                                    spacing: 5,
                                    runSpacing: 5,
                                    children: [
                                      for (final c in chips)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                          decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(20)),
                                          child: Text(
                                            c,
                                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: 'Close',
                            onPressed: () => Navigator.pop(context),
                            style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: 0.1)),
                            icon: const Icon(Icons.close_rounded, color: Colors.white, size: 18),
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),

        // ---- facts and description ----
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (video != null) ...[SheetVideo(video: video, poster: '${item['thumbnail'] ?? ''}', title: titleOf(def, item), mediaKey: '/api/video/${def.id}/$_id'), const SizedBox(height: 10)],
                LayoutBuilder(
                  builder: (_, c) {
                    final half = (c.maxWidth - 8) / 2;
                    return Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (var i = 0; i < allFacts.length; i++)
                          FadeSlideIn(
                            index: i,
                            child: _FactTile(label: allFacts[i].$1, value: allFacts[i].$2, width: allFacts[i].$2.length > 22 ? c.maxWidth : half),
                          ),
                        FadeSlideIn(
                          index: allFacts.length,
                          child: GestureDetector(
                            onTap: () {
                              Clipboard.setData(ClipboardData(text: _id));
                              toast(context, 'ID copied.');
                            },
                            child: _FactTile(label: 'ID · tap to copy', value: _id, width: c.maxWidth),
                          ),
                        ),
                      ],
                    );
                  },
                ),
                if (longText != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'DESCRIPTION',
                          style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1, color: Brand.lightGray),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          longText.replaceAll(RegExp(r'[#*_>`]'), '').trim(),
                          maxLines: 8,
                          overflow: TextOverflow.ellipsis,
                          textDirection: RegExp(r'[\u0600-\u06FF]').hasMatch(longText) ? TextDirection.rtl : null,
                          style: RegExp(r'[\u0600-\u06FF]').hasMatch(longText)
                              ? const TextStyle(fontFamily: 'Amiri', fontSize: 16, height: 1.8, color: Brand.gray)
                              : const TextStyle(fontSize: 13, height: 1.55, color: Brand.gray),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),

        // ---- every action on one row ----
        Container(
          color: Colors.white,
          padding: EdgeInsets.fromLTRB(12, 12, 12, 12 + MediaQuery.of(context).padding.bottom),
          child: Row(
            children: [
              for (var i = 0; i < actions.length; i++) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: actions[i])],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _delete(BuildContext context, AdminData data) async {
    final ok = await confirm(
      context,
      title: 'Delete this ${def.label.toLowerCase()}?',
      message: const {'team_members', 'leadership_members'}.contains(def.id) ? 'This cannot be undone.' : 'It moves to the Trash, where it can be restored for 30 days.',
      action: 'Delete',
      danger: true,
    );
    if (!ok) return;
    try {
      await data.api.delete('${def.id}/$_id');
      data.invalidate(def.id);
      if (context.mounted) {
        toast(context, 'Moved to Trash.');
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (context.mounted) toast(context, plainError(e));
    }
  }
}

String _date(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final l = d.toLocal();
  return '${l.day} ${m[l.month - 1]} ${l.year}';
}

/// Round outlined action button with a tooltip (one row of these fits any phone).
enum _Tone { sand, primary, danger }

/// Labelled action tile, like the website's sheet actions.
class _Act extends StatelessWidget {
  const _Act(this.icon, this.label, this.onTap, {this.tone = _Tone.sand});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final _Tone tone;
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      _Tone.primary => (Brand.gold, Colors.white),
      _Tone.danger => (const Color(0xFFFBE9E4), const Color(0xFFB54A2A)),
      _Tone.sand => (Brand.sand, Brand.brownDark),
    };
    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          height: 58,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: fg),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FactTile extends StatelessWidget {
  const _FactTile({required this.label, required this.value, required this.width});
  final String label;
  final String value;
  final double width;
  @override
  Widget build(BuildContext context) => Container(
    width: width,
    padding: const EdgeInsets.fromLTRB(14, 9, 14, 10),
    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.8, color: Brand.lightGray),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          textDirection: RegExp(r'[\u0600-\u06FF]').hasMatch(value) ? TextDirection.rtl : null,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.brownDark),
        ),
      ],
    ),
  );
}

/// The uploaded video in our own player (compact, as in the website's Admin).
class SheetVideo extends StatefulWidget {
  const SheetVideo({super.key, required this.video, required this.poster, required this.title, required this.mediaKey});
  final Map<String, dynamic> video;
  final String poster;
  final String title;
  final String mediaKey;
  @override
  State<SheetVideo> createState() => _SheetVideoState();
}

class _SheetVideoState extends State<SheetVideo> {
  String? _url;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final url = await VideoUploader(AdminScope.read(context).api).previewUrl('${widget.video['key']}');
      if (mounted) setState(() => _url = url);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = (widget.video['width'] as num?)?.toDouble() ?? 16;
    final h = (widget.video['height'] as num?)?.toDouble() ?? 9;
    final ratio = (w > 0 && h > 0 ? w / h : 16 / 9).clamp(9 / 16, 16 / 9).toDouble();
    final url = _url;
    if (url == null || url.isEmpty) {
      return AspectRatio(
        aspectRatio: 16 / 9,
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(color: Colors.black26, borderRadius: BorderRadius.circular(18)),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (widget.poster.startsWith('http')) CachedNetworkImage(imageUrl: widget.poster, fit: BoxFit.cover, errorWidget: (_, _, _) => const SizedBox()),
              Center(
                child: _failed
                    ? TextButton(
                        onPressed: _load,
                        child: const Text('Could not load the video. Try again', style: TextStyle(color: Colors.white)),
                      )
                    : const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2, color: Brand.gold)),
              ),
            ],
          ),
        ),
      );
    }
    return AefVideoPlayer(url: url, mediaKey: widget.mediaKey, title: widget.title, poster: widget.poster.isEmpty ? null : widget.poster, aspectRatio: ratio, compact: true);
  }
}
