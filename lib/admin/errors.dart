import 'dart:async';
import 'dart:io';

/// The words shown to a person for an error: never a raw exception, a web address or a key.
/// No connection (no internet, the server can't be found, a timeout) gets one plain sentence.
String plainError(Object e) {
  final raw = '$e';
  final offline =
      e is SocketException ||
      e is TimeoutException ||
      e is HandshakeException ||
      e is HttpException ||
      RegExp(
        r'SocketException|ClientException|Failed host lookup|HandshakeException|Connection (refused|reset|closed|timed out|abort)|Network is unreachable|No address associated|errno = (7|101|104|110|111)',
        caseSensitive: false,
      ).hasMatch(raw);
  if (offline) return 'No internet connection. Check Wi-Fi or mobile data, then try again.';
  var s = raw
      .replaceAll(RegExp(r'^(Exception|ClientException|FormatException|StateError|Bad state|PlatformException)[:(]\s*', caseSensitive: false), '')
      .replaceAll(RegExp(r',?\s*uri=\S+'), '')
      .replaceAll(RegExp(r'https?://\S+'), '')
      .replaceAll(RegExp(r'[?&]key=[\w-]+'), '')
      .trim();
  if (s.isEmpty) s = 'Something went wrong. Please try again.';
  return s;
}
