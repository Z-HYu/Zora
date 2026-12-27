import 'package:a2ui_core/a2ui_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/features/runs/widgets/trace_builder.dart';

ZoraEvent _event(int seq, String type, Map payload, {int run = 1}) => ZoraEvent(
  eventId: '$run-$seq',
  runId: 'r$run',
  threadId: 't',
  runSeq: run,
  seq: seq,
  type: type,
  createdAt: seq,
  source: 'agent',
  scope: 'local',
  payload: payload,
);

List<Object> _visible(List<TimelineItem> items) => [
  for (final item in items)
    switch (item) {
      TimelineAssistantMessage() => (item.messageId, item.text, item.streaming),
      TimelineReasoning() => (
        item.messageId,
        item.text,
        item.streaming,
        item.durationMs,
      ),
      TimelineStepPill() => (item.eventId, item.summary),
      TimelineUserMessage() => (
        item.stableId,
        item.text,
        item.attachments.length,
      ),
      TimelineProcess() => [
        item.turnKey,
        item.isRunning,
        item.forceExpand,
        for (final step in item.steps)
          (step.id, step.status, step.title, step.argsJson, step.imagePath),
      ],
      TimelineMetaCompleted() => (
        item.createdAt,
        item.toolCount,
        item.durationMs,
      ),
      TimelineMetaStarted() => (item.createdAt, item.live),
      TimelineGenUiCard() => item.props,
      _ => item.runtimeType,
    },
];

