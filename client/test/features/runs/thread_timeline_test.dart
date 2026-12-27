import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';

ZoraEvent _event(
  int seq, {
  String? id,
  String run = 'a',
  bool replay = false,
}) => ZoraEvent(
  eventId: id ?? '$run-$seq',
  runId: run,
  runSeq: run == 'a' ? 1 : 2,
  threadId: 'thread',
  type: 'message.delta',
  seq: seq,
  createdAt: seq,
  source: 'agent',
  scope: 'local',
  payload: <String, dynamic>{'message_id': run, 'delta': '$seq'},
  isReplay: replay,
);

void main() {
  late ThreadTimeline timeline;
  setUp(() => timeline = ThreadTimeline(const EventReducer()));

  List<int> receive(ZoraEvent event) =>
      timeline.accept(event).map((e) => e.seq).toList();

  test(
    'saved AG-UI messages preserve whitespace and do not advance replay',
    () {
      receive(_event(1));
      timeline.addPage('thread', {
        'messages': [
          {
            'thread_id': 'thread',
            'run_id': 'a',
            'id': 'a',
            'run_seq': 1,
            'role': 'assistant',
            'created_at': 9,
            'last_seq': 7,
            'content_json': [
              {'id': 'a', 'role': 'assistant', 'content': 'first\n  second '},
              {'id': 'thought', 'role': 'reasoning', 'content': 'analysis'},
            ],
          },
        ],
      });
      final merged = timeline.stateFor(
        activeRunId: null,
        latestRunId: 'a',
        status: 'completed',
      );
      expect(merged.messages, {'a': 'first\n  second '});
      expect(timeline.nextSeq('a'), 2);
      final saved = merged.events.singleWhere(
        (e) => e.type == 'message.completed',
      );
      expect(saved.payload['parts'], hasLength(1));
      expect(() => saved.payload['parts'].clear(), throwsUnsupportedError);
    },
  );

  test(
    'active history yields to the complete replay prefix, then live tokens',
    () {
      receive(_event(1));
      timeline.addPage('thread', {
        'messages': [
          {
            'thread_id': 'thread',
            'run_id': 'a',
            'id': 'a',
            'run_seq': 1,
            'role': 'assistant',
            'created_at': 1,
            'last_seq': 3,
            'content_json': [
              {'id': 'a', 'role': 'assistant', 'content': '123'},
            ],
          },
        ],
      });
      String? visible() => timeline
          .stateFor(activeRunId: 'a', latestRunId: 'a', status: 'running')
          .messages['a'];
      expect(visible(), '123');
      expect(receive(_event(4)), isEmpty);
      expect(receive(_event(2, replay: true)), [2]);
      expect(visible(), '123');
      expect(receive(_event(3, replay: true)), [3, 4]);
      expect(visible(), '1234');
      expect(receive(_event(3, replay: true)), isEmpty);
      expect(visible(), '1234');
    },
  );

  test('only contiguous live and replay events advance each run', () {
    expect(receive(_event(1)), [1]);
    expect(receive(_event(2)), [2]);
    expect(receive(_event(4)), isEmpty);
    expect(receive(_event(4, replay: true)), isEmpty);
    expect(receive(_event(1, run: 'b')), [1]);
    expect(timeline.hasGap('a'), isTrue);
    expect(receive(_event(3, replay: true)), [3, 4]);
    expect(receive(_event(4)), isEmpty);
    expect(timeline.hasGap('a'), isFalse);
    expect(timeline.nextSeq('a'), 5);
    expect(timeline.nextSeq('b'), 2);
    expect(timeline.run('a')!.messages, {'a': '1234'});
    expect(timeline.run('b')!.messages, {'b': '1'});
  });

  test('conflicting buffered identities never enter the confirmed prefix', () {
    receive(_event(1));
    receive(_event(3));
    receive(_event(3, id: 'unexpected'));
    expect(receive(_event(2)), isEmpty);
    expect(timeline.nextSeq('a'), 2);
    expect(timeline.run('a')!.messages, {'a': '1'});
  });

  for (final buffered in [false, true]) {
    final origin = buffered ? 'buffered' : 'committed';
    test('same sequence with a different ID conflicts with $origin data', () {
      final position = buffered ? 3 : 1;
      receive(_event(1));
      if (buffered) receive(_event(position));
      receive(_event(position, id: 'other', replay: true));
      expect(timeline.syncError('a'), 'SEQUENCE_CONFLICT');
      expect(receive(_event(2)), isEmpty);
      expect(receive(_event(1, run: 'b')), [1]);
      timeline.resetSyncError('a');
      expect(timeline.syncError('a'), isNull);
      expect(timeline.hasGap('a'), isFalse);
      expect(timeline.nextSeq('a'), 2);
      expect(receive(_event(2, replay: true)), [2]);
      expect(timeline.run('a')!.messages, {'a': '12'});
    });

    test('same event ID at another sequence conflicts with $origin data', () {
      final position = buffered ? 3 : 1;
      receive(_event(position));
      receive(_event(2, id: 'a-$position'));
      expect(timeline.syncError('a'), 'EVENT_ID_CONFLICT');
      expect(timeline.nextSeq('a'), buffered ? 1 : 2);
    });
  }

  test(
    'bounded pending events permit duplicates and immediate gap closure',
    () {
      timeline = ThreadTimeline(const EventReducer(), maxBufferedEvents: 2);
      receive(_event(3));
      receive(_event(4));
      receive(_event(4, replay: true));
      expect(receive(_event(1)), [1]);
      expect(receive(_event(2)), [2, 3, 4]);
      expect(timeline.syncError('a'), isNull);
      receive(_event(6));
      receive(_event(7));
      receive(_event(8));
      expect(timeline.syncError('a'), 'BUFFER_OVERFLOW');
      expect(receive(_event(5)), isEmpty);
      timeline.resetSyncError('a');
      expect(receive(_event(5)), [5]);
      expect(timeline.nextSeq('a'), 6);
    },
  );

  test('cursor snapshots include runs with gaps but exclude local events', () {
    receive(_event(0));
    expect(timeline.cursors, isEmpty);
    receive(_event(40));
    receive(_event(1, run: 'b'));
    final cursors = timeline.cursors;
    expect(() => cursors['a'] = 3, throwsUnsupportedError);
    for (var seq = 1; seq < 40; seq++) {
      receive(_event(seq, replay: true));
    }
    expect(cursors, {'a': 0, 'b': 1});
    expect(timeline.cursors, {'a': 40, 'b': 1});
    expect(timeline.run('a')!.events, hasLength(40));
  });

  test('buffered and saved events retain detached JSON snapshots', () {
    final delayed = _event(2);
    delayed.payload['parts'] = [
      {'text': 'original'},
    ];
    receive(delayed);
    delayed.payload['parts'][0]['text'] = 'replacement';
    receive(_event(1));
    final live = timeline.run('a')!.events.last;
    expect(live.payload['parts'][0]['text'], 'original');
    expect(
      () => live.payload['parts'][0]['text'] = 'x',
      throwsUnsupportedError,
    );
    expect(() => live.payload['parts'].clear(), throwsUnsupportedError);

    timeline.addPage('thread', {
      'messages': [
        {
          'thread_id': 'thread',
          'run_id': 'history',
          'id': 'saved',
          'run_seq': 3,
          'role': 'assistant',
          'content_json': [
            {'id': 'saved', 'role': 'assistant', 'content': 'example'},
            {'id': 'thought', 'role': 'reasoning', 'content': 'saved'},
          ],
          'created_at': 1,
        },
      ],
    });
    final merged = timeline.stateFor(
      activeRunId: 'b',
      latestRunId: 'b',
      status: 'running',
    );
    final saved = merged.events.singleWhere(
      (e) => e.runId == 'history' && e.type == 'message.completed',
    );
    expect(() => saved.payload['parts'].clear(), throwsUnsupportedError);
  });

  test('published run and merged timeline collections are read-only', () {
    receive(_event(1));
    final first = timeline.run('a')!;
    receive(_event(2));
    expect(first.events, hasLength(1));
    expect(first.messages, {'a': '1'});
    receive(_event(1, run: 'b'));
    final combined = timeline.stateFor(
      activeRunId: 'b',
      latestRunId: 'b',
      status: 'running',
    );
    for (final state in [first, combined]) {
      expect(() => state.events.add(_event(8)), throwsUnsupportedError);
      expect(() => state.messages['m'] = 'x', throwsUnsupportedError);
      expect(() => state.reasoning['m'] = 'x', throwsUnsupportedError);
      expect(() => state.toolArgs['t'] = 'x', throwsUnsupportedError);
      expect(
        () => state.pendingApprovals['a'] = _event(8),
        throwsUnsupportedError,
      );
      expect(() => state.seenEventIds.add('x'), throwsUnsupportedError);
    }
  });
}
