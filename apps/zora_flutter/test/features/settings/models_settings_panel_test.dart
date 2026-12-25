import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/settings/settings_page.dart';
import 'package:zora_flutter/features/settings/settings_repository.dart';
import 'package:zora_flutter/features/settings/settings_view_model.dart';
import 'package:zora_flutter/features/settings/widgets/models_settings_panel.dart';
import 'package:zora_flutter/theme.dart';

import '../../support/fake_agent_transport.dart';

class _FakeSettingsRepository extends SettingsRepository {
  final _modelsController = StreamController<List<dynamic>>.broadcast();
  final _modelTestController = StreamController<ZoraEvent>.broadcast();
  final _modelAddErrorController = StreamController<ZoraEvent>.broadcast();
  final _securityController = StreamController<ZoraEvent>.broadcast();
  final _auditController = StreamController<ZoraEvent>.broadcast();
  final _securityErrorController = StreamController<ZoraEvent>.broadcast();

  List<Map<String, dynamic>> seededModels = [];
  final List<String> activatedIds = [];
  final List<String> deletedIds = [];
  final List<Map<String, dynamic>> testCalls = [];
  final List<Map<String, dynamic>> addCalls = [];
  final List<Map<String, dynamic>> updateCalls = [];
  int fetchCount = 0;

  @override
  Stream<List<dynamic>> get modelsStream => _modelsController.stream;

  @override
  Stream<ZoraEvent> get modelTestStream => _modelTestController.stream;

  @override
  Stream<ZoraEvent> get modelAddErrorStream => _modelAddErrorController.stream;

  @override
  Stream<ZoraEvent> get securityStatusStream => _securityController.stream;

  @override
  Stream<ZoraEvent> get auditExportStream => _auditController.stream;

  @override
  Stream<ZoraEvent> get securityErrorStream => _securityErrorController.stream;

  @override
  Future<String> loadAgentUrl() async => 'ws://127.0.0.1:8080';

  @override
  void fetchModels() {
    fetchCount++;
    final snapshot = List<Map<String, dynamic>>.from(seededModels);
    scheduleMicrotask(() {
      if (!_modelsController.isClosed) {
        _modelsController.add(snapshot);
      }
    });
  }

  void emitModels(List<Map<String, dynamic>> models) {
    seededModels = models;
    _modelsController.add(models);
  }

  void emitTestResult({
    required bool ok,
    String probeId = 'probe_1',
    int latencyMs = 42,
    String? errorCode,
    String? errorMessage,
    Map<String, dynamic>? capability,
  }) {
    _modelTestController.add(
      ZoraEvent(
        eventId: 'evt_test_${DateTime.now().microsecondsSinceEpoch}',
        type: 'model.test_response',
        seq: 1,
        createdAt: DateTime.now().millisecondsSinceEpoch,
        source: 'agent',
        scope: 'settings',
        payload: ok
            ? {
                'ok': true,
                'probe_id': probeId,
                'latency_ms': latencyMs,
                'capability': capability ?? {'chat': true},
              }
            : {
                'ok': false,
                'error': {
                  'code': errorCode ?? 'FAILED',
                  'message': errorMessage ?? '连通性测试失败',
                },
              },
      ),
    );
  }

  @override
  void activateModel(String id) {
    activatedIds.add(id);
  }

  @override
  void deleteModel(String id) {
    deletedIds.add(id);
  }

