package org.alasadfoundation.app;

import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.os.Handler;
import android.os.Looper;
import android.os.SystemClock;

import com.pedro.encoder.input.gl.render.filters.object.BaseObjectFilterRender;
import com.pedro.encoder.input.gl.render.filters.object.GifObjectFilterRender;
import com.pedro.encoder.input.gl.render.filters.object.ImageObjectFilterRender;
import com.pedro.library.view.GlStreamInterface;

import java.io.ByteArrayInputStream;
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
    }

    private final Supplier<GlStreamInterface> gl;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Map<String, Layer> layers = new HashMap<>();
    private final List<String> order = new ArrayList<>(); // drawn first to last
    private boolean ticking;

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
        final GlStreamInterface g = gl.get();
        if (g == null) return;
        Layer l = layers.get(id);
        final boolean isNew = l == null;
        if (isNew) l = new Layer();
        boolean rebuild = false;
        if (gif != null && gif.length > 0) {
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
            l.bitmap = b;
            if (!rebuild) ((ImageObjectFilterRender) l.filter).setImage(b);
        } else if (isNew) {
            return; // nothing to show yet
        }
        if (x != null) l.x = x;
        if (y != null) l.y = y;
        if (w != null) l.w = w;
        if (h != null) l.h = h;
        if (alpha != null) l.alpha = alpha;
        final boolean zChanged = z != null && z != l.z;
        if (z != null) l.z = z;
        l.ms = 0; // a direct change stops a running animation
        if (isNew) layers.put(id, l);
        if (rebuild || zChanged || isNew) place(g, id, l, rebuild);
        apply(l);
    }

    /** Animates a layer from where it is to the given values; optionally removes it at the end. */
    void animate(String id, Float x, Float y, Float w, Float h, Float alpha, long ms, String ease, boolean remove) {
        final Layer l = layers.get(id);
        if (l == null) return;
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
        if (!ticking) {
            ticking = true;
            main.post(tick);
        }
    }

    void remove(String id) {
        final Layer l = layers.remove(id);
        order.remove(id);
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
                if (l == null || l.ms <= 0) continue;
                final float t = Math.min(1f, (now - l.start) / (float) l.ms);
                final float e = ease(l.ease, t);
                l.x = l.fx + (l.tx - l.fx) * e;
                l.y = l.fy + (l.ty - l.fy) * e;
                l.w = l.fw + (l.tw - l.fw) * e;
                l.h = l.fh + (l.th - l.fh) * e;
                // Alpha never overshoots.
                final float ea = "back".equals(l.ease) ? ease("out", t) : e;
                l.alpha = l.fa + (l.ta - l.fa) * ea;
                apply(l);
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
