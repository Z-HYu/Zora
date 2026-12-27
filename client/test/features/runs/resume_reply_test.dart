import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

void main() {
  const prefix = 'def greet():\n    return ';
  const suffix = '"hello"';
  const start = {'type': 'RUN_STARTED', 'threadId': 't', 'runId': 'r'};
  const reply = {
    'type': 'TEXT_MESSAGE_START',
    'messageId': 'm',
    'role': 'assistant',
  };
  const pause = {
    'type': 'CUSTOM',
    'name': 'run.paused',
    'value': {'status': 'paused'},
  };
  const resume = {
    'type': 'CUSTOM',
    'name': 'run.status_changed',
    'value': {'status': 'running'},
  };
  const frames = [
    start,
    reply,
    {'type': 'TEXT_MESSAGE_CONTENT', 'messageId': 'm', 'delta': prefix},
    pause,
    resume,
    {'type': 'TEXT_MESSAGE_CONTENT', 'messageId': 'm', 'delta': suffix},
    {'type': 'TEXT_MESSAGE_END', 'messageId': 'm'},
    {
      'type': 'RUN_FINISHED',
      'threadId': 't',
      'runId': 'r',
      'outcome': {'type': 'success'},
    },
  ];

  late ThreadTimeline timeline;
  setUp(() => timeline = ThreadTimeline(const EventReducer()));

  void accept(int seq, Map<String, Object> frame, {bool replay = false}) {
    final event = ZoraEvent.fromJson({
      ...frame,
      'timestamp': seq,
      'metadata': {
        'eventId': 'e$seq',
        'seq': seq,
        'runSeq': 1,
        'runId': 'r',
        'threadId': 't',
        'source': 'agent',
        'scope': 'local',
        if (frame['messageId'] == 'm') 'role': 'assistant',
        if (replay) ...{'isReplay': true, 'commandId': 'page'},
      },
    });
    timeline.accept(event).toList();
  }

  test('resume keeps the interrupted reasoning block closed', () {
    var seq = 0;
    void reasoning(String id) {
      accept(++seq, {'type': 'REASONING_START', 'messageId': id});
      accept(++seq, {
        'type': 'REASONING_MESSAGE_START',
        'messageId': id,
        'role': 'reasoning',
      });
      accept(++seq, {
        'type': 'REASONING_MESSAGE_CONTENT',
        'messageId': id,
        'delta': 'Summary $id',
      });
    }

    List<TimelineReasoning> blocks() =>
        buildTimelineItems(timeline.run('r')!)
            .whereType<TimelineReasoning>()
            .toList();

    accept(++seq, start);
    accept(++seq, reply);
    reasoning('before');
    expect(blocks().single.streaming, isTrue);
    // The aborted model request cannot send REASONING_END.
    accept(++seq, pause);
    expect(blocks().single.streaming, isFalse);
    accept(++seq, resume);
    expect(blocks().single.streaming, isFalse);
    reasoning('after');
    final resumed = blocks();
    expect(resumed.map((block) => block.text), [
      'Summary before',
      'Summary after',
    ]);
    expect(resumed.map((block) => block.streaming), [false, true]);
    expect(resumed.first.durationMs, 3);
  });

  for (final reconnect in [false, true]) {
    test('resume appends to one AG-UI reply, reconnect=$reconnect', () {
      void receive(int seq, {bool replay = false}) =>
          accept(seq, frames[seq - 1], replay: replay);

      void history(String text, {required bool complete}) {
        timeline.addPage(
          't',
          {
            'messages': [
              {
                'id': 'm',
                'role': 'assistant',
                'thread_id': 't',
                'run_id': 'r',
                'run_seq': 1,
                'created_at': 2,
                'last_seq': complete ? 7 : 3,
                if (complete)
                  'terminal': {'status': 'completed', 'created_at': 8},
                'content_json': [
                  {'id': 'm', 'role': 'assistant', 'content': text},
                ],
              },
            ],
          },
          refresh: true,
          replaceThrough: complete ? 1 : 0,
        );
      }

      void check(String text, String status) {
        final run = timeline.run('r')!;
        expect(run.runStatus, status);
        final state = timeline.stateFor(
          activeRunId: run.activeRunId,
          latestRunId: 'r',
          status: run.runStatus,
        );
        final items = buildTimelineItems(state);
        final reply = items.whereType<TimelineAssistantMessage>().single;
        expect(reply.messageId, 'm');
        expect(reply.text, text);
        expect(reply.streaming, status == 'running');
        expect(
          items.whereType<TimelineRunPaused>().length,
          status == 'paused' ? 1 : 0,
        );
        expect(
          items.whereType<TimelineMetaCompleted>().length,
          status == 'completed' ? 1 : 0,
        );
      }

      for (var seq = 1; seq <= 4; seq++) {
        receive(seq);
      }
      check(prefix, 'paused');
      if (reconnect) {
        history(prefix, complete: false);
        // A live suffix can arrive before replay fills the resume event.
        receive(6);
        check(prefix, 'paused');
      }
      receive(5, replay: reconnect);
      receive(6, replay: reconnect);
      check(prefix + suffix, 'running');
      receive(7);
      receive(8);
      check(prefix + suffix, 'completed');
      final events = timeline.run('r')!.events;
      expect(events.where((e) => e.type == 'message.started'), hasLength(1));
      expect(events.where((e) => e.type == 'message.completed'), hasLength(1));
      if (reconnect) {
        history(prefix + suffix, complete: true);
        check(prefix + suffix, 'completed');
        expect(timeline.nextSeq('r'), 9);
      }
    });
  }
}
