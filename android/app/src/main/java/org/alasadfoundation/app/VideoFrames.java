package org.alasadfoundation.app;

import android.graphics.Bitmap;
import android.graphics.Color;
import android.media.MediaMetadataRetriever;
import android.os.Handler;
import android.os.Looper;

import java.io.File;
import java.io.FileOutputStream;
import java.util.HashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodChannel;

/**
 * Takes a cover picture from a video that has none, with the website's rule:
 * a frame 10% in (never later than one minute); if it is nearly black or one
 * flat colour, 25% and then 50% are tried and the clearest frame is kept.
 * The picture is only saved on the phone; nothing is sent anywhere.
 */
final class VideoFrames {
    private static final ExecutorService worker = Executors.newSingleThreadExecutor();
    private static final Handler main = new Handler(Looper.getMainLooper());

    static void register(BinaryMessenger messenger) {
        new MethodChannel(messenger, "alasad/frames").setMethodCallHandler((call, result) -> {
            if (!"cover".equals(call.method)) {
                result.notImplemented();
                return;
            }
            String source = call.argument("source");
            String out = call.argument("out");
            Number known = call.argument("duration");
            worker.execute(() -> {
                String saved = null;
                try {
                    saved = cover(source, out, known == null ? 0 : known.doubleValue());
                } catch (Throwable ignored) {
                }
                final String r = saved;
                main.post(() -> result.success(r));
            });
        });
    }

    private static String cover(String source, String out, double knownSeconds) throws Exception {
        if (source == null || out == null) return null;
        MediaMetadataRetriever mmr = new MediaMetadataRetriever();
        try {
            if (source.startsWith("http")) mmr.setDataSource(source, new HashMap<>());
            else mmr.setDataSource(source);
            double length = knownSeconds;
            if (length <= 0) {
                String d = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION);
                length = d == null ? 0 : Long.parseLong(d) / 1000.0;
            }
            double[] times = {Math.min(length * 0.1, 60), length * 0.25, length * 0.5};
            Bitmap best = null;
            double bestScore = -1;
            for (double t : times) {
                Bitmap f = mmr.getFrameAtTime((long) (t * 1_000_000L), MediaMetadataRetriever.OPTION_CLOSEST_SYNC);
                if (f == null) continue;
                double score = detail(f);
                if (score > bestScore) {
                    if (best != null) best.recycle();
                    best = f;
                    bestScore = score;
                } else {
                    f.recycle();
                }
                if (score >= 12) break;
            }
            if (best == null) return null;
            Bitmap small = best;
            if (best.getWidth() > 960) {
                int h = Math.round(best.getHeight() * 960f / best.getWidth());
                small = Bitmap.createScaledBitmap(best, 960, h, true);
            }
            File file = new File(out);
            File parent = file.getParentFile();
            if (parent != null) parent.mkdirs();
            File tmp = new File(out + ".part");
            try (FileOutputStream os = new FileOutputStream(tmp)) {
                small.compress(Bitmap.CompressFormat.JPEG, 82, os);
            }
            if (!tmp.renameTo(file)) return null;
            return file.getPath();
        } finally {
            mmr.release();
        }
    }

    /** How much there is to see: 0 for black or one flat colour (same as the website). */
    private static double detail(Bitmap frame) {
        Bitmap s = Bitmap.createScaledBitmap(frame, 32, 18, true);
        int n = 32 * 18;
        double[] light = new double[n];
        double sum = 0;
        for (int y = 0; y < 18; y++) {
            for (int x = 0; x < 32; x++) {
                int c = s.getPixel(x, y);
                double l = Color.red(c) * 0.3 + Color.green(c) * 0.59 + Color.blue(c) * 0.11;
                light[y * 32 + x] = l;
                sum += l;
            }
        }
        if (s != frame) s.recycle();
        double mean = sum / n;
        if (mean < 16) return 0;
        double v = 0;
        for (double l : light) v += (l - mean) * (l - mean);
        return Math.sqrt(v / n);
    }
}
