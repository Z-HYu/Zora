import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/widgets/agui_stream_widgets.dart';
import 'package:zora_flutter/features/runs/widgets/run_image_view.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/theme.dart';

const _call =
    '<<<tool_call>>>\n{"name":"image.generate","input":{"prompt":"sunset"}}\n<<<end>>>';
const _plan = 'Calling tool image.generate…';

void main() {
  group('Tool calls in conversation history', () {
    late RunTimelineState state;

    void emit(String type, Map<String, dynamic> payload) {
      final seq = state.events.length + 1;
      state = const EventReducer().reduceTimeline(
        state,
        ZoraEvent(
          eventId: 'e$seq',
          runId: 'r',
          type: type,
          seq: seq,
          createdAt: seq,
          source: 'agent',
          scope: 'local',
          isReplay: true,
          payload: payload,
        ),
      )!;
    }

    void delta(String id, String text, {String role = 'assistant'}) =>
        emit('message.delta', {'message_id': id, 'role': role, 'delta': text});

    Iterable<String> replies() =>
        buildTimelineItems(state)
            .whereType<TimelineAssistantMessage>()
            .map((message) => message.text);

    setUp(() {
      state = const RunTimelineState();
      emit('run.started', {'status': 'running'});
    });

    test('separates the requested thinking mode from observed reasoning', () {
      emit('step.finished', {'step_name': 'task_route', 'thinking': 'off'});
      String summary() =>
          buildTimelineItems(state)
              .whereType<TimelineStepPill>()
              .single
              .summary;
      expect(summary(), '请求关闭思考');
      emit('reasoning.message.delta', {'message_id': 'r1', 'delta': 'summary'});
      expect(summary(), '请求关闭思考，仍收到推理');
    });

    test('direct image replay needs no assistant message or model span', () {
      delta('user', '雨后的城市', role: 'user');
      emit('step.finished', {
        'step_name': 'task_route',
        'reason': 'image_direct',
        'thinking': 'off',
      });
      emit('tool.requested', {
        'tool_call_id': 'direct',
        'tool_name': 'image.generate',
        'preview': {'prompt': '雨后的城市'},
      });
      emit('tool.completed', {
        'tool_call_id': 'direct',
        'result': {'ok': true, 'path': '/tmp/city.png'},
      });
      emit('run.completed', {'status': 'completed'});
      final items = buildTimelineItems(state);
      expect(
        items.whereType<TimelineStepPill>().single.summary,
        '生图直连 · 已跳过主模型',
      );
      final step = items.whereType<TimelineProcess>().single.steps.single;
      expect(step.images.single.path, '/tmp/city.png');
      expect(replies(), isEmpty);
    });

    test('split tool markers leave one image step and a clean reply', () {
      for (final chunk in [
        '\n<<',
        _call.substring(2, 16),
        _call.substring(16),
      ]) {
        delta('call', chunk);
        expect(replies(), isEmpty);
      }
      emit('message.completed', {'message_id': 'call', 'role': 'assistant'});
      emit('tool.requested', {
        'tool_call_id': 'tc1',
        'tool_name': 'image.generate',
        'preview': {'prompt': 'sunset'},
      });
      emit('tool.completed', {
        'tool_call_id': 'tc1',
        'result': {
          'ok': true,
          'path': '/tmp/image.png',
          'width': 1024,
          'height': 1024,
        },
      });
      delta('reply', '图片已生成');
      emit('run.completed', {'status': 'completed'});

      final items = buildTimelineItems(state);
      final step = items.whereType<TimelineProcess>().single.steps.single;
      expect(step.toolName, 'image.generate');
      expect(step.images.single.path, '/tmp/image.png');
      expect(step.argsJson, contains('sunset'));
      expect(replies(), ['图片已生成']);
      expect(state.messages['call'], '\n$_call');
    });

    test(
      'keeps user text, introductory prose and fenced Markdown examples',
      () {
        const example = '```text\n$_call$_plan\n```';
        delta('user', _call, role: 'user');
        delta('native', 'Calling tool file.read…');
        delta('intro', '开始生成。\n$_call$_plan');
        delta('example', example);
        delta('raw', _call);
        const malformed = '<<<tool_call>>>not JSON<<<end>>>';
        delta('malformed', malformed);
        emit('run.completed', {'status': 'completed'});
        expect(
          buildTimelineItems(state)
              .whereType<TimelineUserMessage>()
              .single
              .text,
          _call,
        );
        expect(replies(), [
          'Calling tool file.read…',
          '开始生成。\n$_call$_plan',
          example,
          malformed,
        ]);
      },
    );
  });

  testWidgets('single and grouped image results fit without cropping', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('zora_image_fit');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/image.png')
      ..writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        ),
      );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(800, 1200);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    Future<void> render(List<ToolImageItem> images) async {
      final step = ProcessStep(
        id: 'tc',
        kind: ProcessStepKind.tool,
        status: ProcessStepStatus.done,
        title: '生成图片',
        toolName: 'image.generate',
        createdAt: 1,
        images: images,
      );
      await tester.pumpWidget(
        ShadApp(
          theme: ZoraTheme.lightTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              child: SizedBox(width: 420, child: AgUiToolCallCard(step: step)),
            ),
          ),
        ),
      );
      final previews = find.descendant(
        of: find.byType(RunImageTile),
        matching: find.byType(Image),
      );
      expect(previews, findsNWidgets(images.length));
      for (final image in tester.widgetList<Image>(previews)) {
        expect(image.fit, BoxFit.contain);
      }
    }

    for (final (width, height) in [(1, 1), (16, 9), (9, 16), (1, 4)]) {
      await render([
        ToolImageItem(path: file.path, width: width, height: height),
      ]);
      final size = tester.getSize(find.byType(RunImageTile));
      expect(
        size.height,
        closeTo((size.width * height / width).clamp(0, 840), .01),
      );
    }
    await render([ToolImageItem(path: file.path)]);
    await render([
      ToolImageItem(path: file.path, width: 9, height: 16),
      ToolImageItem(path: file.path, width: 16, height: 9),
    ]);
  });
}
