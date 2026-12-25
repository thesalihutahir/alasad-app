package org.alasadfoundation.app;

import android.Manifest;
import android.app.Activity;
import android.content.ContentResolver;
import android.content.ContentValues;
import android.content.Context;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.SurfaceTexture;
import android.net.Uri;
import android.os.Build;
import android.os.Environment;
import android.os.Handler;
import android.os.Looper;
import android.provider.MediaStore;
import android.view.Surface;
import android.view.WindowManager;

import androidx.annotation.NonNull;

import com.pedro.common.ConnectChecker;
import com.pedro.common.StreamingStatsReport;
import com.pedro.encoder.input.gl.render.filters.object.ImageObjectFilterRender;
import com.pedro.encoder.input.sources.audio.MicrophoneSource;
import com.pedro.encoder.input.sources.video.Camera2Source;
import com.pedro.library.base.recording.RecordController;
import com.pedro.library.multiple.MultiStream;
import com.pedro.library.multiple.MultiType;
import com.pedro.library.util.QueueAwareBitrateAdapter;

import java.io.File;
import java.io.FileInputStream;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.EventChannel;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.view.TextureRegistry;

/**
 * Going live from the Admin app (RootEncoder). One camera picture, drawn with the overlay
 * (logo and lower third, a transparent picture the app draws), goes to two encoders: the
 * live stream (RTMPS to Facebook) and, when the camera allows it, a sharper copy saved on
 * the phone. Channel "alasad/live":
 *   permissions                                   -> true when camera and microphone are allowed (asks first)
 *   open {width, height, fps, bitrate, recordWidth, recordHeight, recordBitrate, portrait}
 *                                                 -> {textureId, recordWidth, recordHeight}; starts the preview
 *   overlay {png}                                 -> draws that picture over the whole frame (null removes it)
 *   start {url | targets:[{id,url}], recordPath}  -> connects to each; events report how it goes ({type:target,id,state} per platform)
 *   stopTarget {id}                               -> stops one platform; stopStream stops them all (recording goes on)
 *   stop                                          -> {path, bytes}: ends the live and the recording
 *   flip / mute {on}                              -> camera and microphone
 *   keepScreenOn {on}
 *   toGallery {path, name, keep}                  -> copies the recording to the phone's Gallery (Movies/Al-Asad Live)
 *   close                                         -> releases the camera
 * Events on "alasad/live/events": {type: connected|failed|retrying|disconnected|auth|stats|record|error, ...}
 */
final class LiveStreamer implements ConnectChecker {
    private static final int AUDIO_BITRATE = 128_000;
    private static final int RETRIES = 24; // about two minutes at 5 s each

    private static LiveStreamer instance;
    private static MethodChannel.Result pendingPermission;

    private final Activity activity;
    private final TextureRegistry textures;
    private final Handler main = new Handler(Looper.getMainLooper());
    private EventChannel.EventSink sink;

    private MultiStream stream;

    /** Where the live goes: one RTMP connection per platform (Facebook, YouTube...), or one to the relay. */
    private static final int SLOTS = 5;
    private final Slot[] slots = new Slot[SLOTS];
    private TextureRegistry.SurfaceTextureEntry texture;
    private Surface previewSurface;
    private ImageObjectFilterRender overlay;
    final LiveLayers layers = new LiveLayers(() -> stream == null ? null : stream.getGlInterface());
    final ClipMixer mixer = new ClipMixer();

    private static Float flt(Object v) {
        return v instanceof Number ? ((Number) v).floatValue() : null;
    }
    private QueueAwareBitrateAdapter adapter;
    private int videoBitrate;
    private String recordPath;
    private boolean stopping;

    private LiveStreamer(Activity activity, TextureRegistry textures) {
        this.activity = activity;
        this.textures = textures;
    }

