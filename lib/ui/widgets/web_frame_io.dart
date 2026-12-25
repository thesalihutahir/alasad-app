import 'package:material_ui/material_ui.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// [onMessage] receives what the page sends through `window.AefCheck.postMessage`.
/// [allow] says which addresses may open inside the frame; others go to [onLeave].
class WebFrame extends StatefulWidget {
  const WebFrame({super.key, required this.url, this.background = Colors.black, this.onMessage, this.allow, this.onLeave, this.onError});
  final String url;
  final Color background;
  final void Function(String message)? onMessage;
  final bool Function(String url)? allow;
  final void Function(String url)? onLeave;
  final VoidCallback? onError;

  @override
  State<WebFrame> createState() => _WebFrameState();
}

class _WebFrameState extends State<WebFrame> {
  late final WebViewController _web = () {
    final c = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setBackgroundColor(widget.background)
      ..setNavigationDelegate(NavigationDelegate(
        onNavigationRequest: (r) {
          if (widget.allow == null || widget.allow!(r.url)) return NavigationDecision.navigate;
          widget.onLeave?.call(r.url);
          return NavigationDecision.prevent;
        },
        onHttpError: (e) {
          if (e.request?.uri.toString() == widget.url) widget.onError?.call();
        },
      ));
    if (widget.onMessage != null) c.addJavaScriptChannel('AefCheck', onMessageReceived: (m) => widget.onMessage!(m.message));
    return c..loadRequest(Uri.parse(widget.url));
  }();

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _web);
}
