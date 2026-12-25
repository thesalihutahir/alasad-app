import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:ui_web' as ui_web;

import 'package:material_ui/material_ui.dart';
import 'package:web/web.dart' as web;

/// The iPhone (web) build: an <iframe>. A page in the frame talks to the app with
/// `parent.postMessage({aefCheck: '...'}, origin)` (same site only).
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
  static int _next = 0;
  late final String _type = 'aef-frame-${_next++}';
  StreamSubscription<web.MessageEvent>? _sub;

  @override
  void initState() {
    super.initState();
    final c = widget.background;
    ui_web.platformViewRegistry.registerViewFactory(_type, (int _) {
      final f = web.document.createElement('iframe') as web.HTMLIFrameElement
        ..src = widget.url
        ..allow = 'autoplay; fullscreen; picture-in-picture; encrypted-media'
        ..allowFullscreen = true;
      f.style
        ..border = '0'
        ..width = '100%'
        ..height = '100%'
        ..backgroundColor = 'rgb(${(c.r * 255).round()},${(c.g * 255).round()},${(c.b * 255).round()})';
      return f;
    });
    if (widget.onMessage != null) {
      _sub = web.EventStreamProviders.messageEvent.forTarget(web.window).listen((e) {
        if (e.origin != web.window.location.origin) return; // only our own site
        final data = e.data;
        if (data == null || !data.isA<JSObject>()) return;
        final v = (data as JSObject).getProperty<JSAny?>('aefCheck'.toJS);
        if (v != null && v.isA<JSString>()) widget.onMessage!((v as JSString).toDart);
      });
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => HtmlElementView(viewType: _type);
}
