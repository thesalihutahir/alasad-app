package org.alasadfoundation.app;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Rect;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Looper;
import android.os.SystemClock;

import com.pedro.encoder.input.gl.render.filters.object.BaseObjectFilterRender;
import com.pedro.encoder.input.gl.render.filters.object.GifObjectFilterRender;
import com.pedro.encoder.input.gl.render.filters.object.ImageObjectFilterRender;
import com.pedro.library.view.GlStreamInterface;

import java.io.ByteArrayInputStream;
import java.nio.ByteBuffer;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.function.Supplier;

/**
 * The pictures drawn over the camera, each its own layer (imprint, lower third, tag, pictures and
 * GIFs, the intro and outro). They are drawn in the stream and in the recording alike. Positions
 * and sizes are percentages of the frame (x, y: top left corner). Moves, fades and size changes
 * are animated here, on the phone's own clock, so the app only sends where a layer should end up.
 */
final class LiveLayers {
    private static final class Layer {
        BaseObjectFilterRender filter;
        boolean gif;
        Bitmap bitmap;
        byte[] gifBytes;
        int z;
        float x, y, w = 100f, h = 100f, alpha = 1f;
        // A running animation
        float fx, fy, fw, fh, fa, tx, ty, tw, th, ta;
        long start, ms;
        String ease = "out";
        boolean removeAtEnd;
        // Shown part of the picture, left and right edges in percent of its width (wipes).
        float cl = 0f, cr = 100f, fcl, fcr, tcl, tcr;
        float shownCl = 0f, shownCr = 100f;
        // A played sequence of frames (see setSeq).
        byte[][] seq;
        int fps = 24, shown = -1;
        long seqStart;
        String seqEnd = "hold"; // hold | loop | remove
        boolean decoding;
        // A few pictures to draw into, used in turn (the drawing thread may still read the last one).
        Bitmap[] pool;
        int poolAt;
    }

    private final Supplier<GlStreamInterface> gl;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Map<String, Layer> layers = new HashMap<>();
    private final List<String> order = new ArrayList<>(); // drawn first to last
    private boolean ticking;
    private final Handler worker;

    {
        final HandlerThread t = new HandlerThread("live-layers");
        t.start();
        worker = new Handler(t.getLooper());
    }

    LiveLayers(Supplier<GlStreamInterface> gl) {
        this.gl = gl;
    }

    /** The camera was opened again: the old filters went with the old stream. */
    void reset() {
        layers.clear();
        order.clear();
    }

    /** Creates or changes a layer. A new picture (png or gif bytes) replaces the old one. */
    void set(String id, byte[] png, byte[] gif, Float x, Float y, Float w, Float h, Float alpha, Integer z) {
        set(id, png, gif, null, null, null, x, y, w, h, alpha, z, null, null);
    }

