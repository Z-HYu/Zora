import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

void main() {
  late ThreadTimeline timeline;
  setUp(() => timeline = ThreadTimeline(const EventReducer()));

  void receive(
    int seq,
    String type,
    Map<String, Object> payload, {
    bool replay = false,
  }) {
    final event = ZoraEvent.fromJson({
      'event_id': 'e$seq',
      'type': type,
      'seq': seq,
      'run_seq': 1,
      'run_id': 'r',
      'thread_id': 't',
      'source': 'agent',
      'scope': 'local',
      'created_at': seq,
      'payload': payload,
      if (replay) ...{'is_replay': true, 'command_id': 'page'},
    });
    timeline.accept(event).toList();
  }

  const reply = {'message_id': 'm', 'role': 'assistant'};
  const running = {'status': 'running'};
  const paused = {'status': 'paused'};

  test('resume keeps the interrupted reasoning block closed', () {
    var seq = 0;
    void reasoning(String id) {
      final message = {'message_id': id, 'role': 'reasoning'};
      receive(++seq, 'reasoning.started', message);
      receive(++seq, 'reasoning.message.started', message);
      receive(++seq, 'reasoning.message.delta', {
        ...message,
        'delta': 'Summary $id',
      });
    }

    List<TimelineReasoning> blocks() =>
        buildTimelineItems(timeline.run('r')!)
            .whereType<TimelineReasoning>()
            .toList();

    receive(++seq, 'run.started', running);
    receive(++seq, 'message.started', reply);
    reasoning('before');
    expect(blocks().single.streaming, isTrue);
    // A paused request can end without a reasoning.completed event.
    receive(++seq, 'run.paused', paused);
    expect(blocks().single.streaming, isFalse);
    receive(++seq, 'run.status_changed', running);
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
    test('resume appends to one reply, reconnect=$reconnect', () {
      const prefix = 'def greet():\n    return ';
      const suffix = '"hello"';
      const tail = {...reply, 'delta': suffix};

      void check(String text, String status) {
        final run = timeline.run('r')!;
        expect(run.runStatus, status);
        final state = timeline.stateFor(
          activeRunId: run.activeRunId,
          latestRunId: 'r',
          status: run.runStatus,
        );
        final items = buildTimelineItems(state);
        final bubble = items.whereType<TimelineAssistantMessage>().single;
        expect(bubble.messageId, 'm');
        expect(bubble.text, text);
        expect(bubble.streaming, status == 'running');
        expect(
          items.whereType<TimelineRunPaused>().length,
          status == 'paused' ? 1 : 0,
        );
      }

      receive(1, 'run.started', running);
      receive(2, 'message.started', reply);
      receive(3, 'message.delta', {...reply, 'delta': prefix});
      receive(4, 'run.paused', paused);
      check(prefix, 'paused');
      if (reconnect) {
        // A live suffix can arrive before replay fills the resume event.
        receive(6, 'message.delta', tail);
        check(prefix, 'paused');
      }
      receive(5, 'run.status_changed', running, replay: reconnect);
      receive(6, 'message.delta', tail, replay: reconnect);
      check(prefix + suffix, 'running');
      receive(7, 'message.completed', reply);
      receive(8, 'run.completed', {'status': 'completed'});
      check(prefix + suffix, 'completed');
      final events = timeline.run('r')!.events;
      expect(events.where((e) => e.type == 'message.started'), hasLength(1));
      expect(events.where((e) => e.type == 'message.completed'), hasLength(1));
      if (reconnect) {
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
                'content_json': jsonEncode({'text': prefix + suffix}),
              },
            ],
          },
          refresh: true,
          replaceThrough: 1,
        );
        check(prefix + suffix, 'completed');
        expect(timeline.nextSeq('r'), 9);
      }
    });
  }
}
