/// Build-time configuration.
///
/// The values are the same public Firebase web settings the website already
/// ships to every browser. They are passed at build time, for example:
///   flutter build apk --dart-define=FIREBASE_PROJECT_ID=... --dart-define=FIREBASE_API_KEY=...
/// so they never need to be committed to the repository.
class AppConfig {
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');

  /// From Firebase console > Project settings > Your apps > Android app.
  static const androidAppId = String.fromEnvironment('FIREBASE_ANDROID_APP_ID');
  static const senderId = String.fromEnvironment('FIREBASE_SENDER_ID');

  /// The Android app's own key (google-services.json "current_key"); falls back to the web key.
  static const _androidApiKey = String.fromEnvironment('FIREBASE_ANDROID_API_KEY');
  static String get androidApiKey => _androidApiKey.isNotEmpty ? _androidApiKey : apiKey;
  static const siteUrl = 'https://www.alasadfoundation.org';

  /// The website's public Web Push (VAPID) key, for notifications in the iPhone (web) app.
  static const webPushKey = String.fromEnvironment('WEB_PUSH_KEY');

  static bool get pushConfigured => isConfigured && androidAppId.isNotEmpty && senderId.isNotEmpty;

  static bool get isConfigured => projectId.isNotEmpty && apiKey.isNotEmpty;
}
