package org.alasadfoundation.app;

import android.content.Context;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.Rect;
import android.graphics.RectF;
import android.media.MediaExtractor;
import android.media.MediaFormat;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.os.Build;
import android.os.Handler;
import android.os.Looper;
import android.os.StatFs;

import androidx.annotation.OptIn;
import androidx.media3.common.Effect;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MimeTypes;
import androidx.media3.common.audio.AudioProcessor;
import androidx.media3.common.audio.ChannelMixingAudioProcessor;
import androidx.media3.common.audio.ChannelMixingMatrix;
import androidx.media3.common.audio.SonicAudioProcessor;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.effect.CanvasOverlay;
import androidx.media3.effect.FrameDropEffect;
import androidx.media3.effect.OverlayEffect;
import androidx.media3.effect.TextureOverlay;
import com.google.common.collect.ImmutableList;
import androidx.media3.effect.Presentation;
import androidx.media3.transformer.AudioEncoderSettings;
import androidx.media3.transformer.Composition;
import androidx.media3.transformer.DefaultEncoderFactory;
import androidx.media3.transformer.EditedMediaItem;
import androidx.media3.transformer.Effects;
import androidx.media3.transformer.ExportException;
import androidx.media3.transformer.ExportResult;
import androidx.media3.transformer.ProgressHolder;
import androidx.media3.transformer.Transformer;
import androidx.media3.transformer.VideoEncoderSettings;

import java.io.File;
import java.io.FileOutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;

/**
 * Makes lecture videos smaller on the phone before they are uploaded, with the phone's own
 * hardware encoder (Media3 Transformer). Same settings as the website's Admin: H.264 with the
 * short side at most 480 or 720, AAC mono 44.1 kHz 64 kbps, a key frame every 4 seconds and at
 * most 30 frames a second. Channel "alasad/video":
 *   probe {path}                                  -> {durationMs, width, height, videoMime, audioMime, container, frameRate,
 *                                                    audioChannels, audioRate}
 *   slim {path, out, side, bitrate, audioBitrate} -> {bytes}; progress via "progress" calls (0..1)
 *   cancel                                        -> stops a running slim
 *   frame {path, out, atMs, maxSide}              -> {width, height}: a JPEG picture for the cover
 *   freeSpace {path}                              -> bytes free on that disk
 *   keepAlive {title, text, progress}             -> keeps the app running with a notification
 *   release                                       -> removes that notification
 */
@OptIn(markerClass = UnstableApi.class)
final class VideoSlimmer {
    private static Transformer running;
    private static MethodChannel.Result pending;
    private static Handler poller;

    static void register(BinaryMessenger messenger, Context context) {
        final Context app = context.getApplicationContext();
        final MethodChannel channel = new MethodChannel(messenger, "alasad/video");
        final Handler main = new Handler(Looper.getMainLooper());
        channel.setMethodCallHandler((call, result) -> {
            switch (call.method) {
                case "probe": {
                    final String path = call.argument("path");
                    new Thread(() -> {
                        try {
                            final Map<String, Object> info = probe(path);
                            main.post(() -> result.success(info));
                        } catch (Throwable e) {
                            main.post(() -> result.error("probe_failed", String.valueOf(e.getMessage()), null));
                        }
                    }, "video-probe").start();
                    break;
                }
                case "frame": {
                    final String path = call.argument("path");
                    final String out = call.argument("out");
                    final Number at = call.argument("atMs");
                    final Number maxSide = call.argument("maxSide");
                    new Thread(() -> {
                        try {
                            final Map<String, Object> info = frame(path, out, at == null ? 0 : at.longValue(), maxSide == null ? 1280 : maxSide.intValue());
                            main.post(() -> result.success(info));
                        } catch (Throwable e) {
                            new File(out).delete();
                            main.post(() -> result.error("frame_failed", String.valueOf(e.getMessage()), null));
                        }
                    }, "video-frame").start();
                    break;
                }
                case "freeSpace": {
                    try {
                        final String path = call.argument("path");
                        result.success(new StatFs(path).getAvailableBytes());
                    } catch (Throwable e) {
                        result.success(-1L);
                    }
                    break;
                }
                case "slim": {
                    if (running != null) {
                        result.error("busy", "Another video is being prepared.", null);
                        break;
                    }
                    try {
                        slim(app, call.argument("path"), call.argument("out"), num(call.argument("side"), 480),
                                num(call.argument("bitrate"), 600_000), num(call.argument("audioBitrate"), 64_000),
                                call.argument("imprint"), num(call.argument("startMs"), 0), num(call.argument("endMs"), 0), channel, result);
                    } catch (Throwable e) {
                        running = null;
                        pending = null;
                        result.error("slim_failed", String.valueOf(e.getMessage()), null);
                    }
                    break;
                }
                case "cancel": {
                    if (running != null) {
                        try {
                            running.cancel();
                        } catch (Throwable ignored) {
                        }
                        running = null;
                    }
                    stopPolling();
                    // cancel() calls no listener: answer the waiting call here.
                    if (pending != null) {
                        pending.error("cancelled", "Cancelled", null);
                        pending = null;
                    }
                    result.success(null);
                    break;
                }
                case "keepAlive": {
                    final Intent i = new Intent(app, VideoWorkService.class);
                    i.putExtra("title", (String) call.argument("title"));
                    i.putExtra("text", (String) call.argument("text"));
                    final Number p = call.argument("progress");
                    i.putExtra("progress", p == null ? -1 : p.intValue());
                    try {
                        if (Build.VERSION.SDK_INT >= 26) {
                            app.startForegroundService(i);
                        } else {
                            app.startService(i);
                        }
                        result.success(true);
                    } catch (Throwable e) {
                        // Android can refuse while the app is in the background: the work goes on regardless.
                        result.success(false);
                    }
                    break;
                }
                case "release": {
                    app.stopService(new Intent(app, VideoWorkService.class));
                    result.success(null);
                    break;
                }
                default:
                    result.notImplemented();
            }
        });
    }

