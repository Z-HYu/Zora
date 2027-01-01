import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/settings/settings_page.dart';
import 'package:zora_flutter/features/settings/settings_providers.dart';
import 'package:zora_flutter/features/settings/widgets/models_settings_panel.dart';
import 'package:zora_flutter/theme.dart';

import '../../support/fake_agent_transport.dart';

class _ModelTransport extends FakeAgentTransport {
  void emitModels(List<Map<String, dynamic>> models, {String? operation}) {
    emit(
      ZoraEvent(
        eventId: 'models',
        type: 'model.list_response',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {
          'models': models,
          if (operation != null) 'command_id': commandIds[operation],
        },
      ),
    );
  }

  void emitTestResult({
    required bool ok,
    String probeId = 'probe_1',
    int latencyMs = 42,
    Map<String, dynamic>? capability,
  }) {
    emit(
      ZoraEvent(
        eventId: 'probe',
        type: 'model.test_response',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {
          'command_id': commandIds['model.test'],
          'ok': ok,
          'probe_id': probeId,
          'latency_ms': latencyMs,
          'capability': capability ?? {'chat': true},
        },
      ),
    );
  }
}

List<Map<String, dynamic>> _sampleModels() => [
  {
    'id': 'model_deepseek',
    'name': 'DeepSeek',
    'provider': 'openai_compatible',
    'endpoint': 'https://api.deepseek.com/v1',
    'modelId': 'deepseek-chat',
    'purpose': 'chat',
    'isActive': 1,
    'type': 'openai-compatible',
  },
  {
    'id': 'model_gemini',
    'name': 'Gemini',
    'provider': 'gemini',
    'endpoint': 'https://generativelanguage.googleapis.com/v1beta/openai',
    'modelId': 'gemini-2.5-flash',
    'purpose': 'chat',
    'isActive': 0,
    'type': 'openai-compatible',
  },
  {
    'id': 'model_mock',
    'name': '本地调试模型',
    'provider': 'mock',
    'endpoint': 'local',
    'modelId': 'mock-local',
    'purpose': 'chat',
    'isActive': 0,
    'type': 'mock',
  },
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _ModelTransport repo;
  late ProviderContainer container;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    repo = _ModelTransport()..connect();
    container = ProviderContainer(
      overrides: [
        agentTransportProvider.overrideWithValue(repo),
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    container.read(modelCatalogProvider);
  });

  tearDown(() {
    container.dispose();
    repo.dispose();
  });

  Future<void> pumpWidgetWithApp(
    WidgetTester tester, {
    required Widget child,
    Size size = const Size(1040, 800),
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: ShadApp(
          theme: ZoraTheme.lightTheme,
          darkTheme: ZoraTheme.darkTheme,
          themeMode: themeMode,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: child,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets(
    'renders Stitch spotlight, standby list, and hides edit/delete on mock',
    (tester) async {
      await pumpWidgetWithApp(tester, child: const ModelsSettingsPanel());
      repo.emitModels(_sampleModels());
      await tester.pumpAndSettle();

      expect(find.text('智能体规划器模型'), findsOneWidget);
      expect(find.text('+ 接入新模型'), findsOneWidget);
      expect(find.text('当前默认启用'), findsOneWidget);
      expect(find.text('使用中'), findsOneWidget);
      expect(
        find.text('deepseek-chat  ·  https://api.deepseek.com/v1'),
        findsOneWidget,
      );
      expect(find.text('备选接入模型 (2)'), findsOneWidget);
      expect(find.text('本地调试模型'), findsOneWidget);
      expect(find.text('本地沙箱'), findsOneWidget);
      expect(find.text('mock-local  ·  localhost (离线可用)'), findsOneWidget);
      expect(find.text('启用'), findsNWidgets(2));
      // Active cloud (DeepSeek) + standby cloud (Gemini) = 2 delete buttons; mock has none.
      expect(find.byTooltip('删除'), findsNWidgets(2));
      expect(find.byTooltip('编辑配置'), findsOneWidget);
      expect(find.byTooltip('编辑'), findsOneWidget);
    },
  );

  testWidgets('activates and deletes standby models through the catalog', (
    tester,
  ) async {
    await pumpWidgetWithApp(tester, child: const ModelsSettingsPanel());
    repo.emitModels(_sampleModels());
    await tester.pumpAndSettle();

    await tester.tap(find.text('启用').first);
    await tester.pump();
    expect(repo.commands, contains('model.activate:model_gemini'));

    await tester.tap(find.byTooltip('删除').last);
    await tester.pump();
    expect(repo.commands, contains('model.delete:model_gemini'));
  });

  Future<void> selectProviderOption(WidgetTester tester, String label) async {
    final trigger = find.byKey(const Key('provider_select_trigger'));
    await tester.ensureVisible(trigger);
    await tester.tap(trigger);
    await tester.pumpAndSettle();
    final option = find.descendant(
      of: find.byType(MenuItemButton),
      matching: find.text(label),
    );
    await tester.ensureVisible(option);
    await tester.tap(option);
    await tester.pumpAndSettle();
  }

  testWidgets(
    'switches purpose to image_generation, exposes all image vendors, and reveals sample toggle',
    (tester) async {
      await pumpWidgetWithApp(tester, child: const ModelsSettingsPanel());
      repo.emitModels([
        ..._sampleModels(),
        {
          'id': 'model_img',
          'name': 'OpenAI Image',
          'provider': 'openai',
          'endpoint': 'https://api.openai.com/v1',
          'modelId': 'gpt-image-1',
          'purpose': 'image_generation',
          'isActive': 1,
          'type': 'openai-compatible',
        },
      ]);
      await tester.pumpAndSettle();

      expect(find.text('对话模型 (3)'), findsOneWidget);
      expect(find.text('图片生成 (1)'), findsOneWidget);
      expect(find.textContaining('测试时生成一张样例图验证'), findsNothing);

      await tester.tap(find.text('图片生成 (1)'));
      await tester.pumpAndSettle();

      expect(find.text('文生图任务将优先使用此模型'), findsOneWidget);
      expect(
        find.text('gpt-image-1  ·  https://api.openai.com/v1'),
        findsOneWidget,
      );
      expect(find.textContaining('测试时生成一张样例图验证'), findsOneWidget);

      // Open provider dropdown -> verify all image vendors are listed & select SiliconFlow.
      await tester.ensureVisible(
        find.byKey(const Key('provider_select_trigger')),
      );
      await tester.tap(find.byKey(const Key('provider_select_trigger')));
      await tester.pumpAndSettle();
      for (final vendor in [
        'OpenAI 图片生成',
        'Google Gemini (Imagen)',
        '智谱 CogView',
        '火山引擎 · 豆包 Seedream',
        '硅基流动 SiliconFlow',
        'xAI Grok Imagine',
        'Together AI',
        '通义万相 (阿里云百炼)',
        'MiniMax 图片生成',
        '本地模拟图片生成',
        'OpenAI 兼容 (自定义)',
      ]) {
        expect(
          find.descendant(
            of: find.byType(MenuItemButton),
            matching: find.text(vendor),
          ),
          findsOneWidget,
        );
      }

      final sfOption = find.descendant(
        of: find.byType(MenuItemButton),
        matching: find.text('硅基流动 SiliconFlow'),
      );
      await tester.ensureVisible(sfOption);
      await tester.tap(sfOption);
      await tester.pumpAndSettle();

      await tester.tap(find.textContaining('测试时生成一张样例图验证'));
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextField, 'sk-••••••••••••'),
        'sk-img-test',
      );
      await tester.tap(find.text('测试连通性'));
      await tester.pump();

      expect(
        repo.commands.where((c) => c.startsWith('model.test:')),
        hasLength(1),
      );
      expect(repo.lastModelTest!['purpose'], 'image_generation');
      expect(repo.lastModelTest!['provider'], 'siliconflow');
      expect(repo.lastModelTest!['endpoint'], 'https://api.siliconflow.cn/v1');
      expect(
        repo.lastModelTest!['modelId'],
        'black-forest-labs/FLUX.1-schnell',
      );
      expect(repo.lastModelTest!['generateSample'], isTrue);
      repo.emitTestResult(ok: true);
      await tester.pumpAndSettle();
      expect(container.read(modelProbeProvider).canSaveModel, isTrue);
    },
  );

  testWidgets(
    'provider dropdown, custom name field, edit cancel, and add flow work',
    (tester) async {
      await pumpWidgetWithApp(tester, child: const ModelsSettingsPanel());
      repo.emitModels(_sampleModels());
      await tester.pumpAndSettle();

      // Switch to OpenAI 兼容 (自定义) reveals custom name input.
      await selectProviderOption(tester, 'OpenAI 兼容 (自定义)');
      expect(find.text('自定义服务商名称'), findsOneWidget);

      // Click edit on Gemini -> switches form to edit mode & populates fields.
      await tester.tap(find.byTooltip('编辑').first);
      await tester.pumpAndSettle();
      expect(find.text('编辑模型配置'), findsOneWidget);
      expect(find.text('取消编辑'), findsOneWidget);
      expect(find.text('保存修改'), findsOneWidget);

      await tester.tap(find.text('取消编辑'));
      await tester.pumpAndSettle();
      expect(find.text('注册新模型'), findsOneWidget);
      expect(find.text('保存并接入'), findsOneWidget);

      // Select DeepSeek preset via dropdown, enter API key, test, and submit.
      await selectProviderOption(tester, 'DeepSeek');
      await tester.enterText(
        find.widgetWithText(TextField, 'sk-••••••••••••'),
        'sk-deepseek-key',
      );
      await tester.tap(find.text('测试连通性'));
      await tester.pump();

      expect(
        repo.commands.where((c) => c.startsWith('model.test:')),
        hasLength(1),
      );
      expect(repo.lastModelTest!['provider'], 'deepseek');
      expect(repo.lastModelTest!['modelId'], 'deepseek-flash');

      repo.emitTestResult(ok: true, probeId: 'probe_ds_1', latencyMs: 55);
      await tester.pumpAndSettle();
      expect(find.text('测试通过 · 55 毫秒'), findsOneWidget);

      await tester.tap(find.text('保存并接入'));
      await tester.pump();
      expect(
        repo.commands.where((c) => c.startsWith('model.add:')),
        hasLength(1),
      );
      expect(repo.lastModelAdd!['probeId'], 'probe_ds_1');
      expect(repo.lastModelAdd!['provider'], 'deepseek');
      expect(container.read(modelProbeProvider).saving, isTrue);
      repo.emitModels(_sampleModels(), operation: 'model.add');
      await tester.pumpAndSettle();
      expect(container.read(modelProbeProvider).saved, isTrue);
    },
  );

  testWidgets('新增 Anthropic 模型时可从提示词协议切换到原生工具调用', (tester) async {
    await pumpWidgetWithApp(tester, child: const ModelsSettingsPanel());
    repo.emitModels([]);
    await tester.pumpAndSettle();
    await selectProviderOption(tester, 'Anthropic');
    await tester.enterText(
      find.widgetWithText(TextField, 'sk-••••••••••••'),
      'test-key',
    );
    await tester.tap(find.text('测试连通性'));
    await tester.pump();
    expect(repo.lastModelTest!['modelId'], 'claude-sonnet-4-6');
    repo.emitTestResult(
      ok: true,
      capability: const {
        'parameter_schema': {
          'type': 'object',
          'properties': {
            'toolCalling': {
              'type': 'string',
              'title': '工具调用协议',
              'enum': ['prompt', 'native'],
              'default': 'prompt',
            },
          },
        },
      },
    );
    await tester.pumpAndSettle();
    final protocol = find.byKey(const ValueKey('model-param-toolCalling'));
    expect(
      find.descendant(of: protocol, matching: find.text('prompt')),
      findsOneWidget,
    );
    await tester.ensureVisible(protocol);
    await tester.tap(protocol);
    await tester.pumpAndSettle();
    await tester.tap(find.text('native').last);
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('保存并接入'));
    await tester.tap(find.text('保存并接入'));
    await tester.pump();
    expect(repo.lastModelAdd!['capability'], {
      'parameters': {'toolCalling': 'native'},
    });
    repo.emitModels(_sampleModels(), operation: 'model.add');
    await tester.pumpAndSettle();
    expect(container.read(modelProbeProvider).saved, isTrue);
  });

  testWidgets(
    'editing restores defaults and saves only schema fields after retesting',
    (tester) async {
      const schema = {
        'type': 'object',
        'properties': {
          'thinking': {
            'type': 'string',
            'title': '思考模式',
            'enum': ['auto', 'on', 'off'],
            'default': 'auto',
          },
          'reasoningEffort': {
            'type': 'string',
            'title': '思考强度',
            'enum': ['low', 'high', 'max'],
            'default': 'high',
          },
        },
      };
      await pumpWidgetWithApp(tester, child: const ModelsSettingsPanel());
      final model = _sampleModels()[1]
        ..['name'] = '我的 Gemini'
        ..['parameter_schema'] = schema
        ..['parameters'] = {'thinking': 'off', 'reasoningEffort': 'max'};
      repo.emitModels([model]);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('编辑').first);
      await tester.pumpAndSettle();
      final mode = find.byKey(const ValueKey('model-param-thinking'));
      final effort = find.byKey(const ValueKey('model-param-reasoningEffort'));
      expect(
        find.descendant(of: mode, matching: find.text('关闭')),
        findsOneWidget,
      );
      expect(tester.widget<TextButton>(effort).onPressed, isNull);
      await tester.ensureVisible(mode);
      await tester.tap(mode);
      await tester.pumpAndSettle();
      await tester.tap(find.text('开启').last);
      await tester.pumpAndSettle();
      expect(tester.widget<TextButton>(effort).onPressed, isNotNull);
      await tester.ensureVisible(find.text('测试连通性'));
      await tester.tap(find.text('测试连通性'));
      await tester.pump();
      repo.emitTestResult(
        ok: true,
        capability: const {'parameter_schema': schema},
      );
      await tester.pumpAndSettle();
      expect(container.read(modelProbeProvider).canSaveModel, isTrue);
      await tester.ensureVisible(find.text('保存修改'));
      await tester.tap(find.text('保存修改'));
      await tester.pumpAndSettle();
      expect(repo.lastModelTest!['name'], '我的 Gemini');
      expect(repo.lastModelUpdate!['name'], '我的 Gemini');
      expect(repo.lastModelUpdate!['capability'], {
        'parameters': {'thinking': 'on', 'reasoningEffort': 'max'},
      });
      repo.emitModels([model], operation: 'model.update');
      await tester.pumpAndSettle();
      expect(mode, findsNothing);
    },
  );

  testWidgets(
    'image defaults show the actual resolution, no unrelated controls',
    (tester) async {
      await pumpWidgetWithApp(
        tester,
        child: const ModelsSettingsPanel(),
        size: const Size(490, 1100),
        themeMode: ThemeMode.dark,
      );
      repo.emitModels([
        {
          ..._sampleModels()[1],
          'purpose': 'image_generation',
          'modelId': 'gemini-2.5-flash-image',
        },
      ]);
      await tester.pumpAndSettle();
      await tester.tap(find.text('图片生成 (1)'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('编辑').first);
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('测试连通性'));
      await tester.tap(find.text('测试连通性'));
      await tester.pump();
      repo.emitTestResult(
        ok: true,
        capability: const {
          'parameter_schema': {
            'properties': {
              'aspectRatio': {
                'type': 'string',
                'title': '画面比例',
                'enum': ['1:1', '9:16'],
                'default': '1:1',
                'resolutions': {'1:1': '1024x1024', '9:16': '768x1344'},
              },
            },
          },
        },
      );
      await tester.pumpAndSettle();
      final ratio = find.byKey(const ValueKey('model-param-aspectRatio'));
      await tester.ensureVisible(ratio);
      await tester.tap(ratio);
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('768×1344').last);
      await tester.pumpAndSettle();
      expect(container.read(modelProbeProvider).parameters.values, {
        'aspectRatio': '9:16',
      });
      expect(find.text('生成质量'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'English settings fit phone and desktop widths and preserve model names',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: ShadApp(
            locale: const Locale('en'),
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            theme: ZoraTheme.lightTheme,
            home: const Scaffold(body: SettingsPage()),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('General settings'), findsOneWidget);
      expect(find.text('Apply and reconnect'), findsOneWidget);
      await tester.tap(find.text('Devices'));
      await tester.pumpAndSettle();
      expect(
        find.text('Enter the six-digit code shown on your desktop'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Security'));
      await tester.tap(find.text('Security'));
      repo.emit(
        ZoraEvent(
          eventId: 'security',
          type: 'security.status_response',
          seq: 0,
          createdAt: 1,
          source: 'system',
          scope: 'local',
          payload: {'engaged': false},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Global kill switch'), findsOneWidget);
      await tester.ensureVisible(find.text('Models'));
      await tester.tap(find.text('Models'));
      repo.emitModels(_sampleModels());
      await tester.pumpAndSettle();
      expect(find.text('Agent models'), findsOneWidget);
      expect(find.text('Chat (3)'), findsOneWidget);
      expect(find.text('本地调试模型'), findsOneWidget);
      expect(find.text('Local sandbox'), findsOneWidget);
      repo.emitModels([
        {..._sampleModels().last, 'id': 'mock-backend'},
      ]);
      await tester.pumpAndSettle();
      expect(find.text('Mock Local Model'), findsOneWidget);
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(1100, 560);
      await tester.pumpAndSettle();
      expect(find.text('Security & privacy'), findsOneWidget);
      await tester.tap(find.text('Devices'));
      await tester.pumpAndSettle();
      expect(find.text('Generate code'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'renders SettingsPage with directory and dark compact layout without overflow',
    (tester) async {
      // Desktop dark mode with SettingsPage directory sidebar + Models tab (scrollable height)
      tester.view.physicalSize = const Size(1100, 560);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      repo.emitModels(_sampleModels());
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: ShadApp(
            theme: ZoraTheme.lightTheme,
            darkTheme: ZoraTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: Scaffold(body: const SettingsPage()),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('设置目录'), findsOneWidget);
      expect(find.text('模型大脑'), findsOneWidget);
      expect(find.text('隐私路由策略'), findsOneWidget);
      final policyDescFinder = find.text('敏感上下文自动优先使用本地模型');
      expect(policyDescFinder, findsOneWidget);
      expect(tester.getSize(policyDescFinder).height, lessThan(24));

      await tester.tap(find.text('模型大脑'));
      // A different device may have edited its catalog since this connection.
      expect(repo.commands.where((c) => c == 'models'), hasLength(1));
      repo.emitModels(_sampleModels());
      await tester.pumpAndSettle();
      expect(find.text('智能体规划器模型'), findsOneWidget);
      expect(tester.takeException(), isNull);

      // Verify pinned header stays fixed when scrolling the body
      final headerBeforeY = tester.getTopLeft(find.text('智能体规划器模型')).dy;
      final addBtnBeforeY = tester.getTopLeft(find.text('+ 接入新模型')).dy;
      final switcherBeforeY = tester.getTopLeft(find.text('对话模型 (3)')).dy;
      await tester.drag(
        find.descendant(
          of: find.byType(ModelsSettingsPanel),
          matching: find.byWidgetPredicate(
            (w) =>
                w is SingleChildScrollView &&
                w.scrollDirection == Axis.vertical,
          ),
        ),
        const Offset(0, -240),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getTopLeft(find.text('智能体规划器模型')).dy,
        equals(headerBeforeY),
      );
      expect(tester.getTopLeft(find.text('+ 接入新模型')).dy, equals(addBtnBeforeY));
      expect(
        tester.getTopLeft(find.text('对话模型 (3)')).dy,
        lessThan(switcherBeforeY),
      );

      // Compact phone size (390x844) without overflow
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.text('模型'), findsOneWidget);
      expect(find.text('智能体规划器模型'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
