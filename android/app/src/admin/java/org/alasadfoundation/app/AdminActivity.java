package org.alasadfoundation.app;

import androidx.annotation.NonNull;

import io.flutter.embedding.android.FlutterFragmentActivity;
import io.flutter.embedding.engine.FlutterEngine;

/** The Admin app's screen. A fragment activity, which the fingerprint prompt needs. */
public class AdminActivity extends FlutterFragmentActivity {
    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        AudioSlimmer.register(flutterEngine.getDartExecutor().getBinaryMessenger());
    }
}
