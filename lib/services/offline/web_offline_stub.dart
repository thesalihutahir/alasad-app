class WebOffline {
  static String urlFor(String key) => throw UnsupportedError('web only');
  static Future<int> save(String key, String url, String type, void Function(double) progress) => throw UnsupportedError('web only');
  static Future<void> delete(String key) async {}
  static Future<bool> has(String key) async => false;
  static Future<void> persist() async {}
}
