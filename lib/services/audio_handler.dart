import 'dart:async';
import 'dart:io';
import 'dart:ui' show Color;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';

/// Connects the app's player to Android's media controls (notification shade,
/// lock screen, headphones, car). Android draws the card itself; the app
/// chooses its artwork, text, colour and buttons.
class AefAudioHandler extends BaseAudioHandler with SeekHandler {
  AefAudioHandler(this.player) {
    player.playbackEventStream.listen((_) => _broadcast(), onError: (Object _, StackTrace _) => _broadcast());
    player.playingStream.listen((_) => _broadcast());
    player.sequenceStateStream.listen((_) {
      _publishItem();
      _broadcast();
    });
    player.durationStream.listen((_) => _publishItem());
  }

  final AudioPlayer player;

  /// Branded artwork for audios without their own cover (a file:// URI).
  static Uri? fallbackArt;

  static const back10 = MediaControl(androidIcon: 'drawable/ic_replay_10', label: 'Back 10 seconds', action: MediaAction.rewind);
  static const forward30 = MediaControl(androidIcon: 'drawable/ic_forward_30', label: 'Forward 30 seconds', action: MediaAction.fastForward);

  void _publishItem() {
    final tag = player.sequenceState.currentSource?.tag;
    if (tag is! MediaItem) return;
    final item = tag.copyWith(duration: player.duration ?? tag.duration, artUri: tag.artUri ?? fallbackArt);
    // MediaItem equality only compares ids, so check the fields that change.
    final cur = mediaItem.value;
    if (cur == null || cur.id != item.id || cur.duration != item.duration || cur.artUri != item.artUri) mediaItem.add(item);
  }

  void _broadcast() {
    final playing = player.playing;
    final controls = <MediaControl>[
      if (player.hasPrevious) MediaControl.skipToPrevious,
      if (playing) MediaControl.pause else MediaControl.play,
      if (player.hasNext) MediaControl.skipToNext,
      back10,
      forward30,
    ];
    // Older Android shows three buttons when the card is folded.
    final play = controls.indexWhere((c) => c.action == MediaAction.play || c.action == MediaAction.pause);
    final compact = player.hasPrevious || player.hasNext
        ? [for (var i = 0; i < controls.length; i++) if (controls[i] != back10 && controls[i] != forward30) i]
        : [controls.indexOf(back10), play, controls.indexOf(forward30)];
    compact.sort();
    playbackState.add(playbackState.value.copyWith(
      controls: controls,
      systemActions: const {MediaAction.seek, MediaAction.seekForward, MediaAction.seekBackward},
      androidCompactActionIndices: compact.take(3).toList(),
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[player.processingState]!,
      playing: playing,
      updatePosition: player.position,
      bufferedPosition: player.bufferedPosition,
      speed: player.speed,
      queueIndex: player.currentIndex,
    ));
  }

  @override
  Future<void> play() => player.play();

  @override
  Future<void> pause() => player.pause();

  @override
  Future<void> seek(Duration position) => player.seek(position);

  @override
  Future<void> skipToNext() => player.seekToNext();

  @override
  Future<void> skipToPrevious() async {
    if (player.position > const Duration(seconds: 5) || !player.hasPrevious) {
      await player.seek(Duration.zero);
    } else {
      await player.seekToPrevious();
    }
  }

  @override
  Future<void> skipToQueueItem(int index) => player.seek(Duration.zero, index: index);

  @override
  Future<void> stop() async {
    await player.stop();
    await super.stop();
  }

  /// Starts the media service. Call once, before the app runs.
  static Future<AefAudioHandler> start(AudioPlayer player) async {
    await _prepareArt();
    return AudioService.init(
      builder: () => AefAudioHandler(player),
      config: const AudioServiceConfig(
        androidNotificationChannelId: 'org.alasadfoundation.app.audio',
        androidNotificationChannelName: 'Audio playback',
        androidNotificationChannelDescription: 'Controls for the lecture that is playing.',
        androidNotificationIcon: 'drawable/ic_notification',
        notificationColor: Color(0xFFD17600),
        androidNotificationOngoing: true,
        androidStopForegroundOnPause: true,
        rewindInterval: Duration(seconds: 10),
        fastForwardInterval: Duration(seconds: 30),
        artDownscaleWidth: 512,
        artDownscaleHeight: 512,
      ),
    );
  }

  static Future<void> _prepareArt() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final f = File('${dir.path}/now_playing_v2.jpg');
      if (!await f.exists()) {
        final data = await rootBundle.load('assets/images/now_playing.jpg');
        await f.writeAsBytes(data.buffer.asUint8List(), flush: true);
      }
      fallbackArt = f.uri;
    } catch (_) {}
  }
}
