package org.alasadfoundation.app;

import android.os.Bundle;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;

import com.ryanheise.audioservice.AudioServiceFragmentActivity;
import com.ryanheise.audioservice.AudioServicePlugin;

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
        super.onCreate(savedInstanceState);
    }

    @Override
    public void onRequestPermissionsResult(int requestCode, @NonNull String[] permissions, @NonNull int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        LiveStreamer.onPermissionResult(requestCode, grantResults);
    }
}