    static void register(BinaryMessenger messenger, Activity activity, TextureRegistry textures) {
        final LiveStreamer live = instance = new LiveStreamer(activity, textures);
        new EventChannel(messenger, "alasad/live/events").setStreamHandler(new EventChannel.StreamHandler() {
            @Override
            public void onListen(Object arguments, EventChannel.EventSink events) {
                live.sink = events;
            }

            @Override
            public void onCancel(Object arguments) {
                live.sink = null;
            }
        });
        new MethodChannel(messenger, "alasad/live").setMethodCallHandler((call, result) -> {
            try {
                switch (call.method) {
                    case "permissions":
                        live.permissions(result);
                        break;
                    case "open":
                        result.success(live.open(call.argument("width"), call.argument("height"), call.argument("fps"), call.argument("bitrate"),
                                call.argument("recordWidth"), call.argument("recordHeight"), call.argument("recordBitrate")));
                        break;
                    case "overlay":
                        live.setOverlay(call.argument("png"));
                        result.success(null);
                        break;
                    case "layer":
                        live.layers.set(call.argument("id"), call.argument("png"), call.argument("gif"), call.argument("seq"), call.argument("seqEnd"), call.argument("fps"),
                                flt(call.argument("x")), flt(call.argument("y")), flt(call.argument("w")), flt(call.argument("h")), flt(call.argument("alpha")), call.argument("z"),
                                flt(call.argument("clipL")), flt(call.argument("clipR")));
                        result.success(null);
                        break;
                    case "layerAnim": {
                        final Number ms = call.argument("ms");
                        live.layers.animate(call.argument("id"), flt(call.argument("x")), flt(call.argument("y")), flt(call.argument("w")), flt(call.argument("h")),
                                flt(call.argument("alpha")), flt(call.argument("clipL")), flt(call.argument("clipR")), ms == null ? 400 : ms.longValue(), call.argument("ease"),
                                Boolean.TRUE.equals(call.argument("remove")));
                        result.success(null);
                        break;
                    }
                    case "layerRemove":
                        live.layers.remove(call.argument("id"));
                        result.success(null);
                        break;
                    case "layersClear":
                        live.layers.clear();
                        result.success(null);
                        break;
                    case "start":
                        live.start(call.argument("url"), call.argument("recordPath"), call.argument("targets"));
                        result.success(null);
                        break;
                    case "stop":
                        result.success(live.stop());
                        break;
                    case "flip":
                        if (live.stream != null && live.stream.getVideoSource() instanceof Camera2Source) {
                            ((Camera2Source) live.stream.getVideoSource()).switchCamera();
                        }
                        result.success(null);
                        break;
                    case "zoom": {
                        // Pinch to zoom: level 1 = no zoom, kept inside what the camera allows. Answers {zoom, min, max}.
                        final Map<String, Object> z = new HashMap<>();
                        if (live.stream != null && live.stream.getVideoSource() instanceof Camera2Source) {
                            final Camera2Source cam = (Camera2Source) live.stream.getVideoSource();
                            final android.util.Range<Float> r = cam.getZoomRange();
                            final Number want = call.argument("level");
                            if (want != null && r != null) cam.setZoom(Math.max(r.getLower(), Math.min(r.getUpper(), want.floatValue())));
                            z.put("zoom", (double) cam.getZoom());
                            z.put("min", r == null ? 1.0 : (double) r.getLower());
                            z.put("max", r == null ? 1.0 : (double) r.getUpper());
                        }
                        result.success(z);
                        break;
                    }
                    case "stopStream":
                        // Stop sending to the platforms only: the recording on the phone goes on.
                        live.stopSending();
                        result.success(null);
                        break;
                    case "stopTarget":
                        live.stopTarget(call.argument("id"));
                        result.success(null);
                        break;
                    case "mute": {
                        // Muted in the mixer, so the intro's and outro's sounds still play.
                        live.mixer.micMuted = Boolean.TRUE.equals(call.argument("on"));
                        result.success(null);
                        break;
                    }
                    case "sound": {
                        final byte[] pcm = call.argument("pcm");
                        final Number gain = call.argument("gain");
                        if (pcm == null) live.mixer.stop();
                        else live.mixer.play(pcm, gain == null ? 0.9f : gain.floatValue());
                        result.success(null);
                        break;
                    }
                    case "keepScreenOn": {
                        final Boolean on = call.argument("on");
                        if (Boolean.TRUE.equals(on)) activity.getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                        else activity.getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
                        result.success(null);
                        break;
                    }
                    case "toGallery": {
                        final String path = call.argument("path");
                        final String name = call.argument("name");
                        final Boolean keep = call.argument("keep");
                        new Thread(() -> {
                            try {
                                final Map<String, Object> where = toGallery(activity.getApplicationContext(), path, name, keep != null && keep);
                                live.main.post(() -> result.success(where));
                            } catch (Throwable e) {
                                live.main.post(() -> result.error("gallery_failed", String.valueOf(e.getMessage()), null));
                            }
                        }).start();
                        break;
                    }
                    case "pictureToGallery": {
                        // A made picture (quote flyer) into Pictures/Al-Asad. Android 10+ only; older phones share it instead.
                        final byte[] bytes = call.argument("bytes");
                        final String name = call.argument("name");
                        final String mime = call.argument("mime");
                        new Thread(() -> {
                            try {
                                if (Build.VERSION.SDK_INT < 29) throw new IllegalStateException("old_android");
                                final ContentResolver cr = activity.getContentResolver();
                                final ContentValues v = new ContentValues();
                                v.put(MediaStore.Images.Media.DISPLAY_NAME, name);
                                v.put(MediaStore.Images.Media.MIME_TYPE, mime == null ? "image/png" : mime);
                                v.put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/Al-Asad");
                                v.put(MediaStore.Images.Media.IS_PENDING, 1);
                                final Uri uri = cr.insert(MediaStore.Images.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), v);
                                if (uri == null) throw new IllegalStateException("The Gallery did not accept the picture.");
                                try (OutputStream os = cr.openOutputStream(uri)) {
                                    if (os == null) throw new IllegalStateException("The Gallery did not accept the picture.");
                                    os.write(bytes);
                                } catch (Exception e) {
                                    cr.delete(uri, null, null);
                                    throw e;
                                }
                                final ContentValues done = new ContentValues();
                                done.put(MediaStore.Images.Media.IS_PENDING, 0);
                                cr.update(uri, done, null, null);
                                live.main.post(() -> result.success("Gallery › Al-Asad"));
                            } catch (Throwable e) {
                                live.main.post(() -> result.error("gallery_failed", String.valueOf(e.getMessage()), null));
                            }
                        }).start();
                        break;
                    }
                    case "gallerySize": {
                        // Bytes of a Gallery video the app put there, or -1 when it is gone.
                        final String uri = call.argument("uri");
                        long size = -1;
                        try (android.os.ParcelFileDescriptor fd = activity.getContentResolver().openFileDescriptor(Uri.parse(uri), "r")) {
                            if (fd != null) size = fd.getStatSize();
                        } catch (Throwable ignored) {
                        }
                        result.success(size);
                        break;
                    }
                    case "galleryCopy": {
                        // A Gallery video back into a file the uploader can read (when the phone does not let the app read it in place).
                        final String uri = call.argument("uri");
                        final String out = call.argument("out");
                        new Thread(() -> {
                            try (InputStream in = activity.getContentResolver().openInputStream(Uri.parse(uri)); OutputStream os = new java.io.FileOutputStream(out)) {
                                if (in == null) throw new IllegalStateException("The video is no longer in the Gallery.");
                                final byte[] buf = new byte[1 << 20];
                                int n;
                                while ((n = in.read(buf)) > 0) os.write(buf, 0, n);
                                live.main.post(() -> result.success(out));
                            } catch (Throwable e) {
                                new File(out).delete();
                                live.main.post(() -> result.error("gallery_failed", String.valueOf(e.getMessage()), null));
                            }
                        }).start();
                        break;
                    }
                    case "orientation": {
                        // sensor: the screen turns with the phone even when rotation lock is on;
                        // lock: stays as it is now (once live); free: back to normal.
                        final String mode = call.argument("mode");
                        activity.setRequestedOrientation("sensor".equals(mode) ? android.content.pm.ActivityInfo.SCREEN_ORIENTATION_SENSOR
                                : "lock".equals(mode) ? android.content.pm.ActivityInfo.SCREEN_ORIENTATION_LOCKED
                                : android.content.pm.ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED);
                        result.success(null);
                        break;
                    }
                    case "foreground": {
                        // Keeps the camera, microphone and stream going if the phone is locked or
                        // another app comes to the front during the live.
                        final Boolean on = call.argument("on");
                        final Intent i = new Intent(activity, LiveService.class);
                        if (Boolean.TRUE.equals(on)) {
                            i.putExtra("text", (String) call.argument("text"));
                            if (Build.VERSION.SDK_INT >= 26) activity.startForegroundService(i);
                            else activity.startService(i);
                        } else {
                            activity.stopService(i);
                        }
                        result.success(null);
                        break;
                    }
                    case "close":
                        live.close();
                        result.success(null);
                        break;
                    default:
                        result.notImplemented();
                }
            } catch (Throwable e) {
                result.error("live_failed", String.valueOf(e.getMessage()), null);
            }
        });
    }

    /** Called by AdminActivity with the answer to the camera and microphone question. */
    static void onPermissionResult(int requestCode, @NonNull int[] grantResults) {
        if (requestCode != 7301 || pendingPermission == null) return;
        boolean ok = grantResults.length > 0;
        for (int g : grantResults) ok &= g == PackageManager.PERMISSION_GRANTED;
        pendingPermission.success(ok);
        pendingPermission = null;
    }

    private void permissions(MethodChannel.Result result) {
        final String[] wanted = {Manifest.permission.CAMERA, Manifest.permission.RECORD_AUDIO};
        boolean ok = true;
        for (String p : wanted) ok &= activity.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED;
        if (ok) {
            result.success(true);
            return;
        }
        if (pendingPermission != null) pendingPermission.success(false);
        pendingPermission = result;
        activity.requestPermissions(wanted, 7301);
    }

    private Map<String, Object> open(Integer width, Integer height, Integer fps, Integer bitrate, Integer recordWidth, Integer recordHeight, Integer recordBitrate) {
        close();
        recordPath = null;
        final int w = width == null ? 1280 : width, h = height == null ? 720 : height, f = fps == null ? 30 : fps;
        videoBitrate = bitrate == null ? 3_000_000 : bitrate;
        for (int i = 0; i < SLOTS; i++) slots[i] = new Slot(i);
        // The same pictures are made once and sent to every platform (each upload costs bandwidth).
        stream = new MultiStream(activity.getApplicationContext(), slots, new ConnectChecker[0], new ConnectChecker[0], new ConnectChecker[0]);
        // The picture follows the way the screen is turned when the camera opens (the screen
        // follows the phone, see "orientation"), and stays that way: it is re-opened on a turn
        // before the live, and the screen is locked once live.
        stream.getGlInterface().setAutoHandleOrientation(false);
        for (int i = 0; i < SLOTS; i++) stream.getStreamClient(MultiType.RTMP, i).setReTries(RETRIES);
        // Portrait: the same sizes turned on their side (720x1280 to Facebook).
        final int rotation = com.pedro.encoder.input.video.CameraHelper.getCameraOrientation(activity);
        final boolean portrait = rotation == 90 || rotation == 270;
        int rw = recordWidth == null ? 0 : recordWidth, rh = recordHeight == null ? 0 : recordHeight;
        final int rb = recordBitrate == null ? videoBitrate : recordBitrate;
        boolean ok = false;
        if (rw > w && rh > h) {
            // A sharper copy on the phone, if the camera and the phone's encoders allow it.
            try {
                ok = stream.prepareVideo(w, h, videoBitrate, f, 2, rotation, -1, -1, rw, rh, rb);
            } catch (Throwable e) {
                ok = false;
            }
        }
        if (!ok) {
            rw = w;
            rh = h;
            ok = stream.prepareVideo(w, h, videoBitrate, f, 2, rotation, -1, -1, 0, 0, videoBitrate);
        }
        if (!ok) throw new IllegalStateException("This phone's camera could not start at " + h + "p.");
        if (!stream.prepareAudio(44100, true, AUDIO_BITRATE, true, true)) throw new IllegalStateException("The microphone could not start.");
        if (stream.getAudioSource() instanceof MicrophoneSource) ((MicrophoneSource) stream.getAudioSource()).setAudioEffect(mixer);
        mixer.stop();
        adapter = new QueueAwareBitrateAdapter(videoBitrate + AUDIO_BITRATE, rate -> {
            if (stream != null) stream.setVideoBitrateOnFly(Math.max(300_000, rate - AUDIO_BITRATE));
        });
        texture = textures.createSurfaceTexture();
        final SurfaceTexture st = texture.surfaceTexture();
        final int pw = portrait ? h : w, ph = portrait ? w : h;
        st.setDefaultBufferSize(pw, ph);
        previewSurface = new Surface(st);
        stream.startPreview(previewSurface, pw, ph);
        layers.reset();
        overlay = new ImageObjectFilterRender();
        stream.getGlInterface().addFilter(overlay);
        overlay.setScale(100f, 100f);
        overlay.setPosition(0f, 0f);
        final Map<String, Object> out = new HashMap<>();
        out.put("textureId", texture.id());
        out.put("recordWidth", rw);
        out.put("recordHeight", rh);
        out.put("portrait", portrait);
        return out;
    }

    private void setOverlay(byte[] png) {
        if (overlay == null) return;
        if (png == null || png.length == 0) {
            overlay.setImage(Bitmap.createBitmap(2, 2, Bitmap.Config.ARGB_8888));
            return;
        }
        final Bitmap b = BitmapFactory.decodeByteArray(png, 0, png.length);
        if (b != null) overlay.setImage(b);
    }

    private void start(String url, String path, List<Map<String, Object>> targets) {
        if (stream == null) throw new IllegalStateException("The camera is not ready.");
        stopping = false;
        // A new recording only when a path is given; trying the live again keeps the running one.
        if (path != null && !path.isEmpty() && !stream.isRecording()) {
            final File parent = new File(path).getParentFile();
            if (parent != null) parent.mkdirs();
            recordPath = path;
            stream.startRecord(path, null, new RecordController.Listener() {
                @Override
                public void onStatusChange(@NonNull RecordController.Status status) {
                    emit("record", "status", status.name().toLowerCase());
                }

                @Override
                public void onError(Exception e) {
                    emit("record", "status", "error", "reason", e == null ? "" : String.valueOf(e.getMessage()));
                }
            });
        }
        final List<String[]> want = new ArrayList<>();
        if (targets != null) {
            for (Map<String, Object> t : targets) {
                final Object u = t.get("url");
                if (u instanceof String && !((String) u).isEmpty()) want.add(new String[]{String.valueOf(t.get("id")), (String) u});
            }
        } else if (url != null && !url.isEmpty()) {
            want.add(new String[]{"main", url});
        }
        // The first one is the main one: its state is the live's state (as before); the others report as "target".
        for (int i = 0; i < Math.min(SLOTS, want.size()); i++) {
            final Slot sl = slots[i];
            final boolean same = want.get(i)[1].equals(sl.url);
            sl.id = want.get(i)[0];
            sl.url = want.get(i)[1];
            sl.stopping = false;
            // Trying again starts only the ones that are not sending.
            if (same && sl.sending) continue;
            if (sl.sending) stream.stopStream(MultiType.RTMP, i);
            stream.startStream(MultiType.RTMP, i, sl.url);
            sl.sending = true;
        }
        // Platforms no longer chosen stop.
        for (int i = want.size(); i < SLOTS; i++) {
            if (slots[i].url != null) stopTarget(slots[i].id);
        }
    }

    /** Stops sending to every platform; the recording goes on. */
    private void stopSending() {
        if (stream == null) return;
        for (int i = 0; i < SLOTS; i++) {
            final Slot sl = slots[i];
            if (sl == null) continue;
            sl.stopping = true;
            try {
                if (sl.sending) stream.stopStream(MultiType.RTMP, i);
            } catch (Throwable ignored) {
            }
            sl.sending = false;
            sl.url = null;
        }
    }

    /** Stops one platform only (the others go on). */
    private void stopTarget(String id) {
        if (stream == null || id == null) return;
        for (int i = 0; i < SLOTS; i++) {
            final Slot sl = slots[i];
            if (sl == null || !id.equals(sl.id)) continue;
            sl.stopping = true;
            if (sl.sending) stream.stopStream(MultiType.RTMP, i);
            sl.sending = false;
            sl.url = null;
            emit("target", "id", id, "state", "stopped");
        }
    }

    /** One platform's connection. The first one also drives the live's own state and the bitrate. */
    private final class Slot implements ConnectChecker {
        final int index;
        String id = "";
        String url;
        boolean stopping;

        /** Started and not stopped (also while retrying). */
        boolean sending;

        Slot(int index) {
            this.index = index;
        }

        private boolean main() {
            return index == 0;
        }

        @Override
        public void onConnectionStarted(@NonNull String u) {
            emit("target", "id", id, "state", "connecting");
            if (main()) LiveStreamer.this.onConnectionStarted(u);
        }

        @Override
        public void onConnectionSuccess() {
            emit("target", "id", id, "state", "connected");
            if (main()) LiveStreamer.this.onConnectionSuccess();
        }

        @Override
        public void onConnectionFailed(@NonNull String reason) {
            if (stopping || LiveStreamer.this.stopping || stream == null) return;
            if (stream.getStreamClient(MultiType.RTMP, index).reTry(5000, reason, null)) {
                emit("target", "id", id, "state", "retrying", "reason", reason);
                if (main()) emit("retrying", "reason", reason);
            } else {
                main.post(() -> {
                    if (stream != null && sending) stream.stopStream(MultiType.RTMP, index);
                    sending = false;
                });
                emit("target", "id", id, "state", "failed", "reason", reason);
                if (main()) emit("failed", "reason", reason);
            }
        }

        @Override
        public void onDisconnect() {
            emit("target", "id", id, "state", "disconnected");
            if (main()) LiveStreamer.this.onDisconnect();
        }

        @Override
        public void onAuthError() {
            emit("target", "id", id, "state", "auth");
            if (main()) LiveStreamer.this.onAuthError();
        }

        @Override
        public void onAuthSuccess() {
        }

        @Override
        public void onStreamingStats(@NonNull StreamingStatsReport report) {
            if (main()) LiveStreamer.this.onStreamingStats(report);
        }
    }

    private Map<String, Object> stop() {
        stopping = true;
        final Map<String, Object> out = new HashMap<>();
        if (stream != null) {
            stopSending();
            if (stream.isRecording()) stream.stopRecord();
        }
        out.put("path", recordPath);
        out.put("bytes", recordPath == null ? 0L : new File(recordPath).length());
        return out;
    }

    private void close() {
        if (stream != null) {
            try {
                stop();
                if (stream.isOnPreview()) stream.stopPreview();
                stream.release();
            } catch (Throwable ignored) {
            }
            stream = null;
        }
        overlay = null;
        layers.reset();
        if (previewSurface != null) {
            previewSurface.release();
            previewSurface = null;
        }
        if (texture != null) {
            texture.release();
            texture = null;
        }
    }

    /** Moves a finished recording into the Gallery: Movies/Al-Asad Live. Returns where it went. */
    /**
     * Puts a finished recording into the Gallery: Movies/Al-Asad Live. Unless [keep], the app's
     * own copy is removed only after the Gallery copy is checked to be complete, so there is
     * always exactly one whole copy. Returns {where, uri, path, bytes}.
     */
    private static Map<String, Object> toGallery(Context context, String path, String name, boolean keep) throws Exception {
        final File src = new File(path);
        if (!src.exists()) throw new IllegalStateException("The recording is no longer on this phone.");
        final long size = src.length();
        final String file = (name == null || name.isEmpty() ? src.getName() : name.replaceAll("[\\\\/:*?\"<>|]", " ").trim() + ".mp4");
        final Map<String, Object> out = new HashMap<>();
        if (Build.VERSION.SDK_INT >= 29) {
            final ContentResolver cr = context.getContentResolver();
            final ContentValues v = new ContentValues();
            v.put(MediaStore.Video.Media.DISPLAY_NAME, file);
            v.put(MediaStore.Video.Media.MIME_TYPE, "video/mp4");
            v.put(MediaStore.Video.Media.RELATIVE_PATH, Environment.DIRECTORY_MOVIES + "/Al-Asad Live");
            v.put(MediaStore.Video.Media.IS_PENDING, 1);
            final Uri uri = cr.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), v);
            if (uri == null) throw new IllegalStateException("The Gallery did not accept the video.");
            long copied = 0;
            try (InputStream in = new FileInputStream(src); OutputStream os = cr.openOutputStream(uri)) {
                if (os == null) throw new IllegalStateException("The Gallery did not accept the video.");
                final byte[] buf = new byte[1 << 20];
                int n;
                while ((n = in.read(buf)) > 0) {
                    os.write(buf, 0, n);
                    copied += n;
                }
                os.flush();
            } catch (Exception e) {
                cr.delete(uri, null, null);
                throw e;
            }
            final ContentValues done = new ContentValues();
            done.put(MediaStore.Video.Media.IS_PENDING, 0);
            cr.update(uri, done, null, null);
            long stored = -1;
            try (android.os.ParcelFileDescriptor fd = cr.openFileDescriptor(uri, "r")) {
                if (fd != null) stored = fd.getStatSize();
            } catch (Throwable ignored) {
            }
            String where = "";
            try (android.database.Cursor c = cr.query(uri, new String[] {MediaStore.Video.Media.DATA}, null, null, null)) {
                if (c != null && c.moveToFirst()) where = c.getString(0);
            } catch (Throwable ignored) {
            }
            final boolean whole = copied == size && stored == size;
            //noinspection ResultOfMethodCallIgnored
            if (!keep && whole) src.delete();
            out.put("where", "Gallery › Al-Asad Live");
            out.put("uri", uri.toString());
            out.put("path", where == null ? "" : where);
            out.put("bytes", stored);
            out.put("moved", !keep && whole);
            return out;
        }
        // Older Android: it stays in the app's own folder, which file managers can open.
        out.put("where", src.getAbsolutePath());
        out.put("uri", "");
        out.put("path", src.getAbsolutePath());
        out.put("bytes", size);
        out.put("moved", false);
        return out;
    }

    private void emit(String type, Object... kv) {
        final Map<String, Object> m = new HashMap<>();
        m.put("type", type);
        for (int i = 0; i + 1 < kv.length; i += 2) m.put(String.valueOf(kv[i]), kv[i + 1]);
        main.post(() -> {
            if (sink != null) sink.success(m);
        });
    }

    // ---- ConnectChecker -------------------------------------------------------------------

    @Override
    public void onConnectionStarted(@NonNull String url) {
        if (adapter != null) adapter.reset();
        emit("connecting");
    }

    @Override
    public void onConnectionSuccess() {
        emit("connected");
    }

    @Override
    public void onConnectionFailed(@NonNull String reason) {
        // Each platform's Slot handles its own failures and retries.
    }

    @Override
    public void onDisconnect() {
        emit("disconnected");
    }

    @Override
    public void onAuthError() {
        emit("auth");
    }

    @Override
    public void onAuthSuccess() {
    }

    @Override
    public void onStreamingStats(@NonNull StreamingStatsReport report) {
        main.post(() -> {
            if (adapter != null) adapter.onStreamingStats(report);
        });
        emit("stats", "bps", report.getSmoothedBitrate(), "throughput", report.getThroughput().name().toLowerCase(), "queue", report.getQueueBytesOut(),
                "congestion", (double) report.getQueueCongestionPercent(), "recordBytes", recordPath == null ? 0L : new File(recordPath).length());
    }
}
