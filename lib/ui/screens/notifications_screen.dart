import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/lang.dart';
import 'package:alasad_app/l10n/text.dart';

import '../../config.dart';
import '../../services/push.dart';
import '../format.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/smart_text.dart';

/// Inbox of pushes received from the website, plus which kinds to receive.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  bool _settings = false;

  @override
  void initState() {
    super.initState();
    Push.instance.refresh();
  }

  @override
  void dispose() {
    Push.instance.markAllRead();
    super.dispose();
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'Just now';
    if (d.inHours < 1) return trAgo(d.inMinutes, 'min');
    if (d.inDays < 1) return trAgo(d.inHours, 'h');
    if (d.inDays < 7) return trAgo(d.inDays, 'd');
    return shortDate(t);
  }

  @override
  Widget build(BuildContext context) {
    final push = Push.instance;
    return ListenableBuilder(
      listenable: push,
      builder: (context, _) => SitePage(
        title: 'Notifications',
        onRefresh: push.refresh,
        actions: [
          if (push.inbox.isNotEmpty && !_settings)
            PopupMenuButton<String>(
              icon: const Icon(Icons.more_vert_rounded, color: Brand.brownDark),
              color: Colors.white,
              onSelected: (v) => v == 'read' ? push.markAllRead() : push.clear(),
              itemBuilder: (_) => const [PopupMenuItem(value: 'read', child: Text('Mark all as read')), PopupMenuItem(value: 'clear', child: Text('Clear all'))],
            ),
        ],
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                backgroundColor: Colors.white,
                selectedBackgroundColor: Brand.brownDark,
                selectedForegroundColor: Colors.white,
                foregroundColor: Brand.brown,
                side: const BorderSide(color: Color(0xFFEDE7DD)),
              ),
              segments: [
                ButtonSegment(value: false, label: Text(push.unread > 0 ? 'Inbox (${push.unread})' : 'Inbox')),
                const ButtonSegment(value: true, label: Text('Settings')),
              ],
              selected: {_settings},
              onSelectionChanged: (s) => setState(() => _settings = s.first),
            ),
          ),
          if (kIsWeb)
            ...?_webNotice(push)
          else if (!AppConfig.pushConfigured)
            const _Note(icon: Icons.notifications_off_outlined, text: 'Notifications are not switched on in this test build yet.'),
          if (_settings) ..._settingsView(push) else ..._inboxView(push),
        ],
      ),
    );
  }

  /// iPhone (web) app: notifications need the app on the Home Screen and a tap to allow them.
  List<Widget>? _webNotice(Push push) {
    if (push.webOn) return null;
    if (!push.webSupported) {
      return const [_Note(icon: Icons.ios_share_rounded, text: 'To get notifications on iPhone, add the app to your Home Screen (Share, then "Add to Home Screen"), open it from there, then come back here.')];
    }
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: Brand.gold, minimumSize: const Size.fromHeight(48)),
          icon: const Icon(Icons.notifications_active_outlined),
          label: const Text('Turn on notifications'),
          onPressed: () async {
            final r = await push.turnOnWeb();
            if (!mounted || r == 'ok') return;
            ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text(r == 'denied' ? 'Notifications are blocked. Allow them in Settings > Notifications > Al-Asad.' : 'Could not turn on notifications. Please try again.')));
          },
        ),
      ),
    ];
  }

  List<Widget> _inboxView(Push push) {
    if (push.inbox.isEmpty) {
      return const [_Note(icon: Icons.notifications_none_rounded, text: "You're all caught up. New lectures, books, articles and events will appear here.")];
    }
    return [
      for (final n in push.inbox)
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
          child: Material(
            color: n.read ? Colors.white : const Color(0xFFFFF7EC),
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () {
                push.markRead(n);
                if (n.path != null && n.path!.isNotEmpty && n.path != '/notifications') go(context, n.path!);
              },
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        width: 58,
                        height: 58,
                        child: n.image == null
                            ? Container(
                                color: Brand.beige,
                                child: const Icon(Icons.notifications_rounded, color: Brand.gold),
                              )
                            : Img(n.image),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: SmartText(
                                  n.title,
                                  maxLines: 2,
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: Brand.brownDark, height: 1.3),
                                ),
                              ),
                              if (!n.read)
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(left: 6, top: 5),
                                  decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle),
                                ),
                            ],
                          ),
                          if (n.body.isNotEmpty) ...[const SizedBox(height: 3), SmartText(n.body, maxLines: 3, style: const TextStyle(fontSize: 13, color: Brand.gray, height: 1.4))],
                          const SizedBox(height: 4),
                          Text(_ago(n.at), style: const TextStyle(fontSize: 11, color: Brand.lightGray)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
    ];
  }

  List<Widget> _settingsView(Push push) => [
    const Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 12),
      child: Text('Choose what you want to hear about. Important announcements from the foundation always come through.', style: TextStyle(color: Brand.gray, fontSize: 13, height: 1.5)),
    ),
    Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Column(
          children: [
            for (final e in pushTopics.entries) ...[
              if (e.key != pushTopics.keys.first) const Divider(indent: 16, endIndent: 16),
              SwitchListTile(
                value: push.topics[e.key] ?? true,
                onChanged: (v) => push.setTopic(e.key, v),
                activeThumbColor: Colors.white,
                activeTrackColor: Brand.gold,
                title: Text(
                  e.value,
                  style: const TextStyle(fontSize: 14.5, color: Brand.brownDark, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  ];
}

class _Note extends StatelessWidget {
  const _Note({required this.icon, required this.text});
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(32, 24, 32, 24),
    child: Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(color: Brand.beige.withValues(alpha: 0.7), shape: BoxShape.circle),
          child: Icon(icon, color: Brand.gold, size: 32),
        ),
        const SizedBox(height: 14),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Brand.gray, fontSize: 13.5, height: 1.5),
        ),
      ],
    ),
  );
}
