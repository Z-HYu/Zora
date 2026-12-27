import 'dart:async';
import 'dart:convert';
import 'package:i18n/i18n.dart';
import 'package:flutter/material.dart';
import 'package:zora_web_host/zora_web_host.dart';

// This standalone WebView example has no Riverpod dependency or state.
// Root repository analysis can still load the application's Riverpod plugin.
// ignore: missing_provider_scope
void main() => runApp(
  const MaterialApp(
    supportedLocales: AppLocalizations.supportedLocales,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    home: HostExample(),
  ),
);

class HostExample extends StatefulWidget {
  const HostExample({super.key});
  @override
  State<HostExample> createState() => _HostExampleState();
}

class _HostExampleState extends State<HostExample> {
  final manager = WebViewManager(maxResident: 2);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(manager.prewarm());
    });
  }

  @override
  void dispose() {
    manager.dispose();
    super.dispose();
  }

  void open(String id) => manager.open((
    workspaceId: id,
    pluginId: 'demo',
    documentId: id,
    html:
        '''
    <h2>${const HtmlEscape().convert(context.l10n.appWebDocument(id))}</h2>
    <textarea style="width:90%;height:150px"></textarea>
    <script>
      const input = document.querySelector('textarea');
      window.zoraView = {
        save: () => input.value,
        restore: value => input.value = value
      };
    </script>''',
  ));

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          Row(
            children: [
              for (final id in ['A', 'B', 'C'])
                TextButton(onPressed: () => open(id), child: Text(id)),
              TextButton(
                onPressed: manager.trimMemory,
                child: Text(context.l10n.appWebRelease),
              ),
            ],
          ),
          ListenableBuilder(
            listenable: manager,
            builder: (_, _) {
              final id = manager.selectedId;
              return Text(
                context.l10n.appWebStatus(
                  manager.residentIds.join(', '),
                  id == null
                      ? '–'
                      : manager.loadTimeFor(id)?.inMilliseconds.toString() ??
                            '–',
                ),
              );
            },
          ),
          Expanded(
            child: WebViewHost(
              manager: manager,
              retryLabel: context.l10n.appRetry,
            ),
          ),
        ],
      ),
    ),
  );
}
