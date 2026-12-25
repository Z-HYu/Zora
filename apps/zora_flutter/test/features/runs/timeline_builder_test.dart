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
        TimelineMetaCancelled() => 'CANCEL',
        TimelineRunPaused() => 'PAUSED',
        TimelineModelChanged(:final modelId) => 'MODEL:$modelId',
        TimelineStepPill(:final stepName) => 'STEP:$stepName',
        TimelineSecurityAlert(:final title) => 'SEC:$title',
        TimelineStateDelta() => 'DELTA',
        TimelineGenUiCard(:final component) => 'A2UI:$component',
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
        runId: 'next',
        seq: 1,
        createdAt: 200,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 'u2',
        type: 'message.delta',
        runId: 'next',
        seq: 2,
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
    // Event order matches two executions in one thread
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
        runId: 'next',
        seq: 1,
        createdAt: 200,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 'u2',
        type: 'message.delta',
        runId: 'next',
        seq: 2,
        createdAt: 210,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'u2', 'delta': '美女是什么', 'role': 'user'},
      ),
      ZoraEvent(
        eventId: 'a2',
        type: 'message.delta',
        runId: 'next',
        seq: 3,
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
        runId: 'next',
        seq: 4,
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

  test('renders AG-UI Part A & B events (step, security, state delta, pause, model change, A2UI, cancel)', () {
    final state = reduceAll([
      ZoraEvent(
        eventId: 'e1',
        type: 'run.started',
        runId: 'r',
        seq: 1,
        createdAt: 100,
        source: 'system',
        scope: 'local',
        payload: {},
      ),
      ZoraEvent(
        eventId: 'e2',
        type: 'message.delta',
        runId: 'r',
        seq: 2,
        createdAt: 101,
        source: 'user',
        scope: 'remote',
        payload: {
          'message_id': 'u1',
          'delta': '检查生产环境',
          'attachments': [
            {'name': 'report.pdf', 'path': '/tmp/report.pdf', 'kind': 'file'},
          ],
          'role': 'user',
        },
      ),
      ZoraEvent(
        eventId: 'e3',
        type: 'step.finished',
        runId: 'r',
        seq: 3,
        createdAt: 105,
        source: 'system',
        scope: 'local',
        payload: {
          'step_name': 'context_load',
          'complexity': 'medium',
          'thinking': 'low',
        },
      ),
      ZoraEvent(
        eventId: 'e4',
        type: 'reasoning.encrypted',
        runId: 'r',
        seq: 4,
        createdAt: 106,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'reason_enc'},
      ),
      ZoraEvent(
        eventId: 'e5',
        type: 'security.injection_hint',
        runId: 'r',
        seq: 5,
        createdAt: 110,
        source: 'system',
        scope: 'local',
        payload: {
          'summary': '检测到潜在提示词注入',
          'pattern': 'ignore previous instructions',
          'source_tool': 'browser.read',
        },
      ),
      ZoraEvent(
        eventId: 'e6',
        type: 'policy.violation',
        runId: 'r',
        seq: 6,
        createdAt: 112,
        source: 'system',
        scope: 'local',
        payload: {
          'reason': '敏感文件读取被拦截',
          'path': '~/.ssh/id_rsa',
        },
      ),
      ZoraEvent(
        eventId: 'e7',
        type: 'tool.requested',
        runId: 'r',
        seq: 7,
        createdAt: 120,
        source: 'agent',
        scope: 'local',
        payload: {
          'tool_call_id': 'tc_arg',
          'tool_name': 'shell.exec',
          'risk_level': 'high',
        },
      ),
      ZoraEvent(
        eventId: 'e8',
        type: 'tool.args_delta',
        runId: 'r',
        seq: 8,
        createdAt: 121,
        source: 'agent',
        scope: 'local',
        payload: {
          'tool_call_id': 'tc_arg',
          'delta': '{"cmd":"npm test"}',
        },
      ),
      ZoraEvent(
        eventId: 'e9',
        type: 'tool.progress',
        runId: 'r',
        seq: 9,
        createdAt: 125,
        source: 'tool',
        scope: 'local',
        payload: {
          'tool_call_id': 'tc_arg',
          'progress': 0.5,
          'message': 'Running tests...',
        },
      ),
      ZoraEvent(
        eventId: 'e10',
        type: 'tool.completed',
        runId: 'r',
        seq: 10,
        createdAt: 150,
        source: 'tool',
        scope: 'local',
        payload: {
          'tool_call_id': 'tc_arg',
          'duration_ms': 30,
          'result': {'ok': true, 'passed': 12},
        },
      ),
      ZoraEvent(
        eventId: 'e11',
        type: 'state.delta',
        runId: 'r',
        seq: 11,
        createdAt: 160,
        source: 'system',
        scope: 'local',
        payload: {
          'patch': [
            {'op': 'replace', 'path': '/env', 'value': 'staging'},
          ],
        },
      ),
      ZoraEvent(
        eventId: 'e12',
        type: 'run.model_changed',
        runId: 'r',
        seq: 12,
        createdAt: 165,
        source: 'system',
        scope: 'local',
        payload: {
          'model': 'gemini-2.5-pro',
        },
      ),
      ZoraEvent(
        eventId: 'e13',
        type: 'ui.render_requested',
        runId: 'r',
        seq: 13,
        createdAt: 170,
        source: 'agent',
        scope: 'local',
        payload: {
          'component': 'MetricSummaryCard',
          'schema': 'a2ui/v1',
          'props': {'cpu': '32%', 'errors': 0},
        },
      ),
      ZoraEvent(
        eventId: 'e14',
        type: 'ui.validation_failed',
        runId: 'r',
        seq: 14,
        createdAt: 175,
        source: 'system',
        scope: 'local',
        payload: {
          'component': 'UnknownWidget',
          'error': 'Not in allowlist',
        },
      ),
      ZoraEvent(
        eventId: 'e15',
        type: 'run.paused',
        runId: 'r',
        seq: 15,
        createdAt: 180,
        source: 'system',
        scope: 'local',
        payload: {'reason': '等待确认'},
      ),
    ]);

    // While paused (non-terminal), TimelineRunPaused is shown.
    final pausedItems = buildTimelineItems(state);
    expect(pausedItems.whereType<TimelineRunPaused>(), hasLength(1));

    // Once cancelled, paused banner clears and TimelineMetaCancelled appears.
    final cancelledState = reducer.reduceTimeline(
      state,
      ZoraEvent(
        eventId: 'e16',
        type: 'run.cancelled',
        runId: 'r',
        seq: 16,
        createdAt: 190,
        source: 'system',
        scope: 'local',
        payload: {'reason': '用户主动取消'},
      ),
    )!;

    final items = buildTimelineItems(cancelledState);
    final user = items.whereType<TimelineUserMessage>().single;
    expect(user.scope, 'remote');
    expect(user.isRemote, isTrue);
    expect(user.attachments, hasLength(1));
    expect(user.attachments.first.name, 'report.pdf');

    final stepPill = items.whereType<TimelineStepPill>().single;
    expect(stepPill.stepName, 'context_load');
    expect(stepPill.summary, contains('medium'));

    final reasoning = items.whereType<TimelineReasoning>().single;
    expect(reasoning.hasEncrypted, isTrue);

    final alerts = items.whereType<TimelineSecurityAlert>().toList();
    expect(alerts, hasLength(2));
    expect(alerts[0].kind, SecurityAlertKind.injectionHint);
    expect(alerts[1].kind, SecurityAlertKind.policyViolation);

    final proc = items.whereType<TimelineProcess>().single;
    expect(proc.steps.first.argsJson, '{"cmd":"npm test"}');
    expect(proc.steps.first.durationMs, 30);
    expect(proc.steps.first.riskLevel, 'high');

    final delta = items.whereType<TimelineStateDelta>().single;
    expect(delta.entries, hasLength(1));
    expect(delta.entries.first.key, '/env');

    final modelChange = items.whereType<TimelineModelChanged>().single;
    expect(modelChange.modelId, 'gemini-2.5-pro');

    final genUiCards = items.whereType<TimelineGenUiCard>().toList();
    expect(genUiCards, hasLength(2));
    expect(genUiCards[0].validationFailed, isFalse);
    expect(genUiCards[1].validationFailed, isTrue);

    expect(items.whereType<TimelineRunPaused>(), isEmpty);
    expect(items.whereType<TimelineMetaCancelled>(), hasLength(1));
  });

  test('buildTimelineItems preserves structured attachments on message.started', () {
    const reducer = EventReducer();
    var state = const RunTimelineState();
    for (final evt in [
      ZoraEvent(
        eventId: 'e1',
        type: 'run.started',
        runId: 'r_img',
        seq: 1,
        createdAt: 100,
        source: 'system',
        scope: 'local',
        payload: {'status': 'running'},
      ),
      ZoraEvent(
        eventId: 'e2',
        type: 'message.started',
        runId: 'r_img',
        seq: 2,
        createdAt: 101,
        source: 'agent',
        scope: 'local',
        payload: {
          'message_id': 'm_u1',
          'role': 'user',
          'attachments': [
            {
              'kind': 'image',
              'name': 'photo.jpeg',
              'path': '/tmp/photo.jpeg',
              'mime': 'image/jpeg',
              'size': 2048000,
            },
          ],
        },
      ),
      ZoraEvent(
        eventId: 'e3',
        type: 'message.delta',
        runId: 'r_img',
        seq: 3,
        createdAt: 102,
        source: 'agent',
        scope: 'local',
        payload: {'message_id': 'm_u1', 'role': 'user', 'delta': '图片中有什么'},
      ),
    ]) {
      state = reducer.reduceTimeline(state, evt) ?? state;
    }

    final items = buildTimelineItems(state);
    final user = items.whereType<TimelineUserMessage>().single;
    expect(user.text, '图片中有什么');
    expect(user.attachments, hasLength(1));
    expect(user.attachments.first.name, 'photo.jpeg');
    expect(user.attachments.first.path, '/tmp/photo.jpeg');
    expect(user.attachments.first.isImage, isTrue);
    expect(user.attachments.first.sizeLabel, '2.0 MB');
  });
}
