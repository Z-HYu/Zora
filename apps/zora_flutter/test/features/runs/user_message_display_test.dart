import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

void main() {
  test('full new-run event sequence shows user bubble without synthetic process', () {
    // Simulate exact JSON wire format from Bun (as jsonDecode produces)
    final rawEvents = [
      {
        "schema_version": "zora.event.v1",
        "event_id": "evt_1",
        "type": "run.started",
        "run_id": "run_abc",
        "run_seq": 1,
        "thread_id": "th_1",
        "seq": 1,
        "created_at": 1000,
        "source": "system",
        "scope": "local",
        "payload": {"status": "running"}
      },
      {
        "schema_version": "zora.event.v1",
        "event_id": "evt_2",
        "type": "message.started",
        "run_id": "run_abc",
        "run_seq": 1,
        "seq": 2,
        "created_at": 1001,
        "source": "agent",
        "scope": "local",
        "payload": {"message_id": "msg_u1", "role": "user"}
      },
      {
        "schema_version": "zora.event.v1",
        "event_id": "evt_3",
        "type": "message.delta",
        "run_id": "run_abc",
        "run_seq": 1,
        "seq": 3,
        "created_at": 1002,
        "source": "agent",
        "scope": "local",
        "payload": {"message_id": "msg_u1", "role": "user", "delta": "最近的新闻"}
      },
      {
        "schema_version": "zora.event.v1",
        "event_id": "evt_4",
        "type": "message.completed",
        "run_id": "run_abc",
        "run_seq": 1,
        "seq": 4,
        "created_at": 1003,
        "source": "agent",
        "scope": "local",
        "payload": {"message_id": "msg_u1", "role": "user"}
      },
    ];

    const reducer = EventReducer();
    var state = const RunTimelineState();
    for (final raw in rawEvents) {
      // Exact path as AgentClient: jsonEncode then jsonDecode
      final decoded = jsonDecode(jsonEncode(raw)) as Map<String, dynamic>;
      final event = ZoraEvent.fromJson(decoded);
      state = reducer.reduceTimeline(state, event) ?? state;
    }

    expect(state.messages['msg_u1'], '最近的新闻');
    expect(state.events.length, 4);

    final items = buildTimelineItems(state);
    final users = items.whereType<TimelineUserMessage>().toList();
    expect(users, isNotEmpty, reason: 'items=$items messages=${state.messages}');
    expect(users.first.text, '最近的新闻');

    // No tool/skill events → no process card (thinking is not synthesized)
    expect(items.whereType<TimelineProcess>(), isEmpty);
    expect(items.whereType<TimelineMetaStarted>(), isNotEmpty);
  });
}
