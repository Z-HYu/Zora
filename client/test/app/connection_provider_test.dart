import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/app/connection_provider.dart';

import '../support/fake_agent_transport.dart';

void main() {
  test('shares the initial snapshot and keeps tracking with no visible UI', () {
    final fake = FakeAgentTransport()..connect(url: 'ws://first:8080');
    addTearDown(fake.dispose);
    final container = ProviderContainer(
      overrides: [agentTransportProvider.overrideWithValue(fake)],
    );
    final a = container.listen(connectionProvider, (_, _) {});
    final b = container.listen(connectionProvider, (_, _) {});
    expect(a.read(), (
      url: 'ws://first:8080',
      phase: ConnectionPhase.connected,
    ));
    expect(b.read(), a.read());
    expect(fake.snapshotListens, 1);
    expect(fake.connectionListens, 0);
    expect(fake.eventListens, 0);
    expect(fake.connectCalls, 1);
    a.close();
    b.close();
    fake.transition(ConnectionPhase.disconnected);
    expect(
      container.read(connectionProvider).phase,
      ConnectionPhase.disconnected,
    );
    fake.deferHandshake = true;
    fake.connect(url: 'ws://second:9000');
    fake.connect(url: 'ws://third:9001');
    expect(container.read(connectionProvider), (
      url: 'ws://third:9001',
      phase: ConnectionPhase.connecting,
    ));
    fake.transition(ConnectionPhase.disconnected);
    expect(
      container.read(connectionProvider).phase,
      ConnectionPhase.disconnected,
    );
    expect(fake.commands, isEmpty);
    container.dispose();
    expect(fake.snapshotCancels, 1);
    expect(fake.disposeCalls, 0);
  });

  test('reconnect reuses the current endpoint only while disconnected', () {
    final fake = FakeAgentTransport()..connect(url: 'ws://first:8080');
    addTearDown(fake.dispose);
    final container = ProviderContainer.test(
      overrides: [agentTransportProvider.overrideWithValue(fake)],
    );
    final notifier = container.read(connectionProvider.notifier);
    notifier.reconnect();
    expect(fake.connectCalls, 1);

    fake.transition(ConnectionPhase.disconnected);
    fake.deferHandshake = true;
    notifier.reconnect();
    notifier.reconnect();
    expect(fake.connectCalls, 2);
    expect(container.read(connectionProvider), (
      url: 'ws://first:8080',
      phase: ConnectionPhase.connecting,
    ));

    fake.connect(url: 'ws://second:9000');
    fake.transition(ConnectionPhase.disconnected);
    notifier.reconnect();
    expect(fake.connectCalls, 4);
    expect(fake.serverUrl, 'ws://second:9000');
    expect(fake.commands, isEmpty);
    expect(fake.snapshotListens, 1);
  });

  test('containers never share endpoints or connection phases', () {
    final first = FakeAgentTransport();
    final second = FakeAgentTransport();
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final a = ProviderContainer.test(
      overrides: [agentTransportProvider.overrideWithValue(first)],
    );
    final b = ProviderContainer.test(
      overrides: [agentTransportProvider.overrideWithValue(second)],
    );
    expect(a.read(connectionProvider).phase, ConnectionPhase.disconnected);
    expect(b.read(connectionProvider), second.connection);
    first.connect(url: 'ws://first:8080');
    expect(a.read(connectionProvider), first.connection);
    expect(b.read(connectionProvider), second.connection);
    expect(second.connectCalls, 0);
  });
}
