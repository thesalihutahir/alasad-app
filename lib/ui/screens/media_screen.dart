import 'package:material_ui/material_ui.dart';

import '../../data/content.dart';
import '../app_scope.dart';
import '../router.dart';
import '../site.dart';
import '../theme.dart';
import '../widgets/smart_text.dart';
import 'audio_play_screen.dart';
import 'ebooks_screen.dart';
import 'podcast_play_screen.dart';
import 'video_screen.dart';

class MediaScreen extends StatefulWidget {
  const MediaScreen({super.key});
  @override
  State<MediaScreen> createState() => _MediaScreenState();
}

class _MediaScreenState extends State<MediaScreen> {
  static const _cols = ['videos', 'audios', 'podcasts', 'ebooks'];
  static const _sections = [
    ('Video Library', 'Lectures, Events & Series', 'assets/images/heroes/media-videos-hero.webp', Icons.videocam_outlined, '/media/videos'),
    ('Audio Archive', 'Sermons, Tafsir & Recitations', 'assets/images/heroes/media-audios-hero.webp', Icons.mic_none_rounded, '/media/audios'),
    ('Podcasts', 'Discussions & Insights', 'assets/images/heroes/media-podcasts-hero.webp', Icons.headphones_outlined, '/media/podcasts'),
    ('Publications', 'Books, Papers & Articles', 'assets/images/heroes/media-ebooks-hero.webp', Icons.menu_book_outlined, '/media/ebooks'),
    ('Photo Gallery', 'Moments & Memories', 'assets/images/heroes/media-gallery-hero.webp', Icons.photo_camera_outlined, '/media/gallery'),
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppScope.of(context).content.loadAll(_cols);
  }

  Doc? _latest(List<Doc> list) {
    if (list.isEmpty) return null;
    final l = [...list]..sort((a, b) => (b.d('createdAt') ?? DateTime(0)).compareTo(a.d('createdAt') ?? DateTime(0)));
    return l.first;
  }

  @override
  Widget build(BuildContext context) {
    final c = AppScope.of(context).content;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final latest = <(String, Doc, IconData, VoidCallback)>[
          if (_latest(c.list('videos')) case final v?) ('Video', v, Icons.play_arrow_rounded, () => push(context, VideoScreen(id: v.id))),
          if (_latest(c.list('audios')) case final a?) ('Audio', a, Icons.mic_none_rounded, () => push(context, AudioPlayScreen(id: a.id))),
          if (_latest(c.list('podcasts')) case final p?) ('Podcast', p, Icons.headphones_outlined, () => push(context, PodcastPlayScreen(id: p.id))),
          if (_latest(c.list('ebooks')) case final e?) ('eBook', e, Icons.menu_book_outlined, () => push(context, EbookScreen(id: e.id))),
        ];
        return SitePage(
          onRefresh: () => c.loadAll(_cols, force: true),
          children: [
            const OfflineNote(),
            const DarkHero(
              image: 'assets/images/heroes/media-overview-hero.webp',
              badge: 'Digital Archive',
              badgeIcon: Icons.local_library_outlined,
              title: 'Media\nResources',
              subtitle: 'Access our archive of knowledge, lectures, and publications. Designed to inspire, educate, and preserve our heritage.',
              height: 450,
            ),
            const SizedBox(height: 56),
            const SectionTitle('Library Sections', eyebrow: 'Browse Content'),
            const SizedBox(height: 32),
            for (final (title, sub, img, icon, path) in _sections) _SectionCard(title: title, subtitle: sub, image: img, icon: icon, onTap: () => go(context, path)),
            const SizedBox(height: 48),
            const SectionTitle('Latest Releases', eyebrow: 'Fresh Content', size: 26),
            const SizedBox(height: 24),
            if (latest.isEmpty && !c.has('videos'))
              const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator(color: Brand.gold)))
            else
              for (final (type, d, icon, onTap) in latest) _ReleaseRow(type: type, doc: d, icon: icon, onTap: onTap),
            const SizedBox(height: 56),
          ],
        );
      },
    );
  }
}

class _SectionCard extends StatelessWidget {
  const _SectionCard({required this.title, required this.subtitle, required this.image, required this.icon, required this.onTap});
  final String title;
  final String subtitle;
  final String image;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 26),
      child: Material(
        clipBehavior: Clip.antiAlias,
        borderRadius: BorderRadius.circular(16),
        elevation: 6,
        shadowColor: Colors.black26,
        child: InkWell(
          onTap: onTap,
          child: SizedBox(
            height: 254,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Img(image),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [Color(0xE6432E16), Color(0x66432E16), Color(0x1A000000)],
                    ),
                  ),
                ),
                Positioned(
                  left: 32,
                  right: 32,
                  bottom: 32,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 46,
                            height: 46,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.1),
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white.withValues(alpha: 0.2)),
                            ),
                            child: Icon(icon, color: Brand.gold, size: 22),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: agencyStyle(32, color: Colors.white, height: 1.0)),
                                const SizedBox(height: 6),
                                Text(subtitle.toUpperCase(),
                                    style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 11, letterSpacing: 2, fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Container(height: 1, color: Colors.white.withValues(alpha: 0.2)),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReleaseRow extends StatelessWidget {
  const _ReleaseRow({required this.type, required this.doc, required this.icon, required this.onTap});
  final String type;
  final Doc doc;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final img = doc.opt('thumbnail') ?? doc.opt('coverUrl') ?? doc.opt('cover');
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFF3F4F6))),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                ClipRRect(borderRadius: BorderRadius.circular(8), child: SizedBox(width: 78, height: 78, child: Img(img))),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Tag(type, size: 9),
                      const SizedBox(height: 6),
                      SmartText(doc.s('title'), maxLines: 2, style: agencyStyle(20, height: 1.15)),
                    ],
                  ),
                ),
                Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(color: Color(0xFFF9FAFB), shape: BoxShape.circle),
                  child: const Icon(Icons.arrow_forward_rounded, size: 15, color: Color(0xFFD1D5DB)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
