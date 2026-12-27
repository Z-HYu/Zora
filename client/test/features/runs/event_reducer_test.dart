import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';

void main() {
  group('EventReducer message payload', () {
    const reducer = EventReducer();

    test('accumulates user delta even when payload is plain Map', () {
      // jsonDecode-like maps should not require exact Map<String, dynamic>
      final event = ZoraEvent(
        eventId: 'e1',
        type: 'message.delta',
        runId: 'r1',
        seq: 1,
        createdAt: 1,
        source: 'agent',
        scope: 'local',
        // ignore: inference_failure_on_collection_literal
        payload: <dynamic, dynamic>{
          'message_id': 'u1',
          'delta': '最近的新闻',
          'role': 'user',
        },
      );
      final next = reducer.reduceTimeline(const RunTimelineState(), event);
      expect(next, isNotNull);
      expect(next!.messages['u1'], '最近的新闻');
    });
  });

  group('EventReducer workspace', () {
    const reducer = EventReducer();

    test('thread.list_response updates threads', () {
      final next = reducer.reduceWorkspace(
        const WorkspaceEventState(),
        ZoraEvent(
          eventId: '1',
          type: 'thread.list_response',
          seq: 0,
          createdAt: 0,
          source: 'system',
          scope: 'local',
          payload: {
            'threads': [
              {'id': 'run_1', 'title': 't'},
            ],
          },
        ),
      );
      expect(next, isNotNull);
      expect(next!.threads.length, 1);
      expect(next.threads.first['id'], 'run_1');
    });

    test('approval.list_response updates approvals', () {
      final next = reducer.reduceWorkspace(
        const WorkspaceEventState(),
        ZoraEvent(
          eventId: '2',
          type: 'approval.list_response',
          seq: 0,
          createdAt: 0,
          source: 'system',
          scope: 'local',
          payload: {
            'approvals': [
              {'id': 'appr_1'},
            ],
          },
        ),
      );
      expect(next!.approvals.length, 1);
    });
  });

  group('EventReducer timeline', () {
    const reducer = EventReducer();

    test('tracks pending approvals', () {
      var state = const RunTimelineState();
      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '1',
          type: 'approval.requested',
          runId: 'r',
          seq: 1,
          createdAt: 1,
          source: 'system',
          scope: 'local',
          payload: {'approval_id': 'ap1', 'summary': 'shell'},
        ),
      )!;
      expect(state.pendingApprovals.containsKey('ap1'), isTrue);

      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '2',
          type: 'approval.resolved',
          runId: 'r',
          seq: 2,
          createdAt: 2,
          source: 'system',
          scope: 'local',
          payload: {'approval_id': 'ap1', 'decision': 'approved'},
        ),
      )!;
      expect(state.pendingApprovals.containsKey('ap1'), isFalse);
    });

    test('marks terminal on run.completed', () {
      final state = reducer.reduceTimeline(
        const RunTimelineState(),
        ZoraEvent(
          eventId: '1',
          type: 'run.completed',
          runId: 'r',
          seq: 1,
          createdAt: 1,
          source: 'system',
          scope: 'local',
          payload: {'status': 'completed'},
        ),
      )!;
      expect(state.isTerminal, isTrue);
    });

    test('accumulates reasoning.message.delta', () {
      var state = reducer.reduceTimeline(
        const RunTimelineState(),
        ZoraEvent(
          eventId: '1',
          type: 'reasoning.message.started',
          runId: 'r',
          seq: 1,
          createdAt: 1,
          source: 'agent',
          scope: 'local',
          payload: {'message_id': 'reason_1', 'role': 'reasoning'},
        ),
      )!;
      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '2',
          type: 'reasoning.message.delta',
          runId: 'r',
          seq: 2,
          createdAt: 2,
          source: 'agent',
          scope: 'local',
          payload: {'message_id': 'reason_1', 'delta': '先分析，'},
        ),
      )!;
      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '3',
          type: 'reasoning.message.delta',
          runId: 'r',
          seq: 3,
          createdAt: 3,
          source: 'agent',
          scope: 'local',
          payload: {'message_id': 'reason_1', 'delta': '再回答。'},
        ),
      )!;
      expect(state.reasoning['reason_1'], '先分析，再回答。');
    });

    test('run.started clears terminal for multi-turn', () {
      var state = reducer.reduceTimeline(
        const RunTimelineState(),
        ZoraEvent(
          eventId: '1',
          type: 'run.completed',
          runId: 'r',
          seq: 1,
          createdAt: 1,
          source: 'system',
          scope: 'local',
          payload: {'status': 'completed'},
        ),
      )!;
      expect(state.isTerminal, isTrue);

      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '2',
          type: 'run.started',
          runId: 'r',
          seq: 2,
          createdAt: 2,
          source: 'system',
          scope: 'local',
          payload: {'status': 'running'},
        ),
      )!;
      expect(state.isTerminal, isFalse);
    });

    test('handles tool.args_delta, approval.expired, pause/resume and run.cancelled', () {
      var state = const RunTimelineState();

      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '1',
          type: 'tool.args_delta',
          runId: 'r',
          seq: 1,
          createdAt: 1,
          source: 'agent',
          scope: 'local',
          payload: {'tool_call_id': 'tc1', 'delta': '{"a":'},
        ),
      )!;
      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '2',
          type: 'tool.args_delta',
          runId: 'r',
          seq: 2,
          createdAt: 2,
          source: 'agent',
          scope: 'local',
          payload: {'tool_call_id': 'tc1', 'delta': '1}'},
        ),
      )!;
      expect(state.toolArgs['tc1'], '{"a":1}');

      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '3',
          type: 'approval.requested',
          runId: 'r',
          seq: 3,
          createdAt: 3,
          source: 'system',
          scope: 'local',
          payload: {'approval_id': 'ap_exp', 'summary': 'delete'},
        ),
      )!;
      expect(state.pendingApprovals.containsKey('ap_exp'), isTrue);

      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '4',
          type: 'approval.expired',
          runId: 'r',
          seq: 4,
          createdAt: 4,
          source: 'system',
          scope: 'local',
          payload: {'approval_id': 'ap_exp'},
        ),
      )!;
      expect(state.pendingApprovals.containsKey('ap_exp'), isFalse);

      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '5',
          type: 'run.paused',
          runId: 'r',
          seq: 5,
          createdAt: 5,
          source: 'system',
          scope: 'local',
          payload: {},
        ),
      )!;
      expect(state.runStatus, 'paused');

      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '6',
          type: 'run.resumed',
          runId: 'r',
          seq: 6,
          createdAt: 6,
          source: 'system',
          scope: 'local',
          payload: {},
        ),
      )!;
      expect(state.runStatus, 'running');

      state = reducer.reduceTimeline(
        state,
        ZoraEvent(
          eventId: '7',
          type: 'run.cancelled',
          runId: 'r',
          seq: 7,
          createdAt: 7,
          source: 'system',
          scope: 'local',
          payload: {'reason': 'cancelled'},
        ),
      )!;
      expect(state.isTerminal, isTrue);
      expect(state.runStatus, 'cancelled');
    });
  });
}
