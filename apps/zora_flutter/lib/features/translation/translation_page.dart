import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:uuid/uuid.dart';
import 'package:zora_web_host/zora_web_host.dart';

import '../../workspace_host/plugin_bridge.dart';
import '../../workspace_host/plugin_repository.dart';
import '../../workspace_host/plugin_providers.dart';

/// Only the macOS desktop currently has both a native WebView adapter and a
/// local sidecar. Never pass a page URL or external HTML into this route.
class TranslationPage extends StatefulWidget {
  const TranslationPage({super.key, this.createRepository});

  final PluginRepository Function()? createRepository;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

  static void open(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const TranslationPage(),
        fullscreenDialog: true,
      ),
    );
  }

  @override
  State<TranslationPage> createState() => _TranslationPageState();
}

class _TranslationPageState extends State<TranslationPage> {
  final _id = const Uuid().v4();
  late final _manager = WebViewManager(bridgeFactory: _bind);
  late final Future<void> _loaded = _load();

  WebMessageBridge _bind(WebWorkspace page, WebReply reply) {
    if (page.workspaceId != _id || page.pluginId != 'builtin.translation') {
      throw StateError('Unregistered plugin');
    }
    return PluginBridge(
      workspaceId: _id,
      reply: reply,
      repository:
          widget.createRepository?.call() ??
          ProviderScope.containerOf(
            context,
            listen: false,
          ).read(pluginRepositoryFactoryProvider)(),
      // Same default as a new desktop chat. The page cannot override it.
      privacyMode: () => 'allow_cloud',
    );
  }

  Future<void> _load() async {
    final assets = await Future.wait([
      rootBundle.loadString('packages/zora_plugin_sdk/zora.js'),
      rootBundle.loadString('assets/plugins/translation.html'),
    ]);
    if (!mounted) return;
    _manager.open((
      workspaceId: _id,
      pluginId: 'builtin.translation',
      documentId: _id,
      html: '<script>${assets[0]}</script>${assets[1]}',
    ));
  }

  @override
  void dispose() {
    _manager.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '翻译',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            Text('原文将发送至当前聊天模型，关闭后不保存', style: TextStyle(fontSize: 12)),
          ],
        ),
      ),
      body: FutureBuilder<void>(
        future: _loaded,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const Center(child: Text('无法加载内置翻译插件'));
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return WebViewHost(manager: _manager);
        },
      ),
    );
  }
}