    /**
     * Creates or changes a layer. [seq] is a pack of frames ("AEFS", fps, count, width, height, then
     * each frame's length and WebP bytes) played from now; [seqEnd] says what happens after the last
     * frame: hold it, loop, or remove the layer. [clipL] and [clipR] show only part of the picture.
     */
    void set(String id, byte[] png, byte[] gif, byte[] seq, String seqEnd, Integer fps, Float x, Float y, Float w, Float h, Float alpha, Integer z, Float clipL, Float clipR) {
        final GlStreamInterface g = gl.get();
        if (g == null) return;
        Layer l = layers.get(id);
        final boolean isNew = l == null;
        if (isNew) l = new Layer();
        boolean rebuild = false;
        if (seq != null && seq.length > 16) {
            final byte[][] frames = unpack(seq);
            if (frames == null || frames.length == 0) return;
            final Bitmap first = decode(frames[0], null);
            if (first == null) return;
            if (l.gif || l.filter == null) rebuild = true;
            l.gif = false;
            l.gifBytes = null;
            l.seq = frames;
            l.fps = Math.max(1, ByteBuffer.wrap(seq, 4, 4).getInt());
            l.seqEnd = seqEnd == null ? "hold" : seqEnd;
            l.seqStart = SystemClock.uptimeMillis();
            l.shown = 0;
            l.pool = null;
            l.bitmap = first;
            if (!rebuild) ((ImageObjectFilterRender) l.filter).setImage(first);
            startTicking();
        } else if (gif != null && gif.length > 0) {
            if (!l.gif || l.filter == null) rebuild = true;
            l.gif = true;
            l.gifBytes = gif;
            l.bitmap = null;
        } else if (png != null && png.length > 0) {
            final Bitmap b = BitmapFactory.decodeByteArray(png, 0, png.length);
            if (b == null) return;
            if (l.gif || l.filter == null) rebuild = true;
            l.gif = false;
            l.gifBytes = null;
            l.seq = null;
            l.pool = null;
            l.bitmap = b;
            l.shownCl = 0f;
            l.shownCr = 100f;
            if (!rebuild) ((ImageObjectFilterRender) l.filter).setImage(b);
        } else if (isNew) {
            return; // nothing to show yet
        }
        if (x != null) l.x = x;
        if (y != null) l.y = y;
        if (w != null) l.w = w;
        if (h != null) l.h = h;
        if (alpha != null) l.alpha = alpha;
        if (clipL != null) l.cl = clipL;
        if (clipR != null) l.cr = clipR;
        final boolean zChanged = z != null && z != l.z;
        if (z != null) l.z = z;
        l.ms = 0; // a direct change stops a running animation
        if (isNew) layers.put(id, l);
        if (rebuild || zChanged || isNew) {
            place(g, id, l, rebuild);
            l.shownCl = 0f;
            l.shownCr = 100f;
        }
        apply(l);
        clip(l);
    }

    private static byte[][] unpack(byte[] b) {
        try {
            final ByteBuffer bb = ByteBuffer.wrap(b);
            if (bb.get() != 'A' || bb.get() != 'E' || bb.get() != 'F' || bb.get() != 'S') return null;
            bb.getInt(); // fps
            final int n = bb.getInt();
            bb.getInt();
            bb.getInt();
            final byte[][] out = new byte[n][];
            for (int i = 0; i < n; i++) {
                final int len = bb.getInt();
                out[i] = new byte[len];
                bb.get(out[i]);
            }
            return out;
        } catch (Throwable e) {
            return null;
        }
    }

    private static Bitmap decode(byte[] data, Bitmap reuse) {
        final BitmapFactory.Options o = new BitmapFactory.Options();
        o.inMutable = true;
        if (reuse != null) o.inBitmap = reuse;
        try {
            return BitmapFactory.decodeByteArray(data, 0, data.length, o);
        } catch (Throwable e) {
            if (reuse != null) return decode(data, null);
            return null;
        }
    }

