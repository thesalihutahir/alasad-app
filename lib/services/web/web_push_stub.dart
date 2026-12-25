class WebPush {
  static bool get supported => false;
  static Future<bool> isOn() async => false;
  static Future<String> turnOn(String vapidKey, List<String> topics) async => 'unsupported';
  static Future<void> updateTopics(List<String> topics) async {}
  static void listen(void Function(Map<String, String> data) onOpen) {}
  static String? launchPath() => null;
}