void main() {
  const reducer = EventReducer();
  late ThreadTimeline thread;
  late TimelineProjector projector;

  setUp(() {
    thread = ThreadTimeline(reducer);
    projector = TimelineProjector();
  });

  void accept(ZoraEvent event) => thread.accept(event).toList();

  test(
    'batched prefixes agree with single-event reduction and fresh projection',
    () {
      final events = [
        _event(1, 'run.started', {}),
        _event(2, 'message.delta', {
          'message_id': 'u',
          'role': 'user',
          'delta': 'hello',
          'attachments': [
            {'name': 'a.png'},
          ],
        }),
        _event(3, 'step.finished', {'step_name': 'route', 'thinking': 'off'}),
        _event(4, 'reasoning.message.delta', {
          'message_id': 'reason',
          'delta': 'checking',
        }),
        _event(5, 'message.delta', {'message_id': 'm', 'delta': 'first '}),
        _event(6, 'run.paused', {}),
        _event(7, 'run.resumed', {}),
        _event(8, 'message.delta', {'message_id': 'm', 'delta': 'second'}),
        _event(9, 'tool.requested', {
          'tool_call_id': 'tool',
          'tool_name': 'image.generate',
        }),
        _event(10, 'tool.args_delta', {
          'tool_call_id': 'tool',
          'delta': '{"n":',
        }),
        _event(11, 'tool.args_delta', {'tool_call_id': 'tool', 'delta': '2}'}),
        _event(12, 'approval.requested', {'approval_id': 'ok'}),
        _event(13, 'approval.resolved', {
          'approval_id': 'ok',
          'decision': 'approved',
        }),
        _event(14, 'tool.completed', {
          'tool_call_id': 'tool',
          'result': {'path': 'result.png'},
        }),
        _event(15, 'message.completed', {'message_id': 'm'}),
        _event(16, 'run.completed', {}),
      ];
      var reference = const RunTimelineState();
      for (final event in events) {
        accept(event);
        accept(event);
        reference = reducer.reduceTimeline(reference, event)!;
        if (event.seq == 7 || event.seq == 10) continue;
        final snapshot = thread.run('r1')!;
        expect(
          snapshot.events.map((e) => e.eventId),
          reference.events.map((e) => e.eventId),
        );
        expect(snapshot.messages, reference.messages);
        expect(snapshot.reasoning, reference.reasoning);
        expect(snapshot.toolArgs, reference.toolArgs);
        expect(snapshot.pendingApprovals.keys, reference.pendingApprovals.keys);
        expect(snapshot.seenEventIds, reference.seenEventIds);
        expect(snapshot.runStatus, reference.runStatus);
        final items = projector.project(snapshot);
        expect(
          _visible(items),
          _visible(buildTimelineItems(reference)),
          reason: event.eventId,
        );
        expect(projector.project(snapshot), same(items));
      }
      expect(projector.processedEvents, events.length);
    },
  );

  test(
    'long prefixes freeze ID, event and text views without touching other maps',
    () {
      accept(_event(1, 'message.delta', {'message_id': 'm', 'delta': 'x'}));
      final old = thread.run('r1')!;
      final items = projector.project(old);
      for (var seq = 2; seq <= 10000; seq++) {
        accept(_event(seq, 'message.delta', {'message_id': 'm', 'delta': 'x'}));
        if (seq % 50 == 0) projector.project(thread.run('r1')!);
      }
      final next = thread.run('r1')!;
      expect(projector.processedEvents, 10000);
      expect(next.messages['m'], 'x' * 10000);
      expect(next.reasoning, same(old.reasoning));
      expect(next.toolArgs, same(old.toolArgs));
      expect(next.pendingApprovals, same(old.pendingApprovals));
      expect(next.seenEventIds, hasLength(10000));
      expect(next.seenEventIds.contains('1-10000'), isTrue);
      expect(old.events.single.seq, 1);
      expect(() => old.events[1], throwsRangeError);
      expect(old.seenEventIds, {'1-1'});
      expect(old.seenEventIds.contains('1-2'), isFalse);
      expect(old.messages, {'m': 'x'});
      expect((items.single as TimelineAssistantMessage).text, 'x');
      expect(() => items.clear(), throwsUnsupportedError);
    },
  );

  test('completed turns survive live updates and are invalidated by a saved window', () {
    accept(_event(1, 'message.delta', {'message_id': 'first', 'delta': 'old'}));
    accept(_event(2, 'run.completed', {}));
    final old = thread.run('r1')!;
    final first = projector.project(old);
    RunTimelineState state() => thread.stateFor(
      activeRunId: 'r2',
      latestRunId: 'r2',
      status: 'running',
    );
    for (var seq = 1; seq <= 3; seq++) {
      accept(
        _event(seq, 'message.delta', {
          'message_id': 'second',
          'delta': '$seq',
        }, run: 2),
      );
      expect(projector.project(state()).first, same(first.first));
    }
    final before = state();
    expect(projector.processedEvents, 5);
    expect(before.seenEventIds, {'1-1', '1-2', '2-1', '2-2', '2-3'});
    thread.addPage('t', {
      'messages': [
        {
          'id': 'first',
          'role': 'assistant',
          'thread_id': 't',
          'run_id': 'r1',
          'run_seq': 1,
          'created_at': 1,
          'content_json': [
            {'id': 'first', 'role': 'assistant', 'content': 'saved'},
          ],
        },
      ],
    }, replaceThrough: 1);
    final updated = projector.project(state());
    expect(updated.whereType<TimelineAssistantMessage>().map((m) => m.text), [
      'saved',
      '123',
    ]);
    expect(projector.processedEvents, 6);
    expect(before.events, hasLength(5));
    expect(before.messages, {'first': 'old', 'second': '123'});
    expect(thread.nextSeq('r1'), 3);
    projector.clear();
    expect(
      _visible(projector.project(before)),
      _visible(buildTimelineItems(before)),
    );
  });

  test(
    'a partial replay extends its stable saved window without rescanning it',
    () {
      accept(_event(1, 'run.started', {}));
      thread.addPage('t', {
        'messages': [
          {
            'id': 'a',
            'role': 'assistant',
            'thread_id': 't',
            'run_id': 'r1',
            'run_seq': 1,
            'created_at': 1,
            'last_seq': 1001,
            'content_json': [
              {'id': 'a', 'role': 'assistant', 'content': 'saved reply'},
            ],
          },
        ],
      });
      List<TimelineItem> project() => projector.project(
        thread.stateFor(
          activeRunId: 'r1',
          latestRunId: 'r1',
          status: 'running',
        ),
      );
      for (var seq = 2; seq <= 1000; seq++) {
        accept(_event(seq, 'message.delta', {'message_id': 'a', 'delta': 'x'}));
        if (seq % 25 == 0) {
          expect(
            project().whereType<TimelineAssistantMessage>().single.text,
            'saved reply',
          );
        }
      }
      expect(projector.processedEvents, 1001);
      accept(_event(1001, 'message.completed', {'message_id': 'a'}));
      expect(
        project().whereType<TimelineAssistantMessage>().single.text,
        'x' * 999,
      );
    },
  );

  test('mixed saved parts do not reindex a growing replay on each frame', () {
    final trace = RunTraceProjector();
    accept(_event(1, 'run.started', {}));
    accept(
      _event(2, 'message.started', {'message_id': 'a', 'role': 'assistant'}),
    );
    accept(_event(3, 'reasoning.message.started', {'message_id': 'reason'}));
    thread.addPage('t', {
      'messages': [
        {
          'id': 'a',
          'role': 'assistant',
          'thread_id': 't',
          'run_id': 'r1',
          'run_seq': 1,
          'created_at': 4,
          'last_seq': 1001,
          'content_json': [
            {
              'id': 'a',
              'role': 'assistant',
              'content': 'saved reply',
              'toolCalls': [
                {
                  'id': 'call',
                  'function': {'name': 'write', 'arguments': '{}'},
                },
              ],
            },
            {'id': 'reason', 'role': 'reasoning', 'content': 'saved analysis'},
            {
              'id': 'card',
              'role': 'activity',
              'activityType': 'a2ui-surface',
              'content': {
                'a2ui_operations': [
                  {
                    'version': '1.0',
                    'createSurface': {
                      'surfaceId': 'card',
                      'catalogId': BasicCatalog.v1_0Id,
                      'components': [],
                      'dataModel': {
                        'tool': {'name': 'write', 'status': 'done'},
                      },
                    },
                  },
                ],
              },
            },
          ],
        },
      ],
    });
    RunTimelineState current() => thread.stateFor(
      activeRunId: 'r1',
      latestRunId: 'r1',
      status: 'running',
    );
    final initial = current();
    final traceRoot = trace.project(initial).spans.single;
    final initialItems = projector.project(initial);
    bool reusedTrace = true;
    for (var seq = 4; seq <= 1000; seq++) {
      final reasoning = seq <= 500;
      accept(
        _event(seq, reasoning ? 'reasoning.message.delta' : 'message.delta', {
          'message_id': reasoning ? 'reason' : 'a',
          'delta': 'x',
        }),
      );
      if (seq % 25 != 0) continue;
      final state = current();
      final items = projector.project(state);
      expect(_visible(items), _visible(buildTimelineItems(state)));
      expect(
        items.whereType<TimelineAssistantMessage>().single.text,
        'saved reply',
      );
      expect(
        items.whereType<TimelineReasoning>().single.text,
        'saved analysis',
      );
      expect(
        items.whereType<TimelineProcess>().single.steps.single.argsJson,
        '{}',
      );
      expect(
        items.whereType<TimelineGenUiCard>().single.validationFailed,
        isFalse,
      );
      final summary = trace.project(state);
      reusedTrace &= identical(summary.spans.single, traceRoot);
      expect(summary.eventCount, state.events.length);
      expect(state.events.last.type, 'activity.snapshot');
    }
    expect(projector.processedEvents, 1004);
    expect(reusedTrace, isTrue);
    expect(initial.events, hasLength(7));
    expect(_visible(initialItems), _visible(buildTimelineItems(initial)));
    accept(_event(1001, 'message.completed', {'message_id': 'a'}));
    final received = current();
    final complete = projector.project(received);
    expect(_visible(complete), _visible(buildTimelineItems(received)));
    expect(
      complete.whereType<TimelineAssistantMessage>().single.text,
      'x' * 500,
    );
    expect(complete.whereType<TimelineGenUiCard>(), isEmpty);
    expect(trace.project(received).eventCount, 1001);
  });

  test(
    'moving controls to the next run closes an earlier waiting approval',
    () {
      accept(_event(1, 'approval.requested', {'approval_id': 'p'}));
      final earlier = thread.run('r1')!;
      final first = projector
          .project(earlier)
          .whereType<TimelineProcess>()
          .single;
      expect(first.steps.single.status, ProcessStepStatus.waiting);
      accept(_event(1, 'run.started', {}, run: 2));
      final state = thread.stateFor(
        activeRunId: 'r2',
        latestRunId: 'r2',
        status: 'running',
      );
      expect(
        _visible(projector.project(state)),
        _visible(buildTimelineItems(state)),
      );
      expect(first.steps.single.status, ProcessStepStatus.waiting);
    },
  );

  test('activity patches apply in order and leave earlier cards unchanged', () {
    const activity = {'activity_type': 'a2ui-surface', 'message_id': 'surface'};
    accept(
      _event(1, 'activity.snapshot', {
        ...activity,
        'content': {
          'a2ui_operations': [
            {
              'version': '1.0',
              'createSurface': {
                'surfaceId': 'surface',
                'catalogId': BasicCatalog.v1_0Id,
                'components': [],
                'dataModel': {
                  'tool': {'status': 'new', 'name': 'write'},
                },
              },
            },
          ],
        },
      }),
    );
    TimelineGenUiCard card() =>
        projector.project(thread.run('r1')!).single as TimelineGenUiCard;
    Map model(TimelineGenUiCard card) =>
        card.props['a2ui_operations'][0]['createSurface']['dataModel']['tool']
            as Map;
    final first = card();
    for (final (seq, key, value) in [
      (2, 'status', 'running'),
      (3, 'name', 'shell'),
      (4, 'invalid', 'ignored'),
    ]) {
      accept(
        _event(seq, 'activity.delta', {
          ...activity,
          'patch': [
            {
              'op': 'replace',
              'path': '/a2ui_operations/0/createSurface/dataModel/tool/$key',
              'value': value,
            },
          ],
        }),
      );
    }
    expect(model(card()), {'name': 'shell', 'status': 'running'});
    expect(model(first), {'name': 'write', 'status': 'new'});
    expect(() => model(first)['name'] = 'bad', throwsUnsupportedError);
    expect(projector.processedEvents, 4);
  });

  test('cache costs count waiting events once and drop unverified buffers on reset', () {
    final late = _event(2, 'message.delta', {
      'message_id': 'm',
      'delta': 'x' * 1000,
    });
    accept(late);
    final bytes = thread.estimatedBytes;
    expect(bytes, greaterThanOrEqualTo(1000));
    accept(late);
    expect(thread.eventCount, 1);
    expect(thread.estimatedBytes, bytes);
    accept(_event(1, 'run.started', {}));
    expect(thread.eventCount, 2);
    final prefixBytes = thread.estimatedBytes;
    accept(_event(4, 'run.completed', {}));
    expect(thread.estimatedBytes, greaterThan(prefixBytes));
    accept(_event(5, 'run.completed', {}));
    accept(_event(6, 'run.completed', {}));
    accept(
      ZoraEvent(
        eventId: '1-4',
        runId: 'r1',
        runSeq: 1,
        seq: 7,
        type: 'run.completed',
        createdAt: 7,
        source: 'agent',
        scope: 'local',
        payload: {},
      ),
    );
    thread.resetSyncError('r1');
    expect(thread.estimatedBytes, prefixBytes);
    expect(thread.eventCount, 2);
  });
}