    private static Bitmap nextFromPool(Layer l, int w, int h) {
        if (l.pool == null || l.pool[0].getWidth() != w || l.pool[0].getHeight() != h) {
            l.pool = new Bitmap[3];
            for (int i = 0; i < 3; i++) l.pool[i] = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888);
            l.poolAt = 0;
        }
        l.poolAt = (l.poolAt + 1) % l.pool.length;
        return l.pool[l.poolAt];
    }

    /** Shows only the part of a still picture between cl and cr (percent of its width). */
    private static void clip(Layer l) {
        if (l.filter == null || l.seq != null || l.gif || l.bitmap == null) return;
        if (Math.abs(l.cl - l.shownCl) < 0.05f && Math.abs(l.cr - l.shownCr) < 0.05f) return;
        l.shownCl = l.cl;
        l.shownCr = l.cr;
        final Bitmap src = l.bitmap;
        if (l.cl <= 0f && l.cr >= 100f) {
            ((ImageObjectFilterRender) l.filter).setImage(src);
            return;
        }
        final int w = src.getWidth(), h = src.getHeight();
        final Bitmap dst = nextFromPool(l, w, h);
        dst.eraseColor(0);
        final int a = Math.max(0, Math.min(w, Math.round(w * l.cl / 100f))), b = Math.max(a, Math.min(w, Math.round(w * l.cr / 100f)));
        if (b > a) {
            final Rect r = new Rect(a, 0, b, h);
            new Canvas(dst).drawBitmap(src, r, r, null);
        }
        ((ImageObjectFilterRender) l.filter).setImage(dst);
    }

    private void startTicking() {
        if (!ticking) {
            ticking = true;
            main.post(tick);
        }
    }

    /** Moves a sequence on to the frame its clock is at (decoded on the worker thread). */
    private boolean stepSeq(String id, Layer l, long now) {
        if (l.seq == null) return false;
        final int n = l.seq.length;
        int at = (int) ((now - l.seqStart) * l.fps / 1000);
        boolean more = true;
        if (at >= n) {
            if ("loop".equals(l.seqEnd)) at %= n;
            else {
                at = n - 1;
                more = false;
            }
        }
        if (!more && l.shown == n - 1 && !l.decoding) {
            if ("remove".equals(l.seqEnd)) remove(id);
            else l.seq = null; // stays on its last frame; the frames are let go
            return false;
        }
        if (at != l.shown && !l.decoding) {
            l.decoding = true;
            final int frame = at;
            final byte[] data = l.seq[frame];
            final Bitmap reuse = l.pool == null ? null : l.pool[(l.poolAt + 1) % l.pool.length];
            worker.post(() -> {
                final Bitmap b = decode(data, reuse);
                main.post(() -> {
                    l.decoding = false;
                    if (b == null || layers.get(id) != l || l.filter == null) return;
                    if (l.pool == null || l.pool[0].getWidth() != b.getWidth() || l.pool[0].getHeight() != b.getHeight()) {
                        l.pool = new Bitmap[]{b, Bitmap.createBitmap(b.getWidth(), b.getHeight(), Bitmap.Config.ARGB_8888), Bitmap.createBitmap(b.getWidth(), b.getHeight(), Bitmap.Config.ARGB_8888)};
                        l.poolAt = 0;
                    } else {
                        l.poolAt = (l.poolAt + 1) % l.pool.length;
                        l.pool[l.poolAt] = b;
                    }
                    l.bitmap = b;
                    l.shown = frame;
                    ((ImageObjectFilterRender) l.filter).setImage(b);
                });
            });
        }
        return true;
    }

    /** Animates a layer from where it is to the given values; optionally removes it at the end. */
    void animate(String id, Float x, Float y, Float w, Float h, Float alpha, long ms, String ease, boolean remove) {
        animate(id, x, y, w, h, alpha, null, null, ms, ease, remove);
    }

    void animate(String id, Float x, Float y, Float w, Float h, Float alpha, Float clipL, Float clipR, long ms, String ease, boolean remove) {
        final Layer l = layers.get(id);
        if (l == null) return;
        l.fcl = l.cl;
        l.fcr = l.cr;
        l.tcl = clipL == null ? l.cl : clipL;
        l.tcr = clipR == null ? l.cr : clipR;
        l.fx = l.x;
        l.fy = l.y;
        l.fw = l.w;
        l.fh = l.h;
        l.fa = l.alpha;
        l.tx = x == null ? l.x : x;
        l.ty = y == null ? l.y : y;
        l.tw = w == null ? l.w : w;
        l.th = h == null ? l.h : h;
        l.ta = alpha == null ? l.alpha : alpha;
        l.ms = Math.max(1, ms);
        l.start = SystemClock.uptimeMillis();
        l.ease = ease == null ? "out" : ease;
        l.removeAtEnd = remove;
        startTicking();
    }

    void remove(String id) {
        final Layer l = layers.remove(id);
        order.remove(id);
        if (l != null) l.seq = null;
        final GlStreamInterface g = gl.get();
        if (l != null && l.filter != null && g != null) {
            try {
                g.removeFilter(l.filter);
            } catch (Throwable ignored) {
            }
        }
    }

    void clear() {
        for (String id : new ArrayList<>(order)) remove(id);
    }

    private void place(GlStreamInterface g, String id, Layer l, boolean newFilter) {
        if (l.filter != null) {
            try {
                g.removeFilter(l.filter);
            } catch (Throwable ignored) {
            }
        }
        order.remove(id);
        if (newFilter || l.filter == null) {
            l.filter = l.gif ? new GifObjectFilterRender() : new ImageObjectFilterRender();
        } else {
            // A filter taken out lets go of its picture: make a fresh one.
            l.filter = l.gif ? new GifObjectFilterRender() : new ImageObjectFilterRender();
        }
        try {
            if (l.gif) ((GifObjectFilterRender) l.filter).setGif(new ByteArrayInputStream(l.gifBytes));
            else ((ImageObjectFilterRender) l.filter).setImage(l.bitmap);
        } catch (Throwable ignored) {
        }
        int at = 0;
        while (at < order.size() && layers.get(order.get(at)).z <= l.z) at++;
        order.add(at, id);
        // Filter 0 is the whole-frame overlay added when the camera opens; the layers come after it.
        // Filter changes are queued and run in order on the drawing thread, so the index is counted
        // here (filtersCount() lags behind the queue and would put a new layer under older ones).
        g.addFilter(1 + at, l.filter);
    }

    private static void apply(Layer l) {
        if (l.filter == null) return;
        l.filter.setScale(Math.max(0.01f, l.w), Math.max(0.01f, l.h));
        l.filter.setPosition(l.x, l.y);
        l.filter.setAlpha(Math.max(0f, Math.min(1f, l.alpha)));
    }

    private static float ease(String kind, float t) {
        switch (kind) {
            case "linear":
                return t;
            case "inOut":
                return t < 0.5f ? 4 * t * t * t : 1 - (float) Math.pow(-2 * t + 2, 3) / 2;
            case "in":
                return t * t * t;
            case "back": {
                final float c1 = 1.70158f, c3 = c1 + 1;
                return 1 + c3 * (float) Math.pow(t - 1, 3) + c1 * (float) Math.pow(t - 1, 2);
            }
            default: // out
                return 1 - (float) Math.pow(1 - t, 3);
        }
    }

    private final Runnable tick = new Runnable() {
        @Override
        public void run() {
            boolean any = false;
            final long now = SystemClock.uptimeMillis();
            for (String id : new ArrayList<>(order)) {
                final Layer l = layers.get(id);
                if (l == null) continue;
                if (stepSeq(id, l, now)) any = true;
                if (layers.get(id) != l || l.ms <= 0) continue;
                final float t = Math.min(1f, (now - l.start) / (float) l.ms);
                final float e = ease(l.ease, t);
                l.x = l.fx + (l.tx - l.fx) * e;
                l.y = l.fy + (l.ty - l.fy) * e;
                l.w = l.fw + (l.tw - l.fw) * e;
                l.h = l.fh + (l.th - l.fh) * e;
                // Alpha never overshoots.
                final float ea = "back".equals(l.ease) ? ease("out", t) : e;
                l.alpha = l.fa + (l.ta - l.fa) * ea;
                l.cl = l.fcl + (l.tcl - l.fcl) * ea;
                l.cr = l.fcr + (l.tcr - l.fcr) * ea;
                apply(l);
                clip(l);
                if (t >= 1f) {
                    l.ms = 0;
                    if (l.removeAtEnd) remove(id);
                } else {
                    any = true;
                }
            }
            if (any) main.postDelayed(this, 16);
            else ticking = false;
        }
    };
}
