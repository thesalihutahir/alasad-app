package org.alasadfoundation.app;

import android.app.PictureInPictureParams;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.content.res.Configuration;
import android.os.Build;
import android.util.Rational;

import androidx.annotation.NonNull;

import com.ryanheise.audioservice.AudioServiceActivity;

import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

/**
 * The app's screen. Adds Picture-in-Picture for uploaded videos: the app asks
 * for it while a video plays, and Android moves the video to a small window
 * when the person leaves the app (Android 12+ by itself, older versions on
 * the Home button through onUserLeaveHint).
 */
public class MainActivity extends AudioServiceActivity {
    private MethodChannel pip;
    private MethodChannel links;
    private String initialLink;
    private boolean autoPip = false;
    private Rational ratio = new Rational(16, 9);

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine engine) {
        super.configureFlutterEngine(engine);
        VideoFrames.register(engine.getDartExecutor().getBinaryMessenger());
        initialLink = linkOf(getIntent());
        links = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "alasad/links");
        links.setMethodCallHandler((call, result) -> {
            if (call.method.equals("initial")) {
                result.success(initialLink);
                initialLink = null;
            } else {
                result.notImplemented();
            }
        });
        pip = new MethodChannel(engine.getDartExecutor().getBinaryMessenger(), "alasad/pip");
        pip.setMethodCallHandler((call, result) -> {
            switch (call.method) {
                case "available":
                    result.success(supported());
                    break;
                case "setAuto": {
                    Boolean on = call.argument("on");
                    Integer w = call.argument("w");
                    Integer h = call.argument("h");
                    autoPip = on != null && on;
                    if (w != null && h != null && w > 0 && h > 0) ratio = clamp(w, h);
                    updateParams();
                    result.success(null);
                    break;
                }
                case "enter":
                    result.success(enter());
                    break;
                default:
                    result.notImplemented();
            }
        });
    }

    /** The website path (with query) of a shared link that opened the app, or null. */
    private static String linkOf(Intent intent) {
        if (intent == null || !Intent.ACTION_VIEW.equals(intent.getAction())) return null;
        Uri u = intent.getData();
        if (u == null || u.getHost() == null || !u.getHost().endsWith("alasadfoundation.org")) return null;
        String path = u.getEncodedPath() == null ? "/" : u.getEncodedPath();
        return u.getEncodedQuery() == null ? path : path + "?" + u.getEncodedQuery();
    }

    @Override
    protected void onNewIntent(@NonNull Intent intent) {
        super.onNewIntent(intent);
        String link = linkOf(intent);
        if (link != null && links != null) links.invokeMethod("open", link);
    }

    private boolean supported() {
        return Build.VERSION.SDK_INT >= Build.VERSION_CODES.O
                && getPackageManager().hasSystemFeature(PackageManager.FEATURE_PICTURE_IN_PICTURE);
    }

    /** Android only accepts shapes between 1:2.39 and 2.39:1. */
    private static Rational clamp(int w, int h) {
        double r = (double) w / h;
        if (r > 2.39) return new Rational(239, 100);
        if (r < 1 / 2.39) return new Rational(100, 239);
        return new Rational(w, h);
    }

    private PictureInPictureParams params() {
        PictureInPictureParams.Builder b = new PictureInPictureParams.Builder().setAspectRatio(ratio);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            b.setAutoEnterEnabled(autoPip);
            b.setSeamlessResizeEnabled(true);
        }
        return b.build();
    }

    private void updateParams() {
        if (!supported()) return;
        try {
            setPictureInPictureParams(params());
        } catch (Exception ignored) {
        }
    }

    private boolean enter() {
        if (!supported()) return false;
        try {
            return enterPictureInPictureMode(params());
        } catch (Exception e) {
            return false;
        }
    }

    @Override
    public void onUserLeaveHint() {
        super.onUserLeaveHint();
        if (autoPip && Build.VERSION.SDK_INT < Build.VERSION_CODES.S) enter();
    }

    @Override
    public void onPictureInPictureModeChanged(boolean inPip, @NonNull Configuration config) {
        super.onPictureInPictureModeChanged(inPip, config);
        if (pip != null) pip.invokeMethod("changed", inPip);
    }
}
