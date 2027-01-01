import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/event_reducer.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/thread_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/features/runs/widgets/trace_builder.dart';

const _first = (id: 'a', name: 'file_read', args: '{"path":"A.md"}');
const _second = (id: 'b', name: 'file_read', args: '{"path":"B.md"}');
const _shell = (id: 'c', name: 'shell_run', args: '{"command":"pwd"}');
const _calls = [_first, _second, _shell];

// 两个读取并行执行，第二个先失败，随后单独审批第三项。
const _results = [
  (call: _second, status: 'failed', value: '未找到 B.md'),
  (call: _first, status: 'completed', value: 'A 的内容'),
  (call: _shell, status: 'denied', value: '用户拒绝'),
];

List<ZoraEvent> _journal({bool replay = false}) {
  final journal = <ZoraEvent>[];
  void emit(
    String type,
    Map<String, dynamic> body, [
    Map<String, dynamic>? metadata,
  ]) {
    final seq = journal.length + 1;
    journal.add(
      ZoraEvent.fromJson({
        'type': type,
        'timestamp': seq,
        ...body,
        'metadata': {
          'runId': 'r',
          'threadId': 't',
          'runSeq': 1,
          'seq': seq,
          'eventId': 'e$seq',
          'source': 'agent',
          'scope': 'local',
          'isReplay': replay,
          ...?metadata,
        },
      }),
    );
  }

  void request(int index) {
    final call = _calls[index];
    emit(
      'TOOL_CALL_START',
      {
        'parentMessageId': 'assistant',
        'toolCallId': call.id,
        'toolCallName': call.name,
      },
      {'requiresApproval': call == _shell, 'preview': jsonDecode(call.args)},
    );
    emit('TOOL_CALL_ARGS', {'toolCallId': call.id, 'delta': call.args});
    emit('TOOL_CALL_END', {'toolCallId': call.id});
  }

  void result(int index) {
    final entry = _results[index];
    emit(
      'TOOL_CALL_RESULT',
      {
        'messageId': 'result-${entry.call.id}',
        'role': 'tool',
        'toolCallId': entry.call.id,
        'content': jsonEncode(entry.value),
      },
      {
        'toolStatus': entry.status,
        'toolName': entry.call.name,
        if (entry.status == 'denied') 'reason': entry.value,
      },
    );
  }

  emit('RUN_STARTED', {'runId': 'r', 'threadId': 't'});
  emit('TEXT_MESSAGE_START', {'messageId': 'assistant', 'role': 'assistant'});
  emit('TEXT_MESSAGE_CONTENT', {'messageId': 'assistant', 'delta': '检查文件'});
  emit('TEXT_MESSAGE_END', {'messageId': 'assistant'}, {'role': 'assistant'});
  request(0);
  request(1);
  for (final call in [_first, _second]) {
    emit('CUSTOM', {
      'name': 'tool.started',
      'value': {'tool_call_id': call.id, 'tool_name': call.name},
    });
  }
  result(0);
  result(1);
  request(2);
  emit('CUSTOM', {
    'name': 'run.status_changed',
    'value': {'status': 'waiting_for_approval'},
  });
  const approval = {'approval_id': 'approval-c', 'tool_call_id': 'c'};
  emit('CUSTOM', {
    'name': 'approval.requested',
    'value': {...approval, 'details': jsonDecode(_shell.args)},
  });
  emit('CUSTOM', {
    'name': 'approval.resolved',
    'value': {...approval, 'decision': 'denied'},
  });
  result(2);
  emit('RUN_FINISHED', {
    'runId': 'r',
    'threadId': 't',
    'outcome': {'type': 'success'},
  });
  return journal;
}

Map<String, dynamic> _page(List<ZoraEvent> events) {
  final lastArgs = events.lastWhere(
    (e) => e.type == 'tool.arguments_completed',
  );
  final outputs = events.where(
    (e) => e.type.startsWith('tool.') && e.payload['result'] != null,
  );
  Map<String, dynamic> row(
    String id,
    String role,
    int seq,
    Map<String, dynamic> data,
  ) => {
    'thread_id': 't',
    'run_id': 'r',
    'run_seq': 1,
    'id': id,
    'role': role,
    'created_at': seq,
    'last_seq': seq,
    'content_json': [
      {'id': id, 'role': role, ...data},
    ],
    if (events.last.type == 'run.completed')
      'terminal': {'status': 'completed'},
  };
  return {
    'messages': [
      row('assistant', 'assistant', lastArgs.seq, {
        'content': '检查文件',
        'toolCalls': [
          for (final call in _calls)
            {
              'id': call.id,
              'type': 'function',
              'function': {'name': call.name, 'arguments': call.args},
            },
        ],
      }),
      for (final e in outputs)
        row(e.payload['message_id'], 'tool', e.seq, {
          'toolCallId': e.payload['tool_call_id'],
          'content': e.payload['result'],
          'metadata': {
            'tool_name': e.payload['tool_name'],
            'tool_status': e.type.split('.').last,
            'result': e.payload['result'],
            'reason': ?e.payload['reason'],
          },
        }),
    ],
  };
}

