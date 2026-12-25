package org.alasadfoundation.app;

import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.ryanheise.audioservice.AudioServiceFragmentActivity;
import com.ryanheise.audioservice.AudioServicePlugin;

import io.flutter.plugin.common.MethodChannel;

/**
 * The Admin app's screen. A fragment activity (the fingerprint prompt needs one) that
 * shares audio_service's single Flutter engine, as audio_service requires: with a
 * separate engine, its plugin looks for the media service and Android starts a second,
 * hidden copy of the app.
 */
public class AdminActivity extends AudioServiceFragmentActivity {
    @Override
    protected void onCreate(@Nullable Bundle savedInstanceState) {
        // Register the audio slimmer on the shared engine before Dart can call it.
        final io.flutter.plugin.common.BinaryMessenger messenger = AudioServicePlugin.getFlutterEngine(this).getDartExecutor().getBinaryMessenger();
        AudioSlimmer.register(messenger);
        VideoSlimmer.register(messenger, this);
        LiveStreamer.register(messenger, this, AudioServicePlugin.getFlutterEngine(this).getRenderer());
        // Website links that open in the app (set-password emails): Dart takes the pending one.
        links = new MethodChannel(messenger, "alasad/links");
        links.setMethodCallHandler((call, result) -> {
            if ("take".equals(call.method)) {
                final String u = pendingLink;
                pendingLink = null;
                result.success(u);
            } else {
                result.notImplemented();
            }
        });
        keepLink(getIntent());
        super.onCreate(savedInstanceState);
    }

    private static String pendingLink;
    private MethodChannel links;

    private static void keepLink(@Nullable Intent intent) {
        if (intent == null || !Intent.ACTION_VIEW.equals(intent.getAction())) return;
        final Uri u = intent.getData();
        if (u != null && "https".equals(u.getScheme())) pendingLink = u.toString();
    }

    @Override
    protected void onNewIntent(@NonNull Intent intent) {
        super.onNewIntent(intent);
        keepLink(intent);
        if (pendingLink != null && links != null) links.invokeMethod("link", null);
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, @NonNull String[] permissions, @NonNull int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        LiveStreamer.onPermissionResult(requestCode, grantResults);
    }
}
