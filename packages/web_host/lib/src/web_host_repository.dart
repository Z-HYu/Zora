import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// One immutable, host-authored page. Never pass downloaded or generated HTML.
typedef WebWorkspace = ({
  String workspaceId,
  String pluginId,
  String documentId,
  String html,
});

/// One native channel per trusted page. The app supplies the policy and SDK.
typedef WebReply = Future<void> Function(Map<String, Object?> message);
typedef WebBridgeFactory =
    WebMessageBridge Function(WebWorkspace workspace, WebReply reply);

abstract interface class WebMessageBridge {
  void receive(String message);
  void dispose();
}

/// A null checkpoint vetoes release. An empty string means no state to restore.
abstract interface class WebHostInstance {
  set onTerminated(VoidCallback? callback);
  Future<void> load(String html, String checkpoint);
  Future<void> setVisible(bool visible);
  Future<String?> checkpoint();
  void dispose();
}

class WebHostRepository {
  const WebHostRepository();

  WebHostInstance create() {
    if (kIsWeb ||
        !const {
          TargetPlatform.android,
          TargetPlatform.iOS,
          TargetPlatform.macOS,
        }.contains(defaultTargetPlatform)) {
      throw UnsupportedError('No WebView adapter for this platform');
    }
    return LocalWebView(WebViewController());
  }
}

/// No channel is registered unless the host explicitly binds a trusted page.
/// CSP is defense in depth, not isolation for untrusted scripts.
class LocalWebView implements WebHostInstance {
  LocalWebView(this.controller);
  final WebViewController controller;
  @override
  VoidCallback? onTerminated;
  Completer<void>? _pending;
  bool _disposed = false;
  WebMessageBridge? _bridge;

  void bind(WebWorkspace workspace, WebBridgeFactory factory) {
    if (_disposed || _bridge != null) throw StateError('Invalid binding');
    _bridge = factory(workspace, (message) async {
      if (_disposed || _bridge == null) return;
      // JSON remains data, including quotes, line breaks and __proto__ keys.
      final data = jsonEncode(jsonEncode(message));
      await controller.runJavaScript(
        'window.__zoraReceive(JSON.parse($data));',
      );
    });
  }

  void _revokeBridge() {
    _bridge?.dispose();
    _bridge = null;
  }

  static const _header = '''<!doctype html><meta charset="utf-8">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src data:; form-action 'none'; base-uri 'none'">
<meta name="viewport" content="width=device-width, initial-scale=1">''';

  @override
  Future<void> load(String html, String checkpoint) async {
    if (_disposed || _pending != null) throw StateError('Invalid load');
    final done = _pending = Completer<void>();
    try {
      await controller.setJavaScriptMode(JavaScriptMode.unrestricted);
      if (_disposed) return;
      final bridged = _bridge != null;
      if (bridged) {
        await controller.addJavaScriptChannel(
          'ZoraBridge',
          onMessageReceived: (message) => _bridge?.receive(message.message),
        );
        if (_disposed) return;
      }
      var started = false;
      await controller.setNavigationDelegate(
        NavigationDelegate(
          onPageStarted: (_) {
            // A native reload must never inherit the previous page's grant.
            if (bridged && (started || done.isCompleted)) {
              _revokeBridge();
              onTerminated?.call();
            }
            started = true;
          },
          onNavigationRequest: (request) =>
              (!bridged || !done.isCompleted) &&
                  request.isMainFrame &&
                  (request.url == 'about:blank' ||
                      (defaultTargetPlatform == TargetPlatform.android &&
                          request.url.startsWith('data:text/html')))
              ? NavigationDecision.navigate
              : NavigationDecision.prevent,
          onPageFinished: (_) {
            if (!done.isCompleted) done.complete();
          },
          onWebResourceError: (error) {
            if (_disposed) return;
            if (done.isCompleted &&
                error.errorType ==
                    WebResourceErrorType.webContentProcessTerminated) {
              onTerminated?.call();
            } else if (error.isForMainFrame == true && !done.isCompleted) {
              done.completeError(
                StateError('Page load failed: ${error.errorCode}'),
              );
            }
          },
        ),
      );
      if (_disposed) return;
      await Future.wait([
        done.future,
        controller.loadHtmlString(_header + html),
      ], eagerError: true);
      if (_disposed || checkpoint.isEmpty) return;
      await controller.runJavaScript('''
        (() => {
          const s = JSON.parse(decodeURIComponent(${jsonEncode(checkpoint)}));
          window.zoraView?.restore?.(s.view);
          window.scrollTo(s.x, s.y);
        })()
      ''');
    } finally {
      _pending = null;
    }
  }

  @override
  Future<void> setVisible(bool visible) => controller.runJavaScript(
    'window.dispatchEvent(new CustomEvent("zora-visibility", {detail: $visible}));',
  );

  @override
  Future<String?> checkpoint() async {
    // URI encoding gives Android (JSON string) and WKWebView (raw string)
    // identical payloads after unwrapping the Android result.
    final raw = await controller.runJavaScriptReturningResult('''
      (() => {
        const api = window.zoraView;
        if (api?.canRelease && api.canRelease() !== true) return "busy";
        const view = api?.save?.();
        if (view?.then) return "busy";
        const data = encodeURIComponent(JSON.stringify({
          x: window.scrollX, y: window.scrollY, view
        }));
        return data.length <= 65536 ? data : "busy";
      })()
    ''');
    final value = raw.toString();
    final data = value.startsWith('"') ? jsonDecode(value) as String : value;
    return data == 'busy' ? null : data;
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _revokeBridge();
    onTerminated = null;
    final pending = _pending;
    if (pending != null && !pending.isCompleted) pending.complete();
    // webview_flutter owns the platform view's lifetime. The host removes
    // its keyed widget and drops the controller instead of reusing it.
  }
}
