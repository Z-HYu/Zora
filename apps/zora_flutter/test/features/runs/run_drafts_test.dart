import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  late FakeAgentTransport transport;
  late ProviderContainer container;

  setUp(() {
    transport = FakeAgentTransport();
    container = ProviderContainer(
      overrides: [agentTransportProvider.overrideWithValue(transport)],
    );
    container.read(runBindingProvider);
    transport.connect();
  });
  tearDown(() {
    container.dispose();
    transport.dispose();
  });

  void delete(String id) => transport.emit(
    ZoraEvent(
      type: 'thread.deleted',
      eventId: 'removed-$id',
      seq: 0,
      createdAt: 1,
      source: 'system',
      scope: 'local',
      payload: {'thread_id': id},
    ),
  );

  test(
    'draft edits do not publish a Runs snapshot or retain an IME session',
    () {
      final vm = container.read(runBindingProvider).viewModel;
      final before = container.read(runProjectionProvider);
      final home = (vm.scope, null);
      const value = TextEditingValue(
        text: 'hello',
        selection: TextSelection.collapsed(offset: 3),
        composing: TextRange(start: 1, end: 4),
      );
      vm.drafts.edit(home, value);
      expect(container.read(runProjectionProvider), same(before));
      expect(
        container.read(runDraftsProvider).forEditor(home),
        value.copyWith(composing: TextRange.empty),
      );
      vm.drafts.edit(home, TextEditingValue.empty);
      expect(vm.drafts.read(home), TextEditingValue.empty);
    },
  );

  test(
    'clearing a recovered draft leaves the editor blank until navigation',
    () {
      final vm = container.read(runBindingProvider).viewModel;
      final home = (vm.scope, null);
      vm.drafts.edit(home, const TextEditingValue(text: 'original'));
      vm.selectThread('a');
      vm.drafts.edit((
        vm.scope,
        'a',
      ), const TextEditingValue(text: 'recovered'));
      delete('a');
      expect(vm.drafts.read(home).text, 'recovered');
      vm.drafts.edit(home, TextEditingValue.empty);
      expect(vm.drafts.read(home), TextEditingValue.empty);
      vm.selectThread('b');
      vm.selectThread(null);
      expect(vm.drafts.read(home).text, 'original');
    },
  );

  test('deletions and scope changes apply with no editor mounted', () {
    final vm = container.read(runBindingProvider).viewModel;
    final scope = vm.scope;
    vm.drafts.edit((scope, null), const TextEditingValue(text: 'home'));
    vm.selectThread('a');
    vm.drafts.edit((scope, 'a'), const TextEditingValue(text: 'private A'));
    vm.selectThread('b');
    vm.drafts.edit((scope, 'b'), const TextEditingValue(text: 'private B'));
    delete('a');
    expect(vm.drafts.read((scope, 'a')).text, isEmpty);
    expect(vm.drafts.read((scope, null)).text, 'home');
    delete('b');
    expect(vm.drafts.read((scope, null)).text, 'private B');
    transport.changeRunScope();
    expect(vm.scope, isNot(scope));
    vm.drafts.edit((scope, null), const TextEditingValue(text: 'late edit'));
    expect(vm.drafts.read((scope, null)).text, isEmpty);
    expect(vm.drafts.read((vm.scope, null)).text, isEmpty);
    vm.selectThread('a');
    expect(vm.drafts.read((vm.scope, 'a')).text, isEmpty);
  });
}
