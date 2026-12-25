import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_bootstrap.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';

import '../support/fake_agent_transport.dart';

ZoraEvent event(String delta) => ZoraEvent(
  eventId: 'evt-$delta',
  runId: 'r',
  type: 'message.delta',
  seq: 1,
  createdAt: 1,
  source: 'agent',
  scope: 'local',
  payload: {'message_id': 'm', 'role': 'assistant', 'delta': delta},
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('bootstrap subscribes before the first synchronous event', () async {
    final prefs = await SharedPreferences.getInstance();
    final fake = FakeAgentTransport()..firstEvent = event('first');
    final boot = AppBootstrap.initialize(
      prefs: prefs,
      transport: fake,
      agentUrl: 'ws://fake',
    );
    addTearDown(boot.dispose);
    final vm = boot.container.read(legacyRunBindingProvider).viewModel;
    expect(boot.container.read(sharedPreferencesProvider), same(prefs));
    expect(boot.container.read(legacyRunBindingProvider).viewModel, same(vm));
    vm.start();
    expect(fake.connectCalls, 1);
    expect(fake.eventListens, 1);
    expect(fake.connectionListens, 1);
    expect(fake.commands, ['runs', 'approvals', 'models']);
    expect(vm.timelineFor('r').messages['m'], 'first');
    fake.emit(fake.firstEvent!);
    expect(vm.timelineFor('r').messages['m'], 'first');
    boot.dispose();
    boot.dispose();
    expect(fake.eventCancels, 1);
    expect(fake.connectionCancels, 1);
    expect(fake.disposeCalls, 1);
  });

  test(
    'separate containers isolate repositories, events, and actions',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final a = FakeAgentTransport();
      final b = FakeAgentTransport();
      final one = AppBootstrap.initialize(
        prefs: prefs,
        transport: a,
        agentUrl: 'ws://a',
      );
      final two = AppBootstrap.initialize(
        prefs: prefs,
        transport: b,
        agentUrl: 'ws://b',
      );
      addTearDown(one.dispose);
      addTearDown(two.dispose);
      final vmA = one.container.read(legacyRunBindingProvider).viewModel;
      final vmB = two.container.read(legacyRunBindingProvider).viewModel;
      expect(vmA, isNot(same(vmB)));
      a.emit(event('only-a'));
      expect(vmA.timelineFor('r').messages['m'], 'only-a');
      expect(vmB.timelineFor('r').messages, isEmpty);
      one.container.read(runRepositoryProvider).pauseRun('r');
      expect(a.commands, contains('pause:r'));
      expect(b.commands, isNot(contains('pause:r')));
      one.dispose();
      b.emit(event('only-b'));
      expect(vmB.timelineFor('r').messages['m'], 'only-b');
      expect(b.disposeCalls, 0);
    },
  );

  test('failed startup tears down the prestarted subscriptions', () async {
    final prefs = await SharedPreferences.getInstance();
    final fake = FakeAgentTransport()..failConnect = true;
    expect(
      () => AppBootstrap.initialize(
        prefs: prefs,
        transport: fake,
        agentUrl: 'ws://fake',
      ),
      throwsStateError,
    );
    expect(fake.connectCalls, 1);
    expect(fake.eventListens, 1);
    expect(fake.eventCancels, 1);
    expect(fake.connectionCancels, 1);
    expect(fake.disposeCalls, 1);
  });

  testWidgets('root exposes the prestarted instance and disposes once', (
    tester,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final fake = FakeAgentTransport();
    final boot = AppBootstrap.initialize(
      prefs: prefs,
      transport: fake,
      agentUrl: 'ws://fake',
    );
    final vm = boot.container.read(legacyRunBindingProvider).viewModel;
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: boot.container,
        child: AppRoot(
          bootstrap: boot,
          child: Consumer(
            builder: (context, ref, child) {
              expect(ref.watch(legacyRunBindingProvider).viewModel, same(vm));
              return const SizedBox.shrink();
            },
          ),
        ),
      ),
    );
    expect(fake.connectCalls, 1);
    expect(fake.eventListens, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    expect(fake.disposeCalls, 1);
    expect(fake.eventCancels, 1);
  });
}
