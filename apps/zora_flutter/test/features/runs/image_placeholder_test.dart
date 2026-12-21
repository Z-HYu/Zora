import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_media.dart';
import 'package:zora_flutter/features/runs/widgets/agui_stream_widgets.dart';
import 'package:zora_flutter/features/runs/widgets/run_image_result.dart';
import 'package:zora_flutter/features/runs/widgets/run_image_view.dart';
import 'package:zora_flutter/features/runs/widgets/run_media_panel.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/theme.dart';

class _Stream {
  RunTimelineState state = const RunTimelineState();
  void emit(String type, Map<String, dynamic> payload) {
    final seq = state.events.length + 1;
    state = const EventReducer().reduceTimeline(
      state,
      ZoraEvent(
        eventId: 'evt$seq',
        runId: 'test',
        type: type,
        seq: seq,
        createdAt: seq,
        source: 'tool',
        scope: 'local',
        payload: {'tool_call_id': 'g', ...payload},
      ),
    )!;
  }

  ProcessStep get step => buildTimelineItems(
    state,
  ).whereType<TimelineProcess>().single.steps.single;
}

void main() {
  late Directory dir;
  late _Stream stream;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('zora-placeholder-');
    path = '${dir.path}/sky.png';
    File(path).writeAsBytesSync(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
      ),
    );
    stream = _Stream()..emit('run.started', {'status': 'running'});
  });
  tearDown(() => dir.deleteSync(recursive: true));

  Widget app(Widget child) => ShadApp(
    theme: ZoraTheme.lightTheme,
    home: Scaffold(body: child),
  );
  Widget card({double width = 500}) => app(
    SingleChildScrollView(
      child: SizedBox(
        width: width,
        child: AgUiToolCallCard(
          key: ValueKey(stream.step.id),
          step: stream.step,
          onRevealArtifact: (_) {},
        ),
      ),
    ),
  );
  Widget media() => SizedBox(
    width: 280,
    child: RunMediaPanel(
      title: const Text('媒体'),
      timeline: stream.state,
      onClose: () {},
    ),
  );

  final pending = find.byType(ImageGenerationProgress);
  final tile = find.byType(RunImageTile);
  final result = find.byType(RunImageResult);

  testWidgets(
    'reserves the resolved pixels on request, keeps the same bounds on progress and completion',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(900, 1300);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      stream.emit('tool.requested', {
        'tool_name': 'image.generate',
        'preview': {'prompt': 'sky', 'aspectRatio': '9:16'},
        'image_layout': {'width': 768, 'height': 1344, 'count': 1},
      });
      await tester.pumpWidget(card());
      expect(pending, findsOneWidget);
      expect(tile, findsNothing);
      expect(find.text('保存原图'), findsNothing);
      final bounds = tester.getRect(pending);
      final wholeCard = tester.getRect(result);
      expect(bounds.width / bounds.height, closeTo(768 / 1344, .00001));
      stream.emit('tool.started', {});
      stream.emit('tool.progress', {'progress': .62});
      await tester.pumpWidget(card());
      expect(find.text('62%'), findsOneWidget);
      expect(tester.getRect(pending), bounds);
      stream.emit('tool.completed', {
        'result': {'path': path, 'width': 768, 'height': 1344},
      });
      await tester.pumpWidget(card());
      expect(pending, findsNothing);
      expect(find.byTooltip('保存原图'), findsNothing);
      expect(tester.getRect(tile), bounds);
      expect(tester.getRect(result), wholeCard);
    },
  );

  testWidgets(
    'portrait placeholders respect the displayed aspect ratio at the viewport height cap',
    (tester) async {
      stream.emit('tool.requested', {
        'tool_name': 'image.generate',
        'image_layout': {'width': 768, 'height': 1344},
      });
      await tester.pumpWidget(card());
      final bounds = tester.getRect(pending);
      expect(bounds.height, closeTo(340, .01));
      expect(bounds.width / bounds.height, closeTo(768 / 1344, .00001));
      stream.emit('tool.completed', {
        'result': {'path': path, 'width': 768, 'height': 1344},
      });
      await tester.pumpWidget(card());
      expect(tester.getRect(tile), bounds);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(500, 360);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpAndSettle();
      expect(tester.getSize(tile).height, closeTo(360 * .7, .01));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: tester.getCenter(tile));
      addTearDown(mouse.removePointer);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('放大预览'));
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
    },
  );

  testWidgets(
    'portrait actions and size are confined to hover and clicks open the original',
    (tester) async {
      stream.emit('tool.requested', {'tool_name': 'image.generate'});
      stream.emit('tool.completed', {
        'result': {
          'path': path,
          'width': 768,
          'height': 1344,
          'bytes': 1258291,
        },
      });
      await tester.pumpWidget(card());
      final bounds = tester.getRect(tile);
      expect(bounds.width, closeTo(340 * 768 / 1344, .01));
      expect(bounds.left, tester.getRect(result).left);
      expect(tester.getSize(result).height, bounds.height + 16);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(
        location: bounds.centerRight + const Offset(15, 0),
      );
      addTearDown(mouse.removePointer);
      await tester.pumpAndSettle();
      expect(find.byTooltip('放大预览'), findsNothing);
      expect(find.text('768×1344 · 1.2 MB'), findsNothing);
      await mouse.moveTo(bounds.center);
      await tester.pumpAndSettle();
      for (final label in [
        '放大预览',
        '保存原图',
        if (RunImage.canCopy) '复制图片',
        '打开所在目录',
      ]) {
        final action = find.byTooltip(label);
        expect(action.hitTestable(), findsOneWidget);
        expect(bounds.contains(tester.getCenter(action)), isTrue);
      }
      expect(find.text('768×1344 · 1.2 MB'), findsOneWidget);
      await mouse.moveTo(bounds.centerRight + const Offset(15, 0));
      await tester.pumpAndSettle();
      expect(find.byTooltip('保存原图'), findsNothing);
      expect(find.text('768×1344 · 1.2 MB'), findsNothing);
      expect(tester.getRect(tile), bounds);
      await mouse.moveTo(bounds.center);
      await tester.pumpAndSettle();
      await tester.tapAt(bounds.center);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
      expect(find.text('sky.png · 768×1344 · 1.2 MB'), findsOneWidget);
      final viewer = find.byType(InteractiveViewer);
      final transform = tester
          .widget<InteractiveViewer>(viewer)
          .transformationController!;
      await tester.tap(viewer);
      await tester.pumpAndSettle();
      expect(transform.value.getMaxScaleOnAxis(), closeTo(1.5, .001));
      await tester.tap(viewer);
      await tester.pumpAndSettle();
      expect(transform.value.isIdentity(), isTrue);
    },
  );

  testWidgets(
    'copy sends the original bytes to the clipboard plugin',
    (tester) async {
      const channel = MethodChannel('pasteboard');
      final messenger = tester.binding.defaultBinaryMessenger;
      MethodCall? copied;
      messenger.setMockMethodCallHandler(channel, (call) async {
        copied = call;
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(app(const SizedBox()));
      final context = tester.element(find.byType(Scaffold));
      final image = RunImage(path: path, name: 'sky.png');
      await tester.runAsync(() => image.copy(context));
      expect(copied?.method, 'writeImage');
      expect(copied?.arguments, File(path).readAsBytesSync());
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
    skip: !Platform.isMacOS && !Platform.isIOS && !Platform.isAndroid,
  );

  testWidgets(
    'media slots follow request order when the second call finishes first',
    (tester) async {
      await tester.pumpWidget(app(media()));
      stream.emit('tool.args_delta', {
        'tool_name': 'image.generate',
        'delta': '{"count":',
      });
      await tester.pumpWidget(app(media()));
      expect(pending, findsOneWidget);
      stream.emit('tool.args_delta', {'delta': '2}'});
      await tester.pumpWidget(app(media()));
      expect(pending, findsNWidgets(2));
      stream.emit('tool.requested', {
        'tool_call_id': 'other',
        'tool_name': 'image.generate',
      });
      await tester.pumpWidget(app(media()));
      expect(pending, findsNWidgets(3));
      final cells = List.generate(3, (i) => tester.getRect(pending.at(i)));
      stream.emit('tool.completed', {
        'tool_call_id': 'other',
        'result': {'path': path},
      });
      await tester.pumpWidget(app(media()));
      expect(pending, findsNWidgets(2));
      expect(tester.getRect(pending.first), cells[0]);
      expect(tester.getRect(pending.last), cells[1]);
      expect(tester.getRect(find.byType(Image)), cells[2]);
    },
  );

  testWidgets(
    'legacy multi-image preview reserves every cell even in a narrow conversation',
    (tester) async {
      stream.emit('tool.requested', {
        'tool_name': 'image.generate',
        'preview': {'size': '1536x1024', 'count': 3},
      });
      expect(stream.step.imageLayout.aspectRatio, 1.5);
      await tester.pumpWidget(card(width: 330));
      expect(pending, findsNWidgets(3));
      final cells = List.generate(3, (i) => tester.getRect(pending.at(i)));
      final wholeCard = tester.getRect(result);
      stream.emit('tool.completed', {
        'result': {
          'images': [
            for (var i = 0; i < 3; i++)
              {'path': path, 'width': 1536, 'height': 1024},
          ],
        },
      });
      await tester.pumpWidget(card(width: 330));
      expect(tile, findsNWidgets(3));
      expect(List.generate(3, (i) => tester.getRect(tile.at(i))), cells);
      expect(tester.getRect(result), wholeCard);
    },
  );

  testWidgets(
    'chat and media hover switch to click only after a real preview is available',
    (tester) async {
      stream.emit('tool.requested', {
        'tool_name': 'image.generate',
        'preview': {'size': '1024x1024'},
      });
      Widget both() => app(
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: SingleChildScrollView(
                child: AgUiToolCallCard(step: stream.step),
              ),
            ),
            media(),
          ],
        ),
      );
      await tester.pumpWidget(both());
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);
      MouseCursor? cursor() =>
          RendererBinding.instance.mouseTracker.debugDeviceActiveCursor(1);
      expect(pending, findsNWidgets(2));
      final sidebarBounds = tester.getRect(pending.last);
      await mouse.moveTo(tester.getCenter(pending.first));
      await tester.pump();
      expect(cursor(), isNot(SystemMouseCursors.click));
      stream.emit('tool.completed', {
        'result': {'path': path, 'width': 1024, 'height': 1024},
      });
      await tester.pumpWidget(both());
      await tester.pump();
      expect(cursor(), SystemMouseCursors.zoomIn);
      final thumbnail = find.descendant(
        of: find.byType(RunMediaPanel),
        matching: find.byType(Image),
      );
      expect(tester.getRect(thumbnail), sidebarBounds);
      await mouse.moveTo(tester.getCenter(thumbnail));
      await tester.pump();
      expect(cursor(), SystemMouseCursors.click);
      await tester.tap(thumbnail);
      await tester.pumpAndSettle();
      expect(find.byType(InteractiveViewer), findsOneWidget);
    },
  );

  testWidgets(
    'partial events, denial and failure do not leave a loading card',
    (tester) async {
      for (final status in ['failed', 'denied', 'completed']) {
        stream = _Stream()
          ..emit('tool.started', {'tool_name': 'image.generate'});
        await tester.pumpWidget(card());
        expect(pending, findsOneWidget);
        stream.emit('tool.$status', {
          'result': {'ok': false, 'error': 'failed'},
        });
        await tester.pumpWidget(card());
        expect(pending, findsNothing);
        expect(tile, findsNothing);
        expect(RunMedia.fromTimeline(stream.state).generating, isNull);
      }
    },
  );

  test(
    'a file path does not classify a generic tool as an image generator',
    () {
      stream.emit('tool.requested', {'tool_name': 'file.read'});
      stream.emit('tool.completed', {
        'result': {'path': path},
      });
      expect(stream.step.isImageGeneration, isFalse);
      expect(stream.step.images, isEmpty);
      expect(RunMedia.fromTimeline(stream.state).images, isEmpty);
    },
  );

  test(
    'streamed arguments resolve the same pending call without duplicating it',
    () {
      stream.emit('tool.args_delta', {
        'tool_name': 'image.generate',
        'delta': '{"aspectRatio":"16',
      });
      expect(stream.step.imageLayout.aspectRatio, 1);
      stream.emit('tool.args_delta', {'delta': ':9"}'});
      expect(stream.step.imageLayout.aspectRatio, 16 / 9);
      stream.emit('tool.requested', {'tool_name': 'image.generate'});
      expect(stream.step.imageLayout.aspectRatio, 16 / 9);
    },
  );
}