List<ProcessStep> _steps(RunTimelineState state) =>
    buildTimelineItems(state).whereType<TimelineProcess>().single.steps;

void main() {
  const reducer = EventReducer();
  final journal = _journal();

  test('同一助手回复中同名工具乱序结束，实时与回放按调用 ID 匹配结果和审批', () {
    for (final events in [journal, _journal(replay: true)]) {
      final thread = ThreadTimeline(reducer);
      for (final event in events) {
        expect(thread.accept(event).single.type, event.type);
        expect(thread.accept(event), isEmpty);
        if (event.type == 'tool.requested') {
          expect(event.payload['message_id'], 'assistant');
        }
        if (event.type == 'approval.requested') {
          final pending = thread.run('r')!;
          expect(pending.pendingApprovals.keys, ['approval-c']);
          expect(
            pending.pendingApprovals.values.single.payload['tool_call_id'],
            _shell.id,
          );
          expect(_steps(pending).last.status, ProcessStepStatus.waiting);
        }
      }
      final state = thread.run('r')!;
      expect(state.pendingApprovals, isEmpty);
      final steps = _steps(state);
      expect(steps.last.approvalId, 'approval-c');
      expect(steps.last.approvalCommand, 'pwd');
      expect(steps.last.status, ProcessStepStatus.denied);
      final tools = steps.where((s) => s.kind == ProcessStepKind.tool);
      expect(tools.map((s) => (s.id, s.toolName, s.status, s.resultPreview)), [
        ('a', 'file_read', ProcessStepStatus.done, 'A 的内容'),
        ('b', 'file_read', ProcessStepStatus.failed, '未找到 B.md'),
        ('c', 'shell_run', ProcessStepStatus.denied, '用户拒绝'),
      ]);
      expect(tools.map((s) => s.argsJson), _calls.map((c) => c.args));
      expect(buildRunTrace(state).toolCalls, 3);
    }
  });

  test('历史消息与实时记录中的工具顺序、参数、状态和结果一致', () {
    final live = ThreadTimeline(reducer);
    for (final event in journal) {
      live.accept(event).toList();
    }
    final saved = ThreadTimeline(reducer)..addPage('t', _page(journal));
    final history = saved.stateFor(
      activeRunId: null,
      latestRunId: 'r',
      status: 'completed',
    );
    final current = live.run('r')!;
    expect(history.messages, current.messages);
    expect(history.toolArgs, current.toolArgs);
    expect(history.pendingApprovals, isEmpty);
    expect(saved.cursors, isEmpty);
    List<Record> tools(RunTimelineState state) => _steps(state)
        .where((s) => s.kind == ProcessStepKind.tool)
        .map((s) => (s.id, s.toolName, s.status, s.argsJson, s.resultPreview))
        .toList();
    expect(tools(history), tools(current));
  });

  test('等待审批时重连，历史页与部分回放交接期间工具顺序不随完成时间变化', () {
    final events = _journal(replay: true)
        .takeWhile((e) => e.type != 'approval.resolved')
        .toList();
    final thread = ThreadTimeline(reducer)..addPage('t', _page(events));
    final projector = TimelineProjector();
    for (final event in events) {
      thread.accept(event).toList();
      final state = thread.stateFor(
        activeRunId: 'r',
        latestRunId: 'r',
        status: 'waiting_for_approval',
      );
      final process = projector
          .project(state)
          .whereType<TimelineProcess>()
          .single;
      final tools = process.steps.where((s) => s.kind == ProcessStepKind.tool);
      expect(tools.map((s) => s.id), ['a', 'b', 'c'], reason: event.eventId);
      expect(tools.map((s) => s.argsJson), _calls.map((c) => c.args));
      expect(tools.map((s) => s.status), [
        ProcessStepStatus.done,
        ProcessStepStatus.failed,
        ProcessStepStatus.pending,
      ], reason: event.eventId);
      expect(thread.nextSeq('r'), event.seq + 1);
    }
  });
}
