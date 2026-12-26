import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

void main() {
  test(
    'full new-run event sequence shows user bubble without synthetic process',
    () {
      // Simulate exact JSON wire format from Bun (as jsonDecode produces)
      final rawEvents = [
        for (final (index, type) in [
          'RUN_STARTED',
          'TEXT_MESSAGE_START',
          'TEXT_MESSAGE_CONTENT',
          'TEXT_MESSAGE_END',
        ].indexed)
          {
            'type': type,
            'timestamp': 1000 + index,
            if (index == 0) ...{
              'runId': 'run_abc',
              'threadId': 't',
            } else
              'messageId': 'msg_u1',
            if (index == 1) 'role': 'user',
            if (index == 2) 'delta': '最近的新闻',
            'metadata': {
              'eventId': 'evt_$index',
              'seq': index + 1,
              'runSeq': 1,
              'scope': 'local',
              'source': 'agent',
              if (index > 0) ...{'runId': 'run_abc', 'threadId': 't'},
              if (index > 1) 'role': 'user',
            },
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
      expect(
        users,
        isNotEmpty,
        reason: 'items=$items messages=${state.messages}',
      );
      expect(users.first.text, '最近的新闻');

      // No tool/skill events → no process card (thinking is not synthesized)
      expect(items.whereType<TimelineProcess>(), isEmpty);
      expect(items.whereType<TimelineMetaStarted>(), isNotEmpty);
    },
  );
}
