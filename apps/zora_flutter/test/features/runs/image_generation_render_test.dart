import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/widgets/agui_stream_widgets.dart';
import 'package:zora_flutter/features/runs/widgets/run_image_view.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

import '../../support/test_run_actions.dart';

const _pngBase64 =
    'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==';

Widget _wrap(Widget child) {
  return ShadApp(
    theme: ShadThemeData(
      brightness: Brightness.light,
      colorScheme: const ShadSlateColorScheme.light(),
    ),
    home: Scaffold(body: SingleChildScrollView(child: child)),
  );
}

void main() {
  late Directory tmpDir;

  setUp(() {
    tmpDir = Directory.systemTemp.createTempSync('zora_flutter_img_');
  });

  tearDown(() {
    if (tmpDir.existsSync()) {
      tmpDir.deleteSync(recursive: true);
    }
  });

  test('imagesFromToolResult supports multi-image, single-image, screen.capture, and failed results', () {
    expect(imagesFromToolResult({'ok': false, 'path': '/tmp/a.png'}), isEmpty);

    final multi = imagesFromToolResult({
      'ok': true,
      'model': 'gpt-image-1',
      'prompt': 'cyberpunk',
      'images': [
        {
          'path': '/tmp/1.png',
          'uri': 'artifact://run_1/1.png',
          'mime': 'image/png',
          'width': 1024,
          'height': 1024,
          'bytes': 2048,
        },
        {
          'path': '/tmp/2.jpg',
          'uri': 'artifact://run_1/2.jpg',
          'mime': 'image/jpeg',
          'width': 1024,
          'height': 1024,
          'bytes': 4096,
        },
      ],
    });
    expect(multi, hasLength(2));
    expect(multi.first.model, 'gpt-image-1');
    expect(multi.first.sizeLabel, contains('1024x1024'));

    final capture = imagesFromToolResult({
      'ok': true,
      'path': '/tmp/screen.png',
      'bytes': 512,
    });
    expect(capture, hasLength(1));
    expect(capture.first.path, '/tmp/screen.png');
  });

  test('RunActions.models exposes only chat models while imageModels tracks image endpoints', () async {
    final client = AgentClient();
    addTearDown(client.dispose);
    final vm = TestRunActions(transport: client);
    vm.start();
    client.eventController.add(
      ZoraEvent(
        eventId: 'evt_models',
        type: 'model.list_response',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {
          'models': [
            {
              'id': 'chat_1',
              'name': 'DeepSeek',
              'purpose': 'chat',
              'isActive': 1,
            },
            {
              'id': 'img_1',
              'name': 'OpenAI Image',
              'purpose': 'image_generation',
              'isActive': 1,
            },
          ],
        },
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 10));

    expect(vm.models.map((m) => m['id']), equals(['chat_1']));
    expect(vm.imageModels.map((m) => m['id']), equals(['img_1']));
    expect(vm.hasActiveImageModel, isTrue);
    vm.dispose();
  });

  testWidgets(
    'AgUiToolCallCard renders image.generate single & replay and preserves screen.capture card',
    (tester) async {
      final imgFile1 = File('${tmpDir.path}/poster_1.png')
        ..writeAsBytesSync(base64Decode(_pngBase64));
      final imgFile2 = File('${tmpDir.path}/poster_2.png')
        ..writeAsBytesSync(base64Decode(_pngBase64));

      const reducer = EventReducer();
      var state = const RunTimelineState();
      final events = [
        ZoraEvent(
          eventId: 'e1',
          runId: 'run_img',
          type: 'run.started',
          seq: 1,
          createdAt: 1000,
          source: 'system',
          scope: 'local',
          payload: {'status': 'running'},
        ),
        ZoraEvent(
          eventId: 'e2',
          runId: 'run_img',
          type: 'tool.requested',
          seq: 2,
          createdAt: 1001,
          source: 'system',
          scope: 'local',
          payload: {
            'tool_call_id': 'tc_img',
            'tool_name': 'image.generate',
            'preview': {'prompt': 'neon night'},
          },
        ),
        ZoraEvent(
          eventId: 'e3',
          runId: 'run_img',
          type: 'tool.completed',
          seq: 3,
          createdAt: 1010,
          source: 'tool',
          scope: 'local',
          isReplay: true,
          payload: {
            'tool_call_id': 'tc_img',
            'duration_ms': 9,
            'result': {
              'ok': true,
              'model': 'gpt-image-1',
              'path': imgFile1.path,
              'images': [
                {
                  'path': imgFile1.path,
                  'mime': 'image/png',
                  'width': 8,
                  'height': 8,
                  'bytes': 96,
                },
                {
                  'path': imgFile2.path,
                  'mime': 'image/png',
                  'width': 8,
                  'height': 8,
                  'bytes': 96,
                },
              ],
            },
          },
        ),
      ];
      for (final evt in events) {
        state = reducer.reduceTimeline(state, evt) ?? state;
      }

      final items = buildTimelineItems(state);
      final process = items.whereType<TimelineProcess>().first;
      final toolStep = process.steps.first;
      expect(toolStep.toolName, 'image.generate');
      expect(toolStep.images, hasLength(2));

      String? revealed;
      await tester.pumpWidget(
        _wrap(
          AgUiToolCallCard(
            step: toolStep,
            onRevealArtifact: (p) => revealed = p,
          ),
        ),
      );
      final tiles = find.byType(RunImageTile);
      expect(tiles, findsNWidgets(2));
      expect(find.text('已生成 2 张图片'), findsNothing);
      expect(find.byTooltip('打开所在目录'), findsNothing);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(tiles.last));
      addTearDown(mouse.removePointer);
      await tester.pumpAndSettle();
      expect(find.byTooltip('打开所在目录'), findsOneWidget);
      await tester.tap(find.byTooltip('打开所在目录'));
      expect(revealed, imgFile2.path);
      expect(find.byType(InteractiveViewer), findsNothing);

      // screen.capture keeps original desktop capture heading
      final capStep = ProcessStep(
        id: 'tc_cap',
        kind: ProcessStepKind.tool,
        status: ProcessStepStatus.done,
        title: '工具 · screen.capture',
        toolName: 'screen.capture',
        createdAt: 1000,
        imagePath: imgFile1.path,
        images: [
          ToolImageItem(path: imgFile1.path, mime: 'image/png', bytes: 96),
        ],
      );
      await tester.pumpWidget(_wrap(AgUiToolCallCard(step: capStep)));
      expect(find.text('桌面截图已捕获'), findsOneWidget);
    },
  );
}
