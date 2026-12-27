/// Repeatable CPU benchmark: flutter test --no-pub -r expanded tool/timeline_projection_benchmark_test.dart
/// No widgets or transport. Frame scheduling, layout and device heap are separate measurements.
library;

import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

const _turns = 4;
const _batch = 50;

List<ZoraEvent> _input(int size, int lane) {
  final random = Random(731 + lane);
  final length = size ~/ _turns;
  final result = <ZoraEvent>[];
  for (var turn = 1; turn <= _turns; turn++) {
    final id = '$lane-$turn';
    for (var seq = 1; seq <= length; seq++) {
      final (type, payload) = switch (seq) {
        1 => ('run.started', const <String, dynamic>{}),
        2 => (
          'message.delta',
          {'message_id': 'u$id', 'role': 'user', 'delta': 'prompt $turn'},
        ),
        3 => (
          'tool.requested',
          {'tool_call_id': id, 'tool_name': 'image.generate'},
        ),
        4 || 5 => (
          'tool.args_delta',
          {'tool_call_id': id, 'delta': seq == 4 ? '{"count":' : '1}'},
        ),
        6 => ('approval.requested', {'approval_id': id}),
        7 => ('approval.resolved', {'approval_id': id, 'decision': 'approved'}),
        8 => (
          'tool.completed',
          {
            'tool_call_id': id,
            'result': {'path': '$id.png'},
          },
        ),
        _ when seq == length => ('run.completed', const <String, dynamic>{}),
        _ when seq == length - 1 => (
          'message.completed',
          {'message_id': 'a$id'},
        ),
        _ when seq == length ~/ 5 => (
          'reasoning.message.completed',
          {'message_id': 'r$id'},
        ),
        _ when seq < length ~/ 5 => (
          'reasoning.message.delta',
          {'message_id': 'r$id', 'delta': 'reason '},
        ),
        _ => (
          'message.delta',
          {
            'message_id': 'a$id',
            'role': 'assistant',
            'delta': '- **row** `code` ${random.nextInt(100)}\n',
          },
        ),
      };
      result.add(
        ZoraEvent(
          eventId: '$id-$seq',
          threadId: 'thread-$lane',
          runId: id,
          runSeq: turn,
          type: type,
          seq: seq,
          createdAt: result.length,
          source: 'agent',
          scope: 'local',
          payload: payload,
        ),
      );
    }
  }
  return result;
}

String _digest(List<TimelineItem> items) => sha256
    .convert(
      utf8.encode(
        jsonEncode([
          for (final item in items)
            switch (item) {
              TimelineUserMessage() => [item.stableId, item.text],
              TimelineAssistantMessage() => [
                item.messageId,
                item.text,
                item.streaming,
              ],
              TimelineReasoning() => [
                item.messageId,
                item.text,
                item.streaming,
              ],
              TimelineProcess() => [
                item.turnKey,
                for (final step in item.steps)
                  [step.id, step.status.name, step.imagePath, step.argsJson],
              ],
              TimelineMetaStarted() => ['start', item.createdAt, item.live],
              TimelineMetaCompleted() => [
                'end',
                item.createdAt,
                item.durationMs,
                item.toolCount,
              ],
              _ => throw StateError('Unexpected item ${item.runtimeType}'),
            },
        ]),
      ),
    )
    .toString();

({int micros, String hash}) _run(List<List<ZoraEvent>> streams) {
  final threads = [
    for (final _ in streams) ThreadTimeline(const EventReducer()),
  ];
  final projectors = [for (final _ in streams) TimelineProjector()];
  final states = [for (final _ in streams) const RunTimelineState()];
  final size = streams.first.length;
  final timer = Stopwatch()..start();
  for (var index = 0; index < size; index++) {
    for (var i = 0; i < streams.length; i++) {
      final e = streams[i][index];
      final timeline = threads[i];
      for (final _ in timeline.accept(e)) {}
      final done = e.type == 'run.completed';
      if (done || e.seq % _batch == 0 || e.type.startsWith('approval.')) {
        final state = timeline.stateFor(
          activeRunId: done ? null : e.runId,
          latestRunId: e.runId,
          status: done ? 'completed' : 'running',
        );
        states[i] = state;
        projectors[i].project(state);
      }
    }
  }
  timer.stop();
  final hashes = <String>[];
  for (var i = 0; i < streams.length; i++) {
    final state = states[i];
    expect(state.isTerminal, isTrue);
    expect(state.events.length, size);
    expect(state.pendingApprovals, isEmpty);
    expect(threads[i].cursors.values, everyElement(size ~/ _turns));
    expect(projectors[i].processedEvents, size);
    final items = projectors[i].project(state);
    expect(items.whereType<TimelineMetaCompleted>(), hasLength(_turns));
    final hash = _digest(items);
    expect(hash, _digest(buildTimelineItems(state)));
    hashes.add(hash);
  }
  return (
    micros: timer.elapsedMicroseconds,
    hash: sha256.convert(utf8.encode(hashes.join())).toString(),
  );
}

void main() {
  for (final lanes in [1, 3]) {
    test('mixed projection with $lanes concurrent thread(s)', () {
      int? baseline;
      for (final size in [1000, 5000, 10000, 50000]) {
        final streams = [for (var i = 0; i < lanes; i++) _input(size, i)];
        final warmup = _run(streams);
        final samples = <int>[];
        for (var round = 0; round < 5; round++) {
          final result = _run(streams);
          expect(result.hash, warmup.hash);
          samples.add(result.micros);
        }
        samples.sort();
        final median = samples[2];
        if (size == 10000) baseline = median;
        // No timing assertion: CI contention and JIT compilation vary by host.
        // ignore: avoid_print
        print(
          jsonEncode({
            'events_per_thread': size,
            'threads': lanes,
            'batch': _batch,
            'median_us': median,
            'p95_us': samples.last,
            'hash': warmup.hash,
            if (size == 50000) 'ratio_50k_to_10k': median / baseline!,
          }),
        );
      }
    }, timeout: const Timeout(Duration(minutes: 3)));
  }
}
