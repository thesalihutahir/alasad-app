import 'package:material_ui/material_ui.dart';

import '../../ui/theme.dart';
import '../data.dart';
import '../schema.dart';
import 'editor_screen.dart';
import 'item_sheet.dart';
import 'kit.dart';
import 'scope.dart';
import '../errors.dart';

String _when(Map<String, dynamic> d) {
  final t = asDate(d['date'] ?? d['eventDate'] ?? d['createdAt']);
  if (t == null) return '';
  const m = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  final l = t.toLocal();
  return '${l.day} ${m[l.month - 1]} ${l.year}';
}

String titleOf(CollectionDef def, Map<String, dynamic> d) {
  final t = '${d[def.titleField] ?? d['title'] ?? d['name'] ?? ''}'.trim();
  return t.isEmpty ? '(untitled)' : t;
}

/// Lists one collection: search, newest/oldest/A-Z, status pills, tap to edit.
class CollectionList extends StatefulWidget {
  const CollectionList({super.key, required this.def, this.query = '', this.sort = 0});
  final CollectionDef def;
  final String query;
  final int sort;

  @override
  State<CollectionList> createState() => _CollectionListState();
}

class _CollectionListState extends State<CollectionList> {
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(CollectionList old) {
    super.didUpdateWidget(old);
    if (old.def.id != widget.def.id) _load();
  }

  Future<void> _load({bool force = false}) async {
    setState(() => _error = null);
    try {
      await AdminScope.read(context).list(widget.def.id, orderBy: widget.def.orderBy, force: force);
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load ${widget.def.plural.toLowerCase()}. ${plainError(e)}');
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final def = widget.def;
    var rows = data.cached(def.id);
    if (_error != null) return ErrorPanel(_error!, onRetry: () => _load(force: true));
    if (rows == null) return const SkeletonCard();
    final q = widget.query.trim().toLowerCase();
    if (q.isNotEmpty) rows = rows.where((d) => titleOf(def, d).toLowerCase().contains(q) || (def.subtitle?.call(d) ?? '').toLowerCase().contains(q)).toList();
    if (widget.sort == 1) rows = rows.reversed.toList();
    if (widget.sort == 2) rows = [...rows]..sort((a, b) => titleOf(def, a).toLowerCase().compareTo(titleOf(def, b).toLowerCase()));
    if (rows.isEmpty) return EmptyPanel(q.isEmpty ? 'No ${def.plural.toLowerCase()} yet.' : 'Nothing matches "$q".', icon: def.icon);
    final canWrite = data.can(def.writeCap);
    return CardList(
      spaced: true,
      children: [
        for (final d in rows.take(300))
          Row2(
            leading: ThumbImage(def.imageField.isEmpty ? null : '${d[def.imageField] ?? ''}', icon: def.icon, size: 58),
            title: titleOf(def, d),
            tag: def.label,
            meta: _when(d),
            subtitle: def.subtitle?.call(d) ?? '',
            trailing: (def.publish || def.statusOptions.isNotEmpty) && '${d['status'] ?? ''}'.isNotEmpty ? StatusPill('${d['status']}', publishAt: asDate(d['publishAt'])) : null,
            locked: !canWrite,
            onTap: () async {
              if (await showItemSheet(context, def, d)) _load(force: true);
            },
            onLongPress: () async {
              final changed = await pushFull<bool>(context, EditorScreen(def: def, id: '${d['id']}'));
              if (changed == true) _load(force: true);
            },
          ),
      ],
    );
  }
}

class ContentScreen extends StatefulWidget {
  const ContentScreen({super.key});
  @override
  State<ContentScreen> createState() => ContentScreenState();
}

class ContentScreenState extends State<ContentScreen> {
  int _group = 0;
  int _tab = 0;
  int _sort = 0;
  bool _searching = false;
  final _search = TextEditingController();

  /// Jumps to a collection (from Home) and optionally opens a new form.
  void show(String collection, {bool create = false}) {
    for (var g = 0; g < contentGroups.length; g++) {
      final t = contentGroups[g].tabs.indexOf(collection);
      if (t >= 0) {
        setState(() {
          _group = g;
          _tab = t;
        });
        if (create) _create(collections[collection]!);
        return;
      }
    }
  }

  Future<void> _create(CollectionDef def) async {
    final data = AdminScope.read(context);
    if (!data.can(def.writeCap)) {
      toast(context, 'Only Super Admins can add ${def.plural.toLowerCase()}.');
      return;
    }
    final changed = await pushFull<bool>(context, EditorScreen(def: def));
    if (changed == true) data.invalidate(def.id);
  }

  @override
  Widget build(BuildContext context) {
    final data = AdminScope.of(context);
    final group = contentGroups[_group];
    final def = collections[group.tabs[_tab.clamp(0, group.tabs.length - 1)]]!;
    const sorts = ['Newest', 'Oldest', 'A–Z'];
    return AdminPage(
      bigTitle: _searching ? '' : 'Content',
      leading: _searching
          ? Expanded(
              child: TextField(
                controller: _search,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  hintText: 'Search ${def.plural.toLowerCase()}',
                  filled: true,
                  fillColor: Colors.white,
                  prefixIcon: const Icon(Icons.search_rounded, color: Brand.muted),
                  contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide.none),
                ),
              ),
            )
          : null,
      actions: [
        RoundButton(
          icon: _searching ? Icons.close_rounded : Icons.search_rounded,
          tooltip: _searching ? 'Close search' : 'Search',
          onTap: () => setState(() {
            _searching = !_searching;
            if (!_searching) _search.clear();
          }),
        ),
      ],
      onRefresh: () => data.list(def.id, orderBy: def.orderBy, force: true),
      fab: data.can(def.writeCap) ? FabPill(label: 'New ${def.label.toLowerCase()}', onTap: () => _create(def)) : null,
      children: [
        ChipBar(
          labels: [for (final g in contentGroups) g.label],
          selected: _group,
          onSelect: (i) => setState(() {
            _group = i;
            _tab = 0;
          }),
        ),
        const SizedBox(height: 14),
        SubTabs(
          labels: [for (final c in group.tabs) '${collections[c]!.plural}${data.cached(c) == null ? '' : ' · ${data.cached(c)!.length}'}'],
          selected: _tab,
          onSelect: (i) => setState(() => _tab = i),
          trailing: GestureDetector(
            onTap: () => setState(() => _sort = (_sort + 1) % sorts.length),
            child: Row(
              children: [
                const Icon(Icons.swap_vert_rounded, size: 16, color: Brand.muted),
                const SizedBox(width: 3),
                Text(sorts[_sort], style: const TextStyle(fontSize: 12, color: Brand.muted)),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        AnimatedSwitcher(
          duration: const Duration(milliseconds: 220),
          child: CollectionList(key: ValueKey(def.id), def: def, query: _search.text, sort: _sort),
        ),
        const SizedBox(height: 70),
      ],
    );
  }
}