  @override
  void testModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String purpose = 'chat',
    bool generateSample = false,
    String? existingId,
  }) {
    testCalls.add({
      'name': name,
      'endpoint': endpoint,
      'apiKey': apiKey,
      'modelId': modelId,
      'provider': provider,
      'purpose': purpose,
      'generateSample': generateSample,
      'existingId': existingId,
    });
  }

  @override
  void addModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    String purpose = 'chat',
    Map<String, dynamic>? capability,
  }) {
    addCalls.add({
      'capability': capability,
      'name': name,
      'endpoint': endpoint,
      'apiKey': apiKey,
      'modelId': modelId,
      'probeId': probeId,
      'provider': provider,
      'purpose': purpose,
    });
  }

  @override
  void updateModel({
    required String id,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    String purpose = 'chat',
    Map<String, dynamic>? capability,
  }) {
    updateCalls.add({
      'capability': capability,
      'id': id,
      'name': name,
      'endpoint': endpoint,
      'apiKey': apiKey,
      'modelId': modelId,
      'probeId': probeId,
      'provider': provider,
      'purpose': purpose,
    });
  }

  Future<void> dispose() async {
    await _modelsController.close();
    await _modelTestController.close();
    await _modelAddErrorController.close();
    await _securityController.close();
    await _auditController.close();
    await _securityErrorController.close();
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

  late _FakeSettingsRepository repo;
  late SettingsViewModel viewModel;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AgentClient.autoReconnect = false;
    AgentClient().debugReset();
    repo = _FakeSettingsRepository()..seededModels = _sampleModels();
    viewModel = SettingsViewModel(repository: repo);
  });

  tearDown(() async {
    viewModel.dispose();
    await repo.dispose();
    AgentClient().debugReset();
    AgentClient.autoReconnect = true;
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
      ShadApp(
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
    );
    await tester.pump();
  }

  testWidgets(
    'renders Stitch spotlight, standby list, and hides edit/delete on mock',
    (tester) async {
      await pumpWidgetWithApp(
        tester,
        child: ModelsSettingsPanel(viewModel: viewModel),
      );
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
      expect(
        find.text('mock-local  ·  localhost (离线可用)'),
        findsOneWidget,
      );
      expect(find.text('启用'), findsNWidgets(2));
      // Active cloud (DeepSeek) + standby cloud (Gemini) = 2 delete buttons; mock has none.
      expect(find.byTooltip('删除'), findsNWidgets(2));
      expect(find.byTooltip('编辑配置'), findsOneWidget);
      expect(find.byTooltip('编辑'), findsOneWidget);
    },
  );

  testWidgets('activates and deletes standby models via ViewModel', (
    tester,
  ) async {
    await pumpWidgetWithApp(
      tester,
      child: ModelsSettingsPanel(viewModel: viewModel),
    );
    repo.emitModels(_sampleModels());
    await tester.pumpAndSettle();

    await tester.tap(find.text('启用').first);
    await tester.pump();
    expect(repo.activatedIds, ['model_gemini']);

    await tester.tap(find.byTooltip('删除').last);
    await tester.pump();
    expect(repo.deletedIds, ['model_gemini']);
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
      await pumpWidgetWithApp(
        tester,
        child: ModelsSettingsPanel(viewModel: viewModel),
      );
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
      await tester.ensureVisible(find.byKey(const Key('provider_select_trigger')));
      await tester.tap(find.byKey(const Key('provider_select_trigger')));
      await tester.pumpAndSettle();
      for (final vendor in [
        'OpenAI Image',
        'Google Gemini (Imagen)',
        '智谱 CogView',
        '火山引擎 · 豆包 Seedream',
        '硅基流动 SiliconFlow',
        'xAI Grok Imagine',
        'Together AI',
        '通义万相 (阿里云百炼)',
        'MiniMax Image',
        'Mock Local Image',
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

      expect(repo.testCalls, hasLength(1));
      expect(repo.testCalls.single['purpose'], 'image_generation');
      expect(repo.testCalls.single['provider'], 'siliconflow');
      expect(
        repo.testCalls.single['endpoint'],
        'https://api.siliconflow.cn/v1',
      );
      expect(
        repo.testCalls.single['modelId'],
        'black-forest-labs/FLUX.1-schnell',
      );
      expect(repo.testCalls.single['generateSample'], isTrue);
    },
  );

  testWidgets(
    'provider dropdown, custom name field, edit cancel, and add flow work',
    (tester) async {
      await pumpWidgetWithApp(
        tester,
        child: ModelsSettingsPanel(viewModel: viewModel),
      );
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

      expect(repo.testCalls, hasLength(1));
      expect(repo.testCalls.single['provider'], 'deepseek');
      expect(repo.testCalls.single['modelId'], 'deepseek-flash');

      repo.emitTestResult(ok: true, probeId: 'probe_ds_1', latencyMs: 55);
      await tester.pumpAndSettle();
      expect(find.text('测试通过 · 55ms'), findsOneWidget);

      await tester.tap(find.text('保存并接入'));
      await tester.pump();
      expect(repo.addCalls, hasLength(1));
      expect(repo.addCalls.single['probeId'], 'probe_ds_1');
      expect(repo.addCalls.single['provider'], 'deepseek');
    },
  );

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
      await pumpWidgetWithApp(
        tester,
        child: ModelsSettingsPanel(viewModel: viewModel),
      );
      final model = _sampleModels()[1]
        ..['parameter_schema'] = schema
        ..['parameters'] = {'thinking': 'off', 'reasoningEffort': 'max'};
      repo.emitModels([model]);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('编辑').first);
      await tester.pumpAndSettle();
      final mode = find.byKey(const ValueKey('model-param-thinking'));
      final effort = find.byKey(const ValueKey('model-param-reasoningEffort'));
      expect(find.descendant(of: mode, matching: find.text('关闭')), findsOneWidget);
      expect(tester.widget<TextButton>(effort).onPressed, isNull);
      await tester.ensureVisible(mode);
      await tester.tap(mode);
      await tester.pumpAndSettle();
      await tester.tap(find.text('开启').last);
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextButton>(effort).onPressed,
        isNotNull,
      );
      await tester.ensureVisible(find.text('测试连通性'));
      await tester.tap(find.text('测试连通性'));
      await tester.pump();
      repo.emitTestResult(
        ok: true,
        capability: const {'parameter_schema': schema},
      );
      await tester.pumpAndSettle();
      expect(viewModel.canSaveModel, isTrue);
      await tester.ensureVisible(find.text('保存修改'));
      await tester.tap(find.text('保存修改'));
      await tester.pumpAndSettle();
      expect(repo.updateCalls.single['capability'], {
        'parameters': {'thinking': 'on', 'reasoningEffort': 'max'},
      });
      expect(mode, findsNothing);
    },
  );

  testWidgets(
    'image defaults show the actual resolution, no unrelated controls',
    (tester) async {
      await pumpWidgetWithApp(
        tester,
        child: ModelsSettingsPanel(viewModel: viewModel),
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
      expect(viewModel.parameters.values, {'aspectRatio': '9:16'});
      expect(find.text('生成质量'), findsNothing);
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

      final transport = FakeAgentTransport();
      addTearDown(transport.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            agentTransportProvider.overrideWithValue(transport),
            sharedPreferencesProvider.overrideWithValue(
              await SharedPreferences.getInstance(),
            ),
          ],
          child: ShadApp(
            theme: ZoraTheme.lightTheme,
            darkTheme: ZoraTheme.darkTheme,
            themeMode: ThemeMode.dark,
            home: Scaffold(body: SettingsPage(viewModel: viewModel)),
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
          matching: find.byWidgetPredicate((w) => w is SingleChildScrollView && w.scrollDirection == Axis.vertical),
        ),
        const Offset(0, -240),
      );
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('智能体规划器模型')).dy, equals(headerBeforeY));
      expect(tester.getTopLeft(find.text('+ 接入新模型')).dy, equals(addBtnBeforeY));
      expect(tester.getTopLeft(find.text('对话模型 (3)')).dy, lessThan(switcherBeforeY));

      // Compact phone size (390x844) without overflow
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.text('模型'), findsOneWidget);
      expect(find.text('智能体规划器模型'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
