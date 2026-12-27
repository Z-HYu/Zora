import 'dart:async';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

import 'web_host_repository.dart';
import 'web_view_manager.dart';

/// Mount once per manager. Its owner is responsible for disposing the manager.
class WebViewHost extends StatefulWidget {
  const WebViewHost({
    super.key,
    required this.manager,
    this.viewBuilder,
    this.retryLabel,
  });

  final WebViewManager manager;

  /// Optional host-localized instruction for retrying a failed page.
  final String? retryLabel;
  final Widget Function(WebHostInstance instance)? viewBuilder;

  @override
  State<WebViewHost> createState() => _WebViewHostState();
}

class _WebViewHostState extends State<WebViewHost> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didHaveMemoryPressure() => unawaited(widget.manager.trimMemory());

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Losing focus to a desktop dialog does not hide the window.
    if (state != AppLifecycleState.inactive) {
      widget.manager.setForeground(state == AppLifecycleState.resumed);
    }
  }

  Widget _view(WebHostInstance instance) =>
      widget.viewBuilder?.call(instance) ??
      WebViewWidget(controller: (instance as LocalWebView).controller);

  @override
  Widget build(BuildContext context) {
    final manager = widget.manager;
    return ListenableBuilder(
      listenable: manager,
      builder: (context, _) {
        final id = manager.selectedId;
        final ids = manager.residentIds.toList();
        final status = id == null ? null : manager.statusOf(id);
        return Stack(
          fit: StackFit.expand,
          children: [
            // Keep the key directly under Stack. LRU reordering must not
            // recreate native platform views beneath positional wrappers.
            for (final key in ids)
              _pane(
                manager.instanceFor(key)!,
                manager.statusOf(key) == WebViewStatus.active,
              ),
            if (status == WebViewStatus.loading)
              const Center(child: CircularProgressIndicator()),
            if (id != null && status == WebViewStatus.failed)
              Center(
                child: TextButton(
                  onPressed: () => manager.activate(id),
                  child: Text(
                    widget.retryLabel ??
                        MaterialLocalizations.of(
                          context,
                        ).refreshIndicatorSemanticLabel,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _pane(WebHostInstance instance, bool active) => Offstage(
    key: ObjectKey(instance),
    offstage: !active,
    child: ExcludeFocus(
      excluding: !active,
      child: TickerMode(enabled: active, child: _view(instance)),
    ),
  );
}
