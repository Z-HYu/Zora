import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/translation/translation_page.dart';
import 'package:zora_flutter/workspace_host/plugin_repository.dart';
import 'package:zora_web_host/zora_web_host.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const port = String.fromEnvironment('ZORA_TEST_PORT');
  const live = bool.fromEnvironment('ZORA_TEST_LIVE');
  const state = String.fromEnvironment('ZORA_TEST_STATE');

  testWidgets(
    'WKWebView → SDK → Flutter → Bun → streaming model → translation',
    (tester) async {
      final client = AgentClient();
      addTearDown(client.dispose);
      final connected = client.connectionStatus.firstWhere((ok) => ok);
      client.connect(url: 'ws://127.0.0.1:$port');
      await connected.timeout(const Duration(seconds: 5));
      await tester.pumpWidget(
        MaterialApp(
          home: TranslationPage(
            createRepository: () =>
                PluginRepository(client: client, stateDirectory: state),
          ),
        ),
      );
      for (
        var i = 0;
        i < 100 && find.byType(WebViewHost).evaluate().isEmpty;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      final manager = tester
          .widget<WebViewHost>(find.byType(WebViewHost))
          .manager;
      final id = manager.selectedId!;
      for (
        var i = 0;
        i < 150 && manager.statusOf(id) == WebViewStatus.loading;
        i++
      ) {
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(
        manager.statusOf(id),
        WebViewStatus.active,
        reason: '${manager.errorFor(id)}',
      );
      final web = manager.instanceFor(id) as LocalWebView;
      Future<String> read(String js) async =>
          (await web.controller.runJavaScriptReturningResult(js)).toString();
      await web.controller.runJavaScript('''
      document.querySelector('#source').value = 'Hello';
      document.querySelector('#source').dispatchEvent(new Event('input'));
      window.chunks = 0;
      zora.agent.subscribe(e => { if (e.type === 'agent.delta') window.chunks++; });
      zora.ready.then(() => document.querySelector('#translate').click());
      void 0;
    ''');
      var status = '';
      for (var i = 0; i < (live ? 500 : 200); i++) {
        // Native JS and socket callbacks do not need a Flutter frame. macOS
        // can stop scheduling frames while a test window is obscured.
        await Future<void>.delayed(const Duration(milliseconds: 75));
        status = await read('document.querySelector("#status").textContent');
        if (status == '翻译完成' ||
            await read('document.querySelector("#status").dataset.error') ==
                'true') {
          break;
        }
      }
      expect(status, '翻译完成');
      final result = await read('document.querySelector("#output").value');
      if (live) {
        expect(result, matches(RegExp(r'[一-龥]')));
      } else {
        expect(num.parse(await read('window.chunks')), 3);
        expect(result, "你好！\n</script> ' \" \\");
      }
      await tester.pumpWidget(const SizedBox());
    },
    skip: port.isEmpty || state.isEmpty,
  );
}