    private static int num(Object v, int fallback) {
        return v instanceof Number ? ((Number) v).intValue() : fallback;
    }

    static Map<String, Object> probe(String path) throws Exception {
        final Map<String, Object> info = new HashMap<>();
        final MediaMetadataRetriever r = new MediaMetadataRetriever();
        try {
            r.setDataSource(path);
            info.put("durationMs", parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)));
            long w = parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH));
            long h = parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT));
            final long rot = parse(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION));
            if (rot == 90 || rot == 270) {
                final long t = w;
                w = h;
                h = t;
            }
            info.put("width", w);
            info.put("height", h);
            final String container = r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_MIMETYPE);
            info.put("container", container == null ? "" : container);
        } finally {
            try {
                r.release();
            } catch (Throwable ignored) {
            }
        }
        final MediaExtractor ex = new MediaExtractor();
        try {
            ex.setDataSource(path);
            String video = "";
            String audio = "";
            double fps = 0;
            int channels = 0;
            int rate = 0;
            for (int i = 0; i < ex.getTrackCount(); i++) {
                final MediaFormat f = ex.getTrackFormat(i);
                final String mime = f.getString(MediaFormat.KEY_MIME);
                if (mime == null) continue;
                if (mime.startsWith("video/") && video.isEmpty()) {
                    video = mime;
                    if (f.containsKey(MediaFormat.KEY_FRAME_RATE)) {
                        try {
                            fps = f.getInteger(MediaFormat.KEY_FRAME_RATE);
                        } catch (ClassCastException e) {
                            fps = f.getFloat(MediaFormat.KEY_FRAME_RATE);
                        }
                    }
                } else if (mime.startsWith("audio/") && audio.isEmpty()) {
                    audio = mime;
                    if (f.containsKey(MediaFormat.KEY_CHANNEL_COUNT)) channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT);
                    if (f.containsKey(MediaFormat.KEY_SAMPLE_RATE)) rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE);
                }
            }
            info.put("videoMime", video);
            info.put("audioMime", audio);
            info.put("frameRate", fps);
            info.put("audioChannels", channels);
            info.put("audioRate", rate);
        } finally {
            ex.release();
        }
        return info;
    }

    private static long parse(String s) {
        try {
            return s == null ? 0 : Long.parseLong(s.trim());
        } catch (NumberFormatException e) {
            return 0;
        }
    }

    /** Nearly black, or almost one colour (a title card, a black lead-in). */
    private static boolean flat(Bitmap b) {
        final Bitmap small = Bitmap.createScaledBitmap(b, 32, 18, true);
        double sum = 0, sq = 0;
        final int n = 32 * 18;
        for (int y = 0; y < 18; y++) {
            for (int x = 0; x < 32; x++) {
                final int p = small.getPixel(x, y);
                final double l = 0.299 * ((p >> 16) & 255) + 0.587 * ((p >> 8) & 255) + 0.114 * (p & 255);
                sum += l;
                sq += l * l;
            }
        }
        if (small != b) small.recycle();
        final double mean = sum / n;
        final double sd = Math.sqrt(Math.max(0, sq / n - mean * mean));
        return mean < 18 || sd < 6;
    }

    private static Map<String, Object> frame(String path, String out, long atMs, int maxSide) throws Exception {
        final MediaMetadataRetriever r = new MediaMetadataRetriever();
        try {
            // A local file, or the uploaded video's short-lived link (for items that have no cover yet).
            if (path.startsWith("https://")) r.setDataSource(path, new HashMap<String, String>());
            else r.setDataSource(path);
            // 10% in (capped at 60 s); a nearly black or one-colour frame tries 25%, then 50% (same rule as the website).
            long durMs = 0;
            try {
                durMs = Long.parseLong(r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION));
            } catch (Throwable ignored) {
            }
            final long[] times = durMs > 0 ? new long[] {atMs, durMs / 4, durMs / 2} : new long[] {atMs};
            Bitmap b = null;
            for (long t : times) {
                final Bitmap c = r.getFrameAtTime(t * 1000, MediaMetadataRetriever.OPTION_CLOSEST_SYNC);
                if (c == null) continue;
                if (b != null) b.recycle();
                b = c;
                if (!flat(c)) break;
            }
            if (b == null) b = r.getFrameAtTime();
            if (b == null) throw new IllegalStateException("no picture");
            final int longest = Math.max(b.getWidth(), b.getHeight());
            if (longest > maxSide) {
                final float s = maxSide / (float) longest;
                final Bitmap scaled = Bitmap.createScaledBitmap(b, Math.round(b.getWidth() * s), Math.round(b.getHeight() * s), true);
                b.recycle();
                b = scaled;
            }
            try (FileOutputStream os = new FileOutputStream(out)) {
                b.compress(Bitmap.CompressFormat.JPEG, 85, os);
            }
            final Map<String, Object> info = new HashMap<>();
            info.put("width", b.getWidth());
            info.put("height", b.getHeight());
            b.recycle();
            return info;
        } finally {
            try {
                r.release();
            } catch (Throwable ignored) {
            }
        }
    }

    /**
     * The foundation's imprint drawn into every frame (a full-frame design: logo top right, name in
     * the middle, artwork bottom left). The same fit as the website: scale = min(W / artW, H / artH),
     * in three bands, so on 16:9 and 9:16 it is exactly the full frame and on other shapes the
     * corners stay in the corners.
     */
    static final class ImprintOverlay extends CanvasOverlay {
        private final Bitmap art;
        private int drawnW, drawnH;

        ImprintOverlay(Bitmap art) {
            super(/* useInputFrameSize= */ true);
            this.art = art;
        }

        @Override
        public void onDraw(Canvas c, long presentationTimeUs) {
            final int W = c.getWidth(), H = c.getHeight();
            if (W == drawnW && H == drawnH) return; // the picture never changes: draw it once
            drawnW = W;
            drawnH = H;
            c.drawColor(0, android.graphics.PorterDuff.Mode.CLEAR);
            drawImprint(c, art, W, H);
        }
    }

    static void drawImprint(Canvas c, Bitmap art, int W, int H) {
        final int aw = art.getWidth(), ah = art.getHeight();
        final float scale = Math.min(W / (float) aw, H / (float) ah);
        final Paint p = new Paint(Paint.FILTER_BITMAP_FLAG | Paint.ANTI_ALIAS_FLAG);
        final float w = aw * scale, h = ah * scale;
        final int c1 = Math.round(ah * 0.4f), c2 = Math.round(ah * 0.8f);
        // Three bands (the art is empty at 40% and 80%), as on the website:
        // rows 0-40% in the top-right corner,
        c.drawBitmap(art, new Rect(0, 0, aw, c1), new RectF(W - w, 0, W, 0.4f * h), p);
        // rows 40-80% (the faint name) centred across, its middle at 60% of the height,
        final float my = 0.6f * H - 0.2f * h;
        c.drawBitmap(art, new Rect(0, c1, aw, c2), new RectF((W - w) / 2, my, (W + w) / 2, my + 0.4f * h), p);
        // rows 80-100% in the bottom-left corner.
        c.drawBitmap(art, new Rect(0, c2, aw, ah), new RectF(0, H - 0.2f * h, w, H), p);
    }

    private static void slim(Context app, String path, String out, int side, int bitrate, int audioBitrate, byte[] imprint,
                             int startMs, int endMs, MethodChannel channel, MethodChannel.Result result) throws Exception {
        final Map<String, Object> info = probe(path);
        final long w = (Long) info.get("width");
        final long h = (Long) info.get("height");
        final double fps = (Double) info.get("frameRate");
        final boolean hasAudio = !((String) info.get("audioMime")).isEmpty();

        final List<Effect> video = new ArrayList<>();
        // Never enlarge: only shrink when the short side is bigger than the target.
        if (side > 0 && Math.min(w, h) > side) video.add(Presentation.createForShortSide(side));
        if (fps > 31) video.add(FrameDropEffect.createDefaultFrameDropEffect(30f));
        // After resizing, so the imprint is drawn at the size of the final video.
        if (imprint != null && imprint.length > 0) {
            final Bitmap art = BitmapFactory.decodeByteArray(imprint, 0, imprint.length);
            if (art != null) video.add(new OverlayEffect(ImmutableList.<TextureOverlay>of(new ImprintOverlay(art))));
        }

        final List<AudioProcessor> audio = new ArrayList<>();
        if (hasAudio) {
            final ChannelMixingAudioProcessor mono = new ChannelMixingAudioProcessor();
            for (int n = 1; n <= 6; n++) mono.putChannelMixingMatrix(ChannelMixingMatrix.createForConstantPower(n, 1));
            audio.add(mono);
            final SonicAudioProcessor rate = new SonicAudioProcessor();
            rate.setOutputSampleRateHz(44100);
            audio.add(rate);
        }

        // Trim: only the part between startMs and endMs goes into the new file.
        final MediaItem.ClippingConfiguration.Builder clip = new MediaItem.ClippingConfiguration.Builder();
        if (startMs > 0) clip.setStartPositionMs(startMs);
        if (endMs > 0) clip.setEndPositionMs(endMs);
        final MediaItem source = new MediaItem.Builder().setUri(Uri.fromFile(new File(path))).setClippingConfiguration(clip.build()).build();
        final EditedMediaItem item = new EditedMediaItem.Builder(source)
                .setEffects(new Effects(audio, video))
                .build();
        final DefaultEncoderFactory encoders = new DefaultEncoderFactory.Builder(app)
                .setEnableFallback(true)
                .setRequestedVideoEncoderSettings(new VideoEncoderSettings.Builder().setBitrate(bitrate).setiFrameIntervalSeconds(4f).build())
                .setRequestedAudioEncoderSettings(new AudioEncoderSettings.Builder().setBitrate(audioBitrate).build())
                .build();
        final Transformer.Builder builder = new Transformer.Builder(app)
                .setVideoMimeType(MimeTypes.VIDEO_H264)
                .setEncoderFactory(encoders)
                .addListener(new Transformer.Listener() {
                    @Override
                    public void onCompleted(Composition composition, ExportResult exportResult) {
                        running = null;
                        stopPolling();
                        if (pending != result) return;
                        pending = null;
                        final Map<String, Object> done = new HashMap<>();
                        done.put("bytes", new File(out).length());
                        result.success(done);
                    }

                    @Override
                    public void onError(Composition composition, ExportResult exportResult, ExportException e) {
                        running = null;
                        stopPolling();
                        new File(out).delete();
                        if (pending != result) return;
                        pending = null;
                        result.error("slim_failed", String.valueOf(e.getMessage()), e.getErrorCodeName());
                    }
                });
        if (hasAudio) builder.setAudioMimeType(MimeTypes.AUDIO_AAC);
        final Transformer t = builder.build();
        running = t;
        pending = result;
        new File(out).delete();
        t.start(item, out);

        // Report progress twice a second while it runs.
        final Handler handler = new Handler(Looper.getMainLooper());
        poller = handler;
        final ProgressHolder holder = new ProgressHolder();
        handler.post(new Runnable() {
            @Override
            public void run() {
                if (running != t || poller != handler) return;
                final int state = t.getProgress(holder);
                if (state == Transformer.PROGRESS_STATE_AVAILABLE) channel.invokeMethod("progress", holder.progress / 100.0);
                if (state != Transformer.PROGRESS_STATE_NOT_STARTED) handler.postDelayed(this, 500);
            }
        });
    }

    private static void stopPolling() {
        if (poller != null) poller.removeCallbacksAndMessages(null);
        poller = null;
    }
}
