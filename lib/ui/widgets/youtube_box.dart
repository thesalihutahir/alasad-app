import 'package:material_ui/material_ui.dart' hide Text;
import 'package:alasad_app/l10n/text.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../router.dart';
import '../site.dart';
import '../theme.dart';

/// Embedded YouTube player (needs internet). Offline it shows the thumbnail
/// and a note, because YouTube videos cannot be saved in the app.
class YoutubeBox extends StatefulWidget {
  const YoutubeBox({super.key, required this.videoId, this.thumbnail});
  final String videoId;
  final String? thumbnail;

  @override
  State<YoutubeBox> createState() => _YoutubeBoxState();
}

class _YoutubeBoxState extends State<YoutubeBox> {
  YoutubePlayerController? _c;

  void _start() {
    setState(() {
      _c = YoutubePlayerController.fromVideoId(videoId: widget.videoId, autoPlay: true, params: const YoutubePlayerParams(showFullscreenButton: true, strictRelatedVideos: true, playsInline: true));
    });
  }

  @override
  void dispose() {
    _c?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = _c;
    return AspectRatio(
      aspectRatio: 16 / 9,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: c != null
            ? YoutubePlayer(controller: c, aspectRatio: 16 / 9)
            : GestureDetector(
                onTap: _start,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Img(widget.thumbnail ?? 'https://img.youtube.com/vi/${widget.videoId}/hqdefault.jpg'),
                    Container(color: Colors.black.withValues(alpha: 0.25)),
                    Center(
                      child: Container(
                        width: 68,
                        height: 68,
                        decoration: const BoxDecoration(color: Brand.gold, shape: BoxShape.circle),
                        child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 40),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: Material(
                        color: Colors.black54,
                        shape: const StadiumBorder(),
                        child: InkWell(
                          customBorder: const StadiumBorder(),
                          onTap: () => openExternal('https://www.youtube.com/watch?v=${widget.videoId}'),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                            child: Text(
                              'Open in YouTube',
                              style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
