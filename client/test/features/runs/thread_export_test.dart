import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:i18n/i18n.dart';
import 'package:zora_flutter/agent_client/agent_transport.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/app/app_providers.dart';
import 'package:zora_flutter/app/runtime_events.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:zora_flutter/features/runs/thread_export.dart';

import '../../support/fake_agent_transport.dart';

void main() {
  late FakeAgentTransport transport;
  late ProviderContainer container;

  void scenario(String name, WidgetTesterCallback check) {
    testWidgets(name, (tester) async {
      transport = FakeAgentTransport();
      container = ProviderContainer(
        overrides: [agentTransportProvider.overrideWithValue(transport)],
      );
      container.read(runProjectionProvider.notifier).start();
      transport.connect();
      try {
        await check(tester);
      } finally {
        container.dispose();
        transport.dispose();
      }
    });
  }

  Future<String> export() => exportThreadMarkdown(
    repository: container.read(runRepositoryProvider),
    source: container.read(runtimeEventsProvider),
    threadId: 'chat',
    title: 'History',
    strings: defaultStrings,
  );

  Map<String, Object> row(String id, String role, String text) => {
    'thread_id': 'chat',
    'run_id': 'run',
    'run_seq': 1,
    'created_at': 1,
    'id': id,
    'role': role,
    'content_json': [
      {'id': id, 'role': role, 'content': text},
      {'id': 'thought', 'role': 'reasoning', 'content': 'private'},
    ],
  };

  void reply(
    List<Map<String, Object>> rows, {
    String? before,
    String? command,
    String thread = 'chat',
    String type = 'thread.messages_response',
  }) {
    transport.emit(
      ZoraEvent(
        eventId: 'response',
        type: type,
        seq: 0,
        createdAt: 1,
        scope: 'local',
        source: 'system',
        payload: {
          'command_id': command ?? transport.lastMessagesCommandId,
          'thread_id': thread,
          'messages': rows,
          'has_more': before != null,
          'next_before_id': before,
        },
      ),
    );
  }

  scenario('exports only visible text in order without changing open history', (
    tester,
  ) async {
    container.read(runProjectionProvider.notifier).selectThread('other');
    final snapshot = container.read(runProjectionProvider);
    final result = export();
    final first = transport.lastMessagesCommandId;
    reply([], command: 'unrelated');
    reply([], thread: 'other');
    reply([
      row('a', 'assistant', 'Answer\n  **two**'),
      row('tool', 'tool', 'private'),
    ], before: 'a');
    await tester.pump();
    expect(transport.commands.last, 'messages:chat:a');
    expect(transport.lastMessagesCommandId, isNot(first));
    reply([], command: first);
    reply([row('q', 'user', 'Question')]);
    expect(
      await result,
      '# History\n\n## 用户\n\nQuestion\n\n## 助手\n\nAnswer\n  **two**\n',
    );
    expect(container.read(runProjectionProvider), same(snapshot));
    expect(transport.eventListens, 1);
    expect(transport.connectionListens, 1);
  });

  scenario('returns no document when the history has no visible text', (
    tester,
  ) async {
    final result = export();
    reply([row('a', 'assistant', '<<<tool_call>>>{"name":"read"}<<<end>>>')]);
    expect(await result, isEmpty);
  });

  scenario('rejects a repeated cursor without exporting a partial document', (
    tester,
  ) async {
    final result = export();
    reply([row('a', 'assistant', 'Answer')], before: 'a');
    await tester.pump();
    reply([row('a', 'assistant', 'Answer')], before: 'a');
    await expectLater(result, throwsFormatException);
  });

  scenario('fails closed on rejection, identity change or disconnect', (
    tester,
  ) async {
    var result = export();
    reply([], type: 'device.command_rejected');
    await expectLater(result, throwsStateError);
    result = export();
    transport.changeRunScope();
    await expectLater(result, throwsStateError);
    result = export();
    transport.transition(ConnectionPhase.disconnected);
    await expectLater(result, throwsStateError);
  });

  scenario('times out an unanswered page', (tester) async {
    final done = expectLater(export(), throwsA(isA<TimeoutException>()));
    await tester.pump(const Duration(seconds: 30));
    await done;
  });
}
