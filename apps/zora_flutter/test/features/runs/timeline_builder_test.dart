import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

void main() {
  const reducer = EventReducer();

  RunTimelineState reduceAll(List<ZoraEvent> events) {
    var state = const RunTimelineState();
    for (final e in events) {
      state = reducer.reduceTimeline(state, e) ?? state;
    }
    return state;
  }

  List<String> labels(List<TimelineItem> items) {
    return items.map((e) {
      return switch (e) {
        TimelineUserMessage(:final text) => 'U:$text',
        TimelineAssistantMessage(:final text) => 'A:$text',
        TimelineMetaStarted(:final createdAt) => 'START:$createdAt',
        TimelineMetaCompleted(:final createdAt) => 'DONE:$createdAt',
        TimelineMetaFailed() => 'FAIL',
        TimelineProcess() => 'PROC',
        TimelineReasoning(:final text) => 'REASON:$text',
      };
    }).toList();
  }

  test('orders user before run started meta', () {
    final now = 1000;
    final state = reduceAll([
      ZoraEvent(
        eventId: '1',
        type: 'run.started',
        runId: 'r',
        seq: 1,
        createdAt: now,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: '2',
        type: 'message.delta',
        runId: 'r',
        seq: 2,
        createdAt: now + 1,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'u1', 'delta': 'hi', 'role': 'user'},
      ),
      ZoraEvent(
        eventId: '3',
        type: 'message.delta',
        runId: 'r',
        seq: 3,
        createdAt: now + 2,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': 'a1',
          'delta': 'hello',
          'role': 'assistant',
        },
      ),
      ZoraEvent(
        eventId: '4',
        type: 'run.completed',
        runId: 'r',
        seq: 4,
        createdAt: now + 3,
        source: 'system',
        scope: 'local',
        payload: {'status': 'completed'},
      ),
    ]);

    final items = buildTimelineItems(state);
    final L = labels(items);
    expect(L[0], 'U:hi');
    expect(L[1], 'START:1000');
    expect(L.contains('A:hello'), isTrue);
    expect(L.last, 'DONE:1003');
  });

  test('reasoning events render TimelineReasoning before assistant', () {
    final state = reduceAll([
      ZoraEvent(
        eventId: 's1',
        type: 'run.started',
        runId: 'r',
        seq: 1,
        createdAt: 100,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 'u1',
        type: 'message.delta',
        runId: 'r',
        seq: 2,
        createdAt: 110,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'u1', 'delta': 'hi', 'role': 'user'},
      ),
      ZoraEvent(
        eventId: 'rs',
        type: 'reasoning.started',
        runId: 'r',
        seq: 3,
        createdAt: 120,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'reason_1'},
      ),
      ZoraEvent(
        eventId: 'rm',
        type: 'reasoning.message.started',
        runId: 'r',
        seq: 4,
        createdAt: 121,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'reason_1', 'role': 'reasoning'},
      ),
      ZoraEvent(
        eventId: 'rd',
        type: 'reasoning.message.delta',
        runId: 'r',
        seq: 5,
        createdAt: 122,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'reason_1', 'delta': '分析意图'},
      ),
      ZoraEvent(
        eventId: 're',
        type: 'reasoning.completed',
        runId: 'r',
        seq: 6,
        createdAt: 123,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'reason_1'},
      ),
      ZoraEvent(
        eventId: 'a1',
        type: 'message.delta',
        runId: 'r',
        seq: 7,
        createdAt: 130,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': 'a1',
          'delta': '你好',
          'role': 'assistant',
        },
      ),
      ZoraEvent(
        eventId: 'c1',
        type: 'run.completed',
        runId: 'r',
        seq: 8,
        createdAt: 140,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
    ]);

    final L = labels(buildTimelineItems(state));
    expect(L, [
      'U:hi',
      'START:100',
      'REASON:分析意图',
      'A:你好',
      'DONE:140',
    ]);
  });

  test('second turn is running again after first completed (isTerminal reset)', () {
    final state = reduceAll([
      ZoraEvent(
        eventId: 's1',
        type: 'run.started',
        runId: 'r',
        seq: 1,
        createdAt: 100,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 'u1',
        type: 'message.delta',
        runId: 'r',
        seq: 2,
        createdAt: 110,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'u1', 'delta': 'hi', 'role': 'user'},
      ),
      ZoraEvent(
        eventId: 'c1',
        type: 'run.completed',
        runId: 'r',
        seq: 3,
        createdAt: 120,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 's2',
        type: 'run.started',
        runId: 'r',
        seq: 4,
        createdAt: 200,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 'u2',
        type: 'message.delta',
        runId: 'r',
        seq: 5,
        createdAt: 210,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'u2', 'delta': 'again', 'role': 'user'},
      ),
    ]);

    expect(state.isTerminal, isFalse);
    final items = buildTimelineItems(state);
    final L = labels(items);
    // First turn settled; second turn live — no synthetic thinking process.
    expect(L, [
      'U:hi',
      'START:100',
      'DONE:120',
      'U:again',
      'START:200',
    ]);
    expect(items.whereType<TimelineProcess>(), isEmpty);
  });

  test('multi-turn keeps each completed with its own turn (screenshot bug)', () {
    // Event order matches a real multi-turn run log
    final state = reduceAll([
      ZoraEvent(
        eventId: 's1',
        type: 'run.started',
        runId: 'r',
        seq: 1,
        createdAt: 100,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 'u1',
        type: 'message.delta',
        runId: 'r',
        seq: 2,
        createdAt: 110,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'u1', 'delta': '你好', 'role': 'user'},
      ),
      ZoraEvent(
        eventId: 'a1',
        type: 'message.delta',
        runId: 'r',
        seq: 3,
        createdAt: 120,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': 'a1',
          'delta': '你好！我是 Zora',
          'role': 'assistant',
        },
      ),
      ZoraEvent(
        eventId: 'c1',
        type: 'run.completed',
        runId: 'r',
        seq: 4,
        createdAt: 127,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 's2',
        type: 'run.started',
        runId: 'r',
        seq: 5,
        createdAt: 200,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 'u2',
        type: 'message.delta',
        runId: 'r',
        seq: 6,
        createdAt: 210,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'u2', 'delta': '美女是什么', 'role': 'user'},
      ),
      ZoraEvent(
        eventId: 'a2',
        type: 'message.delta',
        runId: 'r',
        seq: 7,
        createdAt: 220,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': 'a2',
          'delta': '美女是一个中文词汇',
          'role': 'assistant',
        },
      ),
      ZoraEvent(
        eventId: 'c2',
        type: 'run.completed',
        runId: 'r',
        seq: 8,
        createdAt: 241,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
    ]);

    final L = labels(buildTimelineItems(state));

    // Exact conversational spine
    expect(
      L.where((x) => x.startsWith('U:') || x.startsWith('A:') || x.startsWith('START') || x.startsWith('DONE')).toList(),
      [
        'U:你好',
        'START:100',
        'A:你好！我是 Zora',
        'DONE:127',
        'U:美女是什么',
        'START:200',
        'A:美女是一个中文词汇',
        'DONE:241',
      ],
    );

    // First DONE must appear before second user
    expect(L.indexOf('DONE:127'), lessThan(L.indexOf('U:美女是什么')));
    // Second START must appear after second user
    expect(L.indexOf('U:美女是什么'), lessThan(L.indexOf('START:200')));
    expect(L.indexOf('START:200'), lessThan(L.indexOf('A:美女是一个中文词汇')));
  });

  test('tool process sits between user and assistant of same turn', () {
    final state = reduceAll([
      ZoraEvent(
        eventId: '1',
        type: 'run.started',
        runId: 'r',
        seq: 1,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: '2',
        type: 'message.delta',
        runId: 'r',
        seq: 2,
        createdAt: 2,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'u1', 'delta': 'read x', 'role': 'user'},
      ),
      ZoraEvent(
        eventId: '3',
        type: 'tool.requested',
        runId: 'r',
        seq: 3,
        createdAt: 3,
        source: 'system',
        scope: 'local',
        payload: {
          'tool_call_id': 't1',
          'tool_name': 'file.read',
          'preview': {'path': 'a.txt'},
        },
      ),
      ZoraEvent(
        eventId: '4',
        type: 'tool.completed',
        runId: 'r',
        seq: 4,
        createdAt: 4,
        source: 'tool',
        scope: 'local',
        payload: {
          'tool_call_id': 't1',
          'result': {'content': 'ok'},
        },
      ),
      ZoraEvent(
        eventId: '5',
        type: 'message.delta',
        runId: 'r',
        seq: 5,
        createdAt: 5,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': 'a1',
          'delta': 'done',
          'role': 'assistant',
        },
      ),
      ZoraEvent(
        eventId: '6',
        type: 'run.completed',
        runId: 'r',
        seq: 6,
        createdAt: 6,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
    ]);

    final items = buildTimelineItems(state);
    final L = labels(items);
    expect(L.indexOf('U:read x'), lessThan(L.indexOf('PROC')));
    expect(L.indexOf('PROC'), lessThan(L.indexOf('A:done')));
    expect(L.last, 'DONE:6');
  });

  test('screen.capture result exposes imagePath on the process step', () {
    final state = reduceAll([
      ZoraEvent(
        eventId: 's1',
        type: 'run.started',
        runId: 'r',
        seq: 1,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 't1',
        type: 'tool.requested',
        runId: 'r',
        seq: 2,
        createdAt: 2,
        source: 'agent',
        scope: 'local',
        payload: {
          'tool_call_id': 'tc_1',
          'tool_name': 'screen.capture',
        },
      ),
      ZoraEvent(
        eventId: 't2',
        type: 'tool.completed',
        runId: 'r',
        seq: 3,
        createdAt: 3,
        source: 'tool',
        scope: 'local',
        payload: {
          'tool_call_id': 'tc_1',
          'result': {
            'ok': true,
            'path': '/tmp/zora-cap/shot.png',
            'mime': 'image/png',
            'bytes': 2048,
          },
        },
      ),
    ]);

    final proc = buildTimelineItems(state).whereType<TimelineProcess>().single;
    expect(proc.steps, hasLength(1));
    expect(proc.steps.first.imagePath, '/tmp/zora-cap/shot.png');
    expect(proc.steps.first.detail, 'PNG · 2048 bytes');
  });
}
