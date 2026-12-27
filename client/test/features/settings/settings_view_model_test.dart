import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/app/language_provider.dart';
import 'package:zora_flutter/features/settings/settings_providers.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeAgentTransport transport;
  late ProviderContainer container;
  var eventId = 0;

  void emit(String type, Map<String, dynamic> payload, {String? id}) {
    transport.emit(
      ZoraEvent(
        eventId: id ?? 'evt-${++eventId}',
        type: type,
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: payload,
      ),
    );
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    transport = FakeAgentTransport()..connect();
    container = ProviderContainer(
      overrides: [
        agentTransportProvider.overrideWithValue(transport),
        sharedPreferencesProvider.overrideWithValue(
          await SharedPreferences.getInstance(),
        ),
      ],
    );
    addTearDown(transport.dispose);
    addTearDown(container.dispose);
  });

  test(
    'catalog owns a frozen, purpose-specific snapshot without refetching',
    () {
      ModelCatalogState read() => container.read(modelCatalogProvider);
      expect(read().isLoading, isTrue);
      expect(transport.commands, isEmpty);
      emit('model.list_response', {
        'models': [
          {'id': 'active', 'isActive': true, 'api_key': 'private'},
          {'id': 'custom', 'purpose': 'chat'},
          {'id': 'image', 'purpose': 'image_generation', 'isActive': 1},
        ],
      });
      final snapshot = read();
      expect(snapshot.rows, hasLength(3));
      expect(snapshot.rows.first, isNot(contains('api_key')));
      expect(snapshot.chatModels.map((m) => m['id']), ['active', 'custom']);
      expect(snapshot.imageModels.single['id'], 'image');
      expect(snapshot.resolveChat(draft: 'custom', pinned: 'active'), 'custom');
      expect(snapshot.resolveChat(draft: 'image', pinned: 'custom'), 'custom');
      expect(snapshot.resolveChat(pinned: 'missing'), 'active');
      expect(
        () => snapshot.rows.first['id'] = 'edited',
        throwsUnsupportedError,
      );
      emit('model.list_response', {
        'models': [
          {'id': 'next', 'isActive': 1},
        ],
      });
      expect(read().resolveChat(draft: 'custom'), 'next');
      transport.changeRunScope();
      expect(read().rows, isEmpty);
    },
  );

  test('re-entering model settings shares a pending catalog request', () {
    final catalog = container.read(modelCatalogProvider.notifier);
    catalog.refresh();
    expect(transport.commands, isEmpty);
    emit('model.list_response', {'models': []});
    catalog.refresh();
    catalog.refresh();
    expect(transport.commands, ['models']);
    emit('model.list_response', {
      'models': [
        {'id': 'added-elsewhere'},
      ],
    });
    expect(
      container.read(modelCatalogProvider).rows.single['id'],
      'added-elsewhere',
    );
  });

  test(
    'locale switches refresh model labels without replacing the catalog',
    () async {
      ModelCatalogState read() => container.read(modelCatalogProvider);
      container.listen(modelCatalogProvider, (_, _) {});
      final languages = container.read(languageSettingsProvider.notifier);
      final scope = read().scope;
      void snapshot(String name) => emit('model.list_response', {
        'models': [
          {'id': 'mock', 'name': name},
        ],
      });
      snapshot('本地调试模型');
      await languages.select(AppLanguage.en);
      await container.pump();
      expect(transport.commands, ['models']);
      expect(read().rows.single['name'], '本地调试模型');
      await languages.select(AppLanguage.zh);
      await container.pump();
      snapshot('Local debug model');
      expect(transport.commands, ['models', 'models']);
      expect(read().rows.single['name'], '本地调试模型');
      snapshot('更新后的模型');
      expect(read().rows.single['name'], '更新后的模型');
      expect(read().scope, scope);
      expect(read().isLoading, isFalse);
    },
  );

  test('an expired probe cannot be reused after the Runtime rejects it', () {
    container.listen(modelProbeProvider, (_, _) {});
    final form = container.read(modelProbeProvider.notifier);
    form.testModel(
      name: 'Primary',
      endpoint: 'https://primary.example/v1',
      apiKey: 'sk-test',
      modelId: 'gpt-primary',
    );
    emit('model.test_response', {
      'command_id': transport.commandIds['model.test'],
      'ok': true,
      'probe_id': 'old',
      'capability': {
        'parameter_schema': {
          'properties': {
            'count': {
              'type': 'integer',
              'minimum': 1,
              'maximum': 4,
              'default': 1,
            },
          },
        },
      },
    });
    form.setModelParameter('count', 3);
    bool save() => form.saveModel(
      name: 'Primary',
      endpoint: 'https://primary.example/v1',
      apiKey: 'sk-test',
      modelId: 'gpt-primary',
    );
    expect(save(), isTrue);
    emit('model.add_response', {
      'command_id': transport.commandIds['model.add'],
      'ok': false,
      'error': {'code': 'PROBE_EXPIRED', 'message': 'Probe expired'},
    });
    final state = container.read(modelProbeProvider);
    expect(state.parameters.values['count'], 3);
    expect(state.testPassed, isFalse);
    expect(state.canSaveModel, isFalse);
    expect(state.testMessage, contains('重新测试'));
    expect(save(), isFalse);
  });

  test('closing and reopening settings cannot consume an old probe', () async {
    final listener = container.listen(modelProbeProvider, (_, _) {});
    void probe() => container
        .read(modelProbeProvider.notifier)
        .testModel(
          name: 'Primary',
          endpoint: 'https://primary.example/v1',
          apiKey: 'sk-only-primary',
          modelId: 'gpt-primary',
        );
    probe();
    final old = transport.commandIds['model.test'];
    expect(old, isNotNull);
    expect(transport.lastModelTest?['apiKey'], 'sk-only-primary');
    listener.close();
    await container.pump();
    container.listen(modelProbeProvider, (_, _) {});
    probe();
    final current = transport.commandIds['model.test'];
    expect(current, isNot(old));
    emit('model.test_response', {
      'command_id': old,
      'ok': true,
      'probe_id': 'wrong',
    });
    expect(container.read(modelProbeProvider).isTesting, isTrue);
    emit('model.test_response', {
      'command_id': current,
      'ok': true,
      'probe_id': 'probe_1',
      'checks': {
        'disable_thinking': {'detail': 'verified'},
      },
      'capability': {'chat': true},
    });
    final state = container.read(modelProbeProvider);
    expect(state.testPassed, isTrue);
    expect(state.parameterNotice, contains('已验证'));
    container
        .read(modelProbeProvider.notifier)
        .saveModel(
          name: 'Primary',
          endpoint: 'https://primary.example/v1',
          apiKey: 'sk-only-primary',
          modelId: 'gpt-primary',
        );
    expect(transport.lastModelAdd?['probeId'], 'probe_1');
    expect(transport.lastModelAdd?['apiKey'], 'sk-only-primary');
    transport.transition(ConnectionPhase.disconnected);
    expect(container.read(modelProbeProvider).canSaveModel, isFalse);
  });

  test(
    'probe invalidation clears old values and validates the current schema',
    () {
      container.listen(modelProbeProvider, (_, _) {});
      final probe = container.read(modelProbeProvider.notifier);
      ModelParameters parameters() =>
          container.read(modelProbeProvider).parameters;
      probe.invalidateProbe(
        editing: {
          'parameter_schema': {
            'properties': {
              'count': {
                'type': 'integer',
                'minimum': 1,
                'maximum': 4,
                'default': 1,
              },
              'size': {
                'type': 'string',
                'pattern': r'^\d+x\d+$',
                'default': '1024x1024',
              },
            },
          },
          'parameters': {'count': 2, 'unused': 'old'},
        },
      );
      expect(parameters().values, {'count': 2, 'size': '1024x1024'});
      probe.setModelParameter('count', 5);
      expect(parameters().isValid, isFalse);
      probe.setModelParameter('count', 3);
      probe.setModelParameter('size', 'bad size');
      expect(parameters().isValid, isFalse);
      probe.setModelParameter('size', '1024x1536');
      expect(parameters().isValid, isTrue);
      probe.invalidateProbe();
      expect(parameters().values, isEmpty);
    },
  );

  test(
    'settings localize authorization errors and preserve provider diagnostics',
    () async {
      final security = container.read(securitySettingsProvider.notifier);
      security.setKillSwitch(true);
      emit('security.error', {'error': 'local_admin_required'});
      expect(container.read(securitySettingsProvider).error, '请在本机桌面端执行此操作。');
      await container
          .read(languageSettingsProvider.notifier)
          .select(AppLanguage.en);
      security.setKillSwitch(true);
      emit('security.error', {'error': 'local_admin_required'});
      expect(
        container.read(securitySettingsProvider).error,
        'Perform this action on the local desktop.',
      );

      container.listen(modelProbeProvider, (_, _) {});
      final probe = container.read(modelProbeProvider.notifier);
      void runProbe() => probe.testModel(
        name: 'Example',
        endpoint: 'https://example.com/v1',
        apiKey: 'sk-test',
        modelId: 'example',
      );
      runProbe();
      emit('model.test_response', {
        'command_id': transport.commandIds['model.test'],
        'ok': false,
        'error': {'code': 'PROVIDER_ERROR', 'message': 'Quota limit reached'},
      });
      expect(
        container.read(modelProbeProvider).testMessage,
        'Quota limit reached (PROVIDER_ERROR)',
      );
      runProbe();
      emit('model.test_response', {
        'command_id': transport.commandIds['model.test'],
        'ok': true,
        'probe_id': 'ok',
        'latency_ms': 15,
      });
      expect(
        container.read(modelProbeProvider).testMessage,
        'Test passed · 15 ms',
      );
    },
  );

  test(
    'security uses confirmed state and consumes an audit only once',
    () async {
      final security = container.read(securitySettingsProvider.notifier);
      SecurityState read() => container.read(securitySettingsProvider);
      expect(transport.commands, isEmpty);
      security.fetchSecurityStatus();
      emit('security.status_response', {
        'kill': {'engaged': false},
        'policy': {
          'allowlist': null,
          'denylist': ['shell.run'],
        },
      });
      expect(read().denylist, ['shell.run']);
      security.setKillSwitch(true);
      expect(read().loading, isTrue);
      expect(read().killEngaged, isFalse);
      for (var i = 0; i < 2; i++) {
        emit('security.kill_changed', {
          'kill': {'engaged': true},
        }, id: 'kill');
      }
      expect(read().loading, isFalse);
      expect(read().killEngaged, isTrue);
      final export = security.requestAuditExport();
      expect(read().exporting, isTrue);
      emit('audit.export_response', {'events': []}, id: 'export');
      expect(await export, {'events': []});
      emit('audit.export_response', {'events': []}, id: 'export');
      expect(read().exporting, isFalse);
      final denied = security.requestAuditExport();
      emit('audit.export_response', {'events': []}, id: 'export');
      expect(read().exporting, isTrue);
      emit('error', {
        'command_type': 'audit.export',
        'code': 'FORBIDDEN',
        'message': 'denied',
      });
      expect(read().exporting, isFalse);
      expect(await denied, isNull);
      expect(read().error, 'denied');
      transport.changeRunScope();
      expect(read().killEngaged, isFalse);
      expect(read().denylist, isEmpty);
    },
  );

  test(
    'applying an endpoint uses only the injected connection and preferences',
    () async {
      transport.deferHandshake = true;
      final repo = container.read(settingsRepositoryProvider);
      final url = await repo.applyAgentUrl('10.0.2.2:9000');
      expect(url, 'ws://10.0.2.2:9000');
      expect(await repo.loadAgentUrl(), url);
      expect(transport.serverUrl, url);
      expect(transport.connectCalls, 2);
      expect(transport.isConnected, isFalse);
    },
  );
}
