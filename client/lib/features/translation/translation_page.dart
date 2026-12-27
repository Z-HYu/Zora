import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:uuid/uuid.dart';
import 'package:zora_web_host/zora_web_host.dart';

import '../../workspace_host/plugin_bridge.dart';
import '../../workspace_host/plugin_providers.dart';
import '../../workspace_host/plugin_repository.dart';

/// Render only bundled translations. Localized option labels keep their original
/// protocol values, so the selected language never depends on the UI language.
@visibleForTesting
String localizedTranslationPage(String template, AppLocalizations l10n) {
  final labels = {
    'locale': l10n.localeName,
    'busy': l10n.translationBusy,
    'chinese': l10n.translationChinese,
    'clear': l10n.translationClear,
    'connecting': l10n.translationConnecting,
    'copied': l10n.translationCopied,
    'copy': l10n.translationCopy,
    'denied': l10n.translationDenied,
    'detect': l10n.translationDetect,
    'disconnected': l10n.translationDisconnected,
    'done': l10n.translationDone,
    'english': l10n.translationEnglish,
    'error': l10n.translationError,
    'french': l10n.translationFrench,
    'german': l10n.translationGerman,
    'inputHint': l10n.translationInputHint,
    'interrupted': l10n.translationInterrupted,
    'invalid': l10n.translationInvalid,
    'japanese': l10n.translationJapanese,
    'korean': l10n.translationKorean,
    'language': l10n.translationLanguage,
    'model': l10n.translationModel,
    'noModel': l10n.translationNoModel,
    'outputHint': l10n.translationOutputHint,
    'paused': l10n.translationPaused,
    'privacy': l10n.translationPrivacy,
    'quota': l10n.translationQuota,
    'result': l10n.translationResult,
    'selected': l10n.translationSelected,
    'shortcut': l10n.translationShortcut,
    'source': l10n.translationSource,
    'spanish': l10n.translationSpanish,
    'stop': l10n.translationStop,
    'stopError': l10n.translationStopError,
    'stopped': l10n.translationStopped,
    'timeout': l10n.translationTimeout,
    'title': l10n.appTranslate,
  };
  return template.replaceAllMapped(RegExp(r'\{\{(\w+)\}\}'), (match) {
    final key = match[1]!;
    if (key == 'scriptLabels') {
      return jsonEncode(labels).replaceAll('<', r'\u003c');
    }
    return const HtmlEscape().convert(labels[key]!);
  });
}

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
      throw StateError(context.l10n.translationUnregisteredPlugin);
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
    final html = localizedTranslationPage(assets[1], context.l10n);
    _manager.open((
      workspaceId: _id,
      pluginId: 'builtin.translation',
      documentId: _id,
      html: '<script>${assets[0]}</script>$html',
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
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.l10n.appTranslate,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
            ),
            Text(
              context.l10n.translationNotice,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12),
            ),
          ],
        ),
      ),
      body: FutureBuilder<void>(
        future: _loaded,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(child: Text(context.l10n.translationLoadError));
          }
          if (snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          return WebViewHost(
            manager: _manager,
            retryLabel: context.l10n.appRetry,
          );
        },
      ),
    );
  }
}
