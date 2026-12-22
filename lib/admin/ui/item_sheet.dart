import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../config.dart';
import '../../ui/theme.dart';
import '../data.dart';
import '../schema.dart';
import 'content_screen.dart' show titleOf;
import 'editor_screen.dart';
import 'kit.dart';
import 'notify_screen.dart';
import 'scope.dart';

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
  );
  return r == true;
}

class _ItemSheet extends StatelessWidget {
  const _ItemSheet({required this.def, required this.item});
  final CollectionDef def;
  final Map<String, dynamic> item;

  String get _id => '${item['id']}';
  String? get _webPath => pushPresetFor(def.id)?.path(item);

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
        default:
          facts.add((f.label, '$v'));
      }
    }
    for (final k in const [('plays', 'Plays'), ('views', 'Views'), ('downloads', 'Downloads'), ('likes', 'Likes')]) {
      if (item[k.$1] is num) facts.add((k.$2, '${item[k.$1]}'));
    }
    final created = asDate(item['createdAt']);
    final updated = asDate(item['updatedAt']);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 6, 20, 20 + MediaQuery.of(context).padding.bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (image.startsWith('http'))
            FadeSlideIn(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: CachedNetworkImage(
                    imageUrl: image,
                    fit: BoxFit.cover,
                    placeholder: (_, _) => const ColoredBox(color: Color(0xFFEFE6D8)),
                    errorWidget: (_, _, _) => const ColoredBox(color: Color(0xFFEFE6D8)),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 14),
          Row(
            children: [
              TagPill(def.label),
              const SizedBox(width: 8),
              if (status.isNotEmpty) StatusPill(status, publishAt: asDate(item['publishAt'])),
              const Spacer(),
              if (!canWrite) const Icon(Icons.lock_outline_rounded, size: 16, color: Brand.lightGray),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            titleOf(def, item),
            style: const TextStyle(fontFamily: 'Agency', fontSize: 27, height: 1.05, color: Brand.brownDark, fontFamilyFallback: ['Tajawal']),
          ),
          if (def.subtitle != null && def.subtitle!(item).isNotEmpty) ...[const SizedBox(height: 4), Text(def.subtitle!(item), style: const TextStyle(fontSize: 12.5, color: Brand.muted))],
          const SizedBox(height: 16),

          // ---- actions, one row ----
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 46,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: canWrite ? Brand.gold : Brand.brownDark, shape: const StadiumBorder()),
                    onPressed: () async {
                      final changed = await pushFull<bool>(context, EditorScreen(def: def, id: _id));
                      if (context.mounted && changed == true) Navigator.pop(context, true);
                    },
                    icon: Icon(canWrite ? Icons.edit_outlined : Icons.visibility_outlined, size: 18),
                    label: Text(canWrite ? 'Edit' : 'Open', style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              if (web != null) ...[
                const SizedBox(width: 8),
                _Act(Icons.share_outlined, 'Share', () => SharePlus.instance.share(ShareParams(text: '${titleOf(def, item)}\n${AppConfig.siteUrl}$web'))),
                const SizedBox(width: 8),
                _Act(Icons.open_in_new_rounded, 'View on website', () => launchUrl(Uri.parse('${AppConfig.siteUrl}$web'), mode: LaunchMode.externalApplication)),
              ],
              if (canNotify) ...[
                const SizedBox(width: 8),
                _Act(Icons.send_outlined, 'Notify app users', () {
                  Navigator.pop(context);
                  pushFull(context, NotifyScreen(preset: preset, item: item));
                }),
              ],
              if (canWrite && !def.settings) ...[const SizedBox(width: 8), _Act(Icons.delete_outline_rounded, 'Move to Trash', () => _delete(context, data), danger: true)],
            ],
          ),
          const SizedBox(height: 18),

          if (longText != null) ...[
            const Text(
              'DESCRIPTION',
              style: TextStyle(fontSize: 10.5, letterSpacing: 1.6, fontWeight: FontWeight.w800, color: Brand.gold),
            ),
            const SizedBox(height: 6),
            Text(
              longText.replaceAll(RegExp(r'[#*_>`]'), '').trim(),
              maxLines: 6,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13.5, height: 1.55, color: Brand.brown),
            ),
            const SizedBox(height: 18),
          ],

          // ---- details ----
          Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            child: Column(
              children: [
                for (final f in [...facts, if (created != null) ('Added', '${_date(created)} · ${ago(created)}'), if (updated != null) ('Last changed', '${_date(updated)} · ${ago(updated)}')])
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 112,
                          child: Text(f.$1, style: const TextStyle(fontSize: 12.5, color: Brand.muted)),
                        ),
                        Expanded(
                          child: Text(
                            f.$2,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Brand.brownDark),
                          ),
                        ),
                      ],
                    ),
                  ),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _id));
                    toast(context, 'ID copied.');
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(
                      children: [
                        const SizedBox(
                          width: 112,
                          child: Text('ID', style: TextStyle(fontSize: 12.5, color: Brand.muted)),
                        ),
                        Expanded(
                          child: Text(_id, style: const TextStyle(fontSize: 12, color: Brand.brownDark)),
                        ),
                        const Icon(Icons.copy_rounded, size: 15, color: Brand.lightGray),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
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
      if (context.mounted) toast(context, '$e');
    }
  }
}

String _date(DateTime d) {
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final l = d.toLocal();
  return '${l.day} ${m[l.month - 1]} ${l.year}';
}

/// Round outlined action button with a tooltip (one row of these fits any phone).
class _Act extends StatelessWidget {
  const _Act(this.icon, this.label, this.onTap, {this.danger = false});
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool danger;
  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    child: Material(
      color: Colors.white,
      shape: const CircleBorder(side: BorderSide(color: Brand.line)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: SizedBox(
          width: 46,
          height: 46,
          child: Icon(icon, size: 20, semanticLabel: label, color: danger ? const Color(0xFFB54A2A) : Brand.brownDark),
        ),
      ),
    ),
  );
}
