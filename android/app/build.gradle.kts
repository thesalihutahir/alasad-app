plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "org.alasadfoundation.app"
    // 37: flutter_local_notifications and androidx.core 1.19 need it (targetSdk is unchanged).
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Needed by flutter_local_notifications.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "org.alasadfoundation.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Two apps from one codebase: the public app and the Admin app.
    // Build with --flavor public, or --flavor admin -t lib/main_admin.dart.
    flavorDimensions += "app"
    productFlavors {
        create("public") {
            dimension = "app"
        }
        create("admin") {
            dimension = "app"
            applicationIdSuffix = ".admin"
        }
    }

    // One fixed release key, so every new build can install over the last one
    // (needed for in-app updates). CI writes it from repo secrets; without them
    // the build falls back to the debug key, which changes on every CI run.
    val keystoreFile = rootProject.file("release.jks")
    val hasReleaseKey = keystoreFile.exists() && System.getenv("ANDROID_KEYSTORE_PASSWORD") != null
    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                storeFile = keystoreFile
                storePassword = System.getenv("ANDROID_KEYSTORE_PASSWORD")
                keyAlias = System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = System.getenv("ANDROID_KEY_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseKey) signingConfigs.getByName("release") else signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    // Admin app: fingerprint prompt needs an AppCompat theme on older Android versions.
    add("adminImplementation", "androidx.appcompat:appcompat:1.7.1")
    // Admin app: makes videos smaller on the phone before upload (hardware H.264 encoder).
    add("adminImplementation", "androidx.media3:media3-transformer:1.11.2")
    add("adminImplementation", "androidx.media3:media3-effect:1.11.2")
    add("adminImplementation", "androidx.media3:media3-common:1.11.2")
    // Admin app: going live on Facebook (RTMPS), with the overlay and a copy saved on the phone.
    add("adminImplementation", "com.github.pedroSG94.RootEncoder:library:2.8.2")
    // Keep every Media3 part on one version (just_audio brings an older ExoPlayer; the Admin app never plays audio).
    for (m in listOf("exoplayer", "exoplayer-dash", "exoplayer-hls", "exoplayer-smoothstreaming", "exoplayer-rtsp")) {
        add("adminImplementation", "androidx.media3:media3-$m:1.11.2")
    }
}
