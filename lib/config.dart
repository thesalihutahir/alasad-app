/// Build-time configuration.
///
/// The values are the same public Firebase web settings the website already
/// ships to every browser. They are passed at build time, for example:
///   flutter build apk --dart-define=FIREBASE_PROJECT_ID=... --dart-define=FIREBASE_API_KEY=...
/// so they never need to be committed to the repository.
class AppConfig {
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const siteUrl = 'https://www.alasadfoundation.org';

  static bool get isConfigured => projectId.isNotEmpty && apiKey.isNotEmpty;
}
