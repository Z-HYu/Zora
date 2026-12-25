import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/media_input.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/widgets/agui_stream_widgets.dart';
import 'package:zora_flutter/features/runs/widgets/composer_attachments.dart';
import 'package:zora_flutter/features/runs/widgets/run_composer.dart';
import 'package:zora_flutter/features/runs/widgets/run_image_view.dart';
import 'package:zora_flutter/features/runs/widgets/run_timeline.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/theme.dart';

import '../../support/test_run_view_model.dart';

class _RunModel extends TestRunViewModel {
  _RunModel() : super(repository: RunRepository(client: AgentClient()));

  List<Map<String, dynamic>>? sent;
  String? currentRun;

  @override
  int scope = 1;

  @override
  bool get canSend => true;

  @override
  String? get selectedThreadId => currentRun;
  RunTimelineState timeline = const RunTimelineState();

  @override
  void createRun(
    String prompt, {
    String? threadId,
    List<Map<String, dynamic>>? input,
  }) {
    sent = input;
  }

  @override
  RunTimelineState timelineFor(String runId) => timeline;
}

Widget _wrap(Widget child, {double width = 640, bool dark = false}) => ShadApp(
  theme: ZoraTheme.lightTheme,
  darkTheme: ZoraTheme.darkTheme,
  themeMode: dark ? ThemeMode.dark : ThemeMode.light,
  home: Scaffold(
    body: SizedBox(width: width, child: child),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  late PlatformFile photo;
  late _RunModel vm;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('zora_run_media');
    final image = File('${dir.path}/poster.PNG')
      ..writeAsBytesSync(
        base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
        ),
      );
    photo = PlatformFile(
      name: 'poster.PNG',
      path: image.path,
      size: image.lengthSync(),
    );
    vm = _RunModel();
  });

  tearDown(() {
    vm.dispose();
    dir.deleteSync(recursive: true);
  });

  group('composer', () {
    const pasteboard = MethodChannel('pasteboard');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

    tearDown(() {
      messenger.setMockMethodCallHandler(pasteboard, null);
      messenger.setMockMethodCallHandler(SystemChannels.platform, null);
    });

    Future<void> shortcut(WidgetTester tester) async {
      final modifier = defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
    }

    Future<void> waitForPaste(WidgetTester tester) async {
      for (var attempt = 0; attempt < 80; attempt++) {
        await tester.pump();
        if (tester.widget<FilledButton>(find.byType(FilledButton)).onPressed !=
            null) {
          return;
        }
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      fail('Paste did not complete');
    }

    testWidgets(
      'starts at two lines, grows to six, Shift+Enter edits and Send submits',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(RunComposer(viewModel: vm, controller: controller)),
        );
        final input = find.byType(TextField);
        double height() => tester.getSize(input).height;
        final initial = height();
        expect(tester.widget<TextField>(input).minLines, 2);
        await tester.enterText(input, '甲乙');
        controller.selection = const TextSelection.collapsed(offset: 1);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.pump();
        expect(controller.text, '甲\n乙');
        expect(controller.selection.baseOffset, 2);
        expect(height(), initial);
        expect(vm.sent, isNull);
        controller.value = const TextEditingValue(
          text: 'zhong',
          selection: TextSelection.collapsed(offset: 5),
          composing: TextRange(start: 0, end: 5),
        );
        await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.enter);
        expect(controller.text, 'zhong');
        expect(vm.sent, isNull);
        await tester.enterText(input, '1\n2\n3\n4\n5\n6');
        await tester.pump();
        final expanded = height();
        expect(expanded, greaterThan(initial));
        await tester.enterText(input, '1\n2\n3\n4\n5\n6\n7');
        await tester.pump();
        expect(height(), expanded);
        await tester.testTextInput.receiveAction(TextInputAction.send);
        await tester.pumpAndSettle();
        expect(vm.sent?.single['text'], '1\n2\n3\n4\n5\n6\n7');
        expect(height(), initial);
      },
    );

    testWidgets(
      'paste shortcut attaches copied images without replacing selected text',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        await tester.pumpWidget(
          _wrap(RunComposer(viewModel: vm, controller: controller)),
        );
        final other = File('${dir.path}/other.png')
          ..writeAsBytesSync(File(photo.path!).readAsBytesSync());
        final document = File('${dir.path}/notes.md')
          ..writeAsStringSync('notes');
        messenger.setMockMethodCallHandler(
          pasteboard,
          (call) async => call.method == 'files'
              ? [photo.path, document.path, other.path]
              : null,
        );
        await tester.enterText(find.byType(TextField), '帮我比较');
        controller.selection = const TextSelection(
          baseOffset: 0,
          extentOffset: 2,
        );
        await shortcut(tester);
        await waitForPaste(tester);
        expect(controller.text, '帮我比较');
        expect(
          controller.selection,
          const TextSelection(baseOffset: 0, extentOffset: 2),
        );
        expect(vm.sent, isNull);
        await tester.tap(find.text('发送'));
        await tester.pumpAndSettle();
        expect(vm.sent?.map((e) => e['type']), ['text', 'image', 'image']);
        expect(vm.sent?.last['path'], other.path);
        expect(find.byType(ComposerAttachments), findsNothing);
      },
      variant: TargetPlatformVariant({
        TargetPlatform.macOS,
        TargetPlatform.windows,
      }),
    );

    testWidgets(
      'image-only clipboard offers Paste in the editing menu and sends a PNG',
      (tester) async {
        final bytes = File(photo.path!).readAsBytesSync();
        messenger.setMockMethodCallHandler(pasteboard, (call) async {
          if (call.method == 'files') return [];
          if (Platform.isWindows) {
            return (await File(photo.path!).copy('${dir.path}/copy.png')).path;
          }
          return bytes;
        });
        messenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async =>
              call.method == 'Clipboard.hasStrings' ? {'value': false} : null,
        );
        await tester.pumpWidget(_wrap(RunComposer(viewModel: vm), width: 320));
        await tester.longPress(find.byType(TextField));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Paste'));
        await waitForPaste(tester);
        final staged = File(
          tester
              .widget<ComposerAttachments>(find.byType(ComposerAttachments))
              .items
              .single
              .file
              .path!,
        );
        addTearDown(() => staged.parent.deleteSync(recursive: true));
        expect(staged.readAsBytesSync(), bytes);
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();
        expect(vm.sent?.first['text'], '请查看我上传的图片。');
        expect(vm.sent?.last['mime'], 'image/png');
        expect(vm.sent?.last['path'], staged.path);
      },
    );

    test(
      'converts Windows clipboard bitmaps to real PNG attachments',
      () async {
        final bitmap = base64Decode(
          'Qk06AAAAAAAAADYAAAAoAAAAAQAAAAEAAAABABgAAAAAAAQAAAAAAAAAAAAAAAAAAAAAAAAA/wAAAA==',
        );
        messenger.setMockMethodCallHandler(pasteboard, (call) async {
          if (call.method == 'files') return [];
          if (!Platform.isWindows) return bitmap;
          return (await File('${dir.path}/image.bmp').writeAsBytes(bitmap))
              .path;
        });
        final attachment = ComposerAttachment(
          (await MediaInput.paste()).single,
        );
        final staged = File(attachment.file.path!);
        addTearDown(() => staged.parent.deleteSync(recursive: true));
        await attachment.prepare();
        expect(attachment.dimensions, '1×1');
        expect(attachment.mime, 'image/png');
        expect(staged.readAsBytesSync().take(4), [0x89, 0x50, 0x4e, 0x47]);
      },
    );

    testWidgets('plain text keeps native replacement, cursor and line breaks', (
      tester,
    ) async {
      messenger.setMockMethodCallHandler(
        pasteboard,
        (call) async => call.method == 'files' ? [] : null,
      );
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': '甲\n乙'} : null,
      );
      final controller = TextEditingController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(RunComposer(viewModel: vm, controller: controller)),
      );
      await tester.enterText(find.byType(TextField), 'aXXb');
      controller.selection = const TextSelection(
        baseOffset: 3,
        extentOffset: 1,
      );
      await shortcut(tester);
      expect(controller.text, 'a甲\n乙b');
      expect(controller.selection.baseOffset, 4);
      expect(find.byType(ComposerAttachments), findsNothing);
    });

    testWidgets('pending paste blocks early send and does not cross sessions', (
      tester,
    ) async {
      final pending = Completer<List<String>>();
      messenger.setMockMethodCallHandler(pasteboard, (call) => pending.future);
      await tester.pumpWidget(_wrap(RunComposer(viewModel: vm)));
      await tester.enterText(find.byType(TextField), 'draft');
      await shortcut(tester);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );
      vm.currentRun = 'other';
      pending.complete([photo.path!]);
      await waitForPaste(tester);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNotNull,
      );
      expect(find.byType(ComposerAttachments), findsNothing);
      expect(vm.sent, isNull);
    });

    testWidgets('undo cannot restore text from a different conversation', (
      tester,
    ) async {
      final key = GlobalKey<RunComposerState>();
      Widget composer() => _wrap(RunComposer(key: key, viewModel: vm));
      vm.currentRun = 'a';
      await tester.pumpWidget(composer());
      await tester.enterText(find.byType(TextField), 'private A');
      await tester.pump(const Duration(milliseconds: 600));
      vm.currentRun = 'b';
      await tester.pumpWidget(composer());
      await tester.pump(const Duration(milliseconds: 600));
      final modifier = defaultTargetPlatform == TargetPlatform.macOS
          ? LogicalKeyboardKey.metaLeft
          : LogicalKeyboardKey.controlLeft;
      await tester.tap(find.byType(TextField));
      await tester.sendKeyDownEvent(modifier);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await tester.sendKeyUpEvent(modifier);
      await tester.pump();
      expect(find.text('private A'), findsNothing);
    });

    testWidgets('a delayed text paste cannot edit the next conversation', (
      tester,
    ) async {
      final text = Completer<Map<String, String>>();
      messenger.setMockMethodCallHandler(
        pasteboard,
        (call) async => call.method == 'files' ? [] : null,
      );
      messenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async => call.method == 'Clipboard.getData' ? text.future : null,
      );
      final key = GlobalKey<RunComposerState>();
      Widget composer() => _wrap(RunComposer(key: key, viewModel: vm));
      vm.currentRun = 'a';
      await tester.pumpWidget(composer());
      await tester.enterText(find.byType(TextField), 'draft A');
      await shortcut(tester);
      vm.currentRun = 'b';
      await tester.pumpWidget(composer());
      await tester.enterText(find.byType(TextField), 'draft B');
      text.complete({'text': 'private'});
      await tester.pump();
      expect(find.text('draft B'), findsOneWidget);
      vm.currentRun = 'a';
      await tester.pumpWidget(composer());
      expect(find.text('draft A'), findsOneWidget);
    });

    testWidgets(
      'a reused thread ID cannot inherit a draft from another agent',
      (tester) async {
        final pending = Completer<List<String>>();
        messenger.setMockMethodCallHandler(
          pasteboard,
          (call) => pending.future,
        );
        final key = GlobalKey<RunComposerState>();
        Widget composer() => _wrap(RunComposer(key: key, viewModel: vm));
        await tester.pumpWidget(composer());
        await tester.enterText(find.byType(TextField), 'new chat draft');
        vm.currentRun = 'parked';
        await tester.pumpWidget(composer());
        await tester.enterText(find.byType(TextField), 'parked draft');
        vm.currentRun = 'same-id';
        await tester.pumpWidget(composer());
        await tester.enterText(find.byType(TextField), 'private draft');
        await shortcut(tester);
        vm.scope++;
        await tester.pumpWidget(composer());
        pending.complete([photo.path!]);
        await tester.pump();
        expect(find.text('private draft'), findsNothing);
        expect(find.byType(ComposerAttachments), findsNothing);
        vm.currentRun = 'parked';
        await tester.pumpWidget(composer());
        expect(find.text('parked draft'), findsNothing);
        vm.currentRun = null;
        await tester.pumpWidget(composer());
        expect(find.text('new chat draft'), findsNothing);
        expect(vm.sent, isNull);
      },
    );

    test('an unreadable image can be prepared again once available', () async {
      final restored = File('${dir.path}/restored.png');
      final item = ComposerAttachment(
        PlatformFile(
          name: 'restored.png',
          size: photo.size,
          path: restored.path,
        ),
      );
      await item.prepare();
      expect(item.status, AttachmentStatus.failed);
      await File(photo.path!).copy(restored.path);
      await item.prepare();
      expect(item.status, AttachmentStatus.ready);
    });

    test(
      'reads intrinsic dimensions and preserves image input fields',
      () async {
        final item = ComposerAttachment(photo);
        await item.prepare();
        expect(item.status, AttachmentStatus.ready);
        expect(item.dimensions, '1×1');
        expect(item.toInput(), {
          'name': photo.name,
          'uri': photo.path,
          'path': photo.path,
          'size': photo.size,
          'mime': 'image/png',
          'type': 'image',
        });
        expect(mediaSize(42 * 1024), '42 KB');
      },
    );

    testWidgets('full-width editor sits between attachments and the toolbar', (
      tester,
    ) async {
      final key = GlobalKey<RunComposerState>();
      await tester.pumpWidget(
        _wrap(RunComposer(key: key, viewModel: vm), width: 678),
      );
      await tester.runAsync(() => key.currentState!.addFiles([photo]));
      await tester.pump();
      final input = find.byType(TextField);
      final field = tester.getRect(input);
      final tray = tester.getRect(find.byType(ComposerAttachments));
      final upload = tester.getRect(find.byTooltip('添加附件或图片'));
      final send = tester.getRect(find.byType(FilledButton));
      expect(
        tester.widget<TextField>(input).decoration?.hintText,
        '补充说明或继续提问，支持粘贴截图或换行输入多行指令…',
      );
      expect(find.text('Enter 发送 · Shift+Enter 换行'), findsOneWidget);
      expect(tray.height, 64);
      expect(tray.width, field.width);
      expect(field.top - tray.bottom, 19);
      expect(field.height, greaterThanOrEqualTo(44));
      expect(field.left, upload.left);
      expect(field.right, send.right);
      expect(upload.top - field.bottom, 12);
      expect(send.center.dy, upload.center.dy);
      await tester.enterText(input, '分析图片');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(vm.sent?.first['text'], '分析图片');
      expect(vm.sent?.last['path'], photo.path);
    });

    testWidgets(
      'narrow tray wraps and scrolls without moving the toolbar offscreen',
      (tester) async {
        final key = GlobalKey<RunComposerState>();
        await tester.pumpWidget(
          _wrap(RunComposer(key: key, viewModel: vm), width: 320),
        );
        await tester.runAsync(
          () => key.currentState!.addFiles([
            ...List.filled(8, photo),
            PlatformFile(name: '迁移清单.csv', size: 43008, path: photo.path),
          ]),
        );
        await tester.pump();
        final tray = find.byType(ComposerAttachments);
        expect(tester.getSize(tray).height, 138);
        final send = tester.getRect(find.byType(FilledButton));
        expect(find.text('Enter 发送 · Shift+Enter 换行'), findsNothing);
        expect(find.text('发送').hitTestable(), findsOneWidget);
        await tester.drag(tray, const Offset(0, -155));
        await tester.pumpAndSettle();
        expect(find.text('42 KB · 已就绪'), findsOneWidget);
        await tester.tap(find.byTooltip('移除附件'));
        await tester.pump();
        expect(find.text('迁移清单.csv'), findsNothing);
        expect(tester.getRect(find.byType(FilledButton)), send);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'failed attachment blocks send, remove then send remaining image',
      (tester) async {
        final key = GlobalKey<RunComposerState>();
        await tester.pumpWidget(_wrap(RunComposer(key: key, viewModel: vm)));
        await tester.runAsync(
          () => key.currentState!.addFiles([
            photo,
            PlatformFile(name: 'bad.png', size: 0),
          ]),
        );
        await tester.pump();
        expect(find.text('重试上传'), findsOneWidget);
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        await tester.tap(find.byTooltip('移除').last);
        await tester.pump();
        await tester.tap(find.text('发送'));
        await tester.pumpAndSettle();
        expect(vm.sent?.last['path'], photo.path);
        expect(vm.sent?.first['text'], '请查看我上传的图片。');
        expect(find.byType(ComposerAttachments), findsNothing);
      },
    );

    testWidgets(
      'image mode preserves the exact prompt and ordered files for one turn',
      (tester) async {
        final controller = TextEditingController();
        addTearDown(controller.dispose);
        final other = File('${dir.path}/second.png')
          ..writeAsBytesSync(File(photo.path!).readAsBytesSync());
        messenger.setMockMethodCallHandler(
          pasteboard,
          (call) async =>
              call.method == 'files' ? [photo.path, other.path] : null,
        );
        await tester.pumpWidget(
          _wrap(RunComposer(viewModel: vm, controller: controller)),
        );
        await tester.tap(find.byTooltip('添加附件或图片'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('生成图片'));
        await tester.pumpAndSettle();
        const prompt = '  combine first and second\n  keep original detail  ';
        await tester.enterText(find.byType(TextField), prompt);
        await shortcut(tester);
        await waitForPaste(tester);
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();
        expect(vm.sent?.first, {
          'type': 'text',
          'text': prompt,
          'intent': 'image.generate',
        });
        expect(vm.sent?.skip(1).map((part) => part['path']), [
          photo.path,
          other.path,
        ]);
        await tester.enterText(find.byType(TextField), '普通对话');
        await tester.tap(find.byTooltip('发送'));
        await tester.pumpAndSettle();
        expect(vm.sent?.single, {'type': 'text', 'text': '普通对话'});
      },
      variant: TargetPlatformVariant.only(TargetPlatform.macOS),
    );

    testWidgets('narrow dark composer keeps prompt and attachment menu', (
      tester,
    ) async {
      final controller = TextEditingController(text: '山间小屋');
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        _wrap(
          RunComposer(viewModel: vm, controller: controller),
          width: 300,
          dark: true,
        ),
      );
      expect(find.byTooltip('添加附件或图片'), findsOneWidget);
      expect(find.text('上传图片'), findsNothing);
      expect(find.text('添加文件附件'), findsNothing);
      await tester.longPress(find.byType(TextField));
      await tester.pumpAndSettle();
      await tester.tap(find.text('生成图片'));
      await tester.pump();
      expect(controller.text, '山间小屋');
      expect(find.text('生图直连'), findsOneWidget);
      await tester.tap(find.byTooltip('发送'));
      await tester.pumpAndSettle();
      expect(vm.sent?.single, {
        'type': 'text',
        'text': '山间小屋',
        'intent': 'image.generate',
      });
      expect(find.text('生图直连'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('image conversation', () {
    testWidgets(
      'sent images share a row, file metadata and lightbox are accessible',
      (tester) async {
        await tester.pumpWidget(
          _wrap(
            AgUiUserBubble(
              text: '分析图片',
              timeLabel: '18:01',
              attachments: [
                MessageAttachment(
                  name: 'a.png',
                  path: photo.path,
                  isImage: true,
                ),
                MessageAttachment(
                  name: 'b.png',
                  path: Uri.file(photo.path!).toString(),
                  isImage: true,
                ),
                const MessageAttachment(name: '清理策略.md', sizeLabel: '18 KB'),
              ],
            ),
          ),
        );
        final images = find.byType(RunImageTile);
        expect(images, findsNWidgets(2));
        expect(
          tester.getTopLeft(images.first).dy,
          tester.getTopLeft(images.last).dy,
        );
        expect(tester.getSize(images.first).height, 128);
        expect(find.text('18 KB'), findsOneWidget);
        await tester.tap(images.last);
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(find.textContaining('b.png'), findsOneWidget);
        await tester.tap(find.byTooltip('关闭预览'));
        await tester.pumpAndSettle();
        expect(find.byType(InteractiveViewer), findsNothing);
      },
    );

    void emit(String type, Map<String, dynamic> payload) {
      final n = vm.timeline.events.length + 1;
      vm.timeline = const EventReducer().reduceTimeline(
        vm.timeline,
        ZoraEvent(
          eventId: 'e$n',
          runId: 'r',
          type: type,
          seq: n,
          createdAt: n,
          source: 'tool',
          scope: 'local',
          payload: payload,
        ),
      )!;
    }

    testWidgets('cancelled turns do not leave image generation spinning', (
      tester,
    ) async {
      emit('run.started', {'status': 'running'});
      emit('tool.requested', {
        'tool_call_id': 'gen',
        'tool_name': 'image.generate',
      });
      emit('tool.started', {'tool_call_id': 'gen'});
      emit('run.cancelled', {'status': 'cancelled'});
      await tester.pumpWidget(
        _wrap(RunTimeline(viewModel: vm, filterThreadId: 'r')),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.textContaining('任务已取消'), findsOneWidget);
    });

    testWidgets('progress uses only reported values', (tester) async {
      Widget progress(double? value) => _wrap(
        AgUiToolCallCard(
          step: ProcessStep(
            id: 'gen',
            kind: ProcessStepKind.tool,
            status: ProcessStepStatus.running,
            title: 'image.generate',
            toolName: 'image.generate',
            createdAt: 1,
            progress: value,
          ),
        ),
      );
      await tester.pumpWidget(progress(null));
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        isNull,
      );
      await tester.pumpWidget(progress(.43));
      expect(find.text('43%'), findsOneWidget);
    });

    testWidgets(
      'generated image stays visible after completing and collapsing tool steps',
      (tester) async {
        emit('run.started', {'status': 'running'});
        emit('tool.requested', {
          'tool_call_id': 'one',
          'tool_name': 'file.read',
        });
        emit('tool.completed', {
          'tool_call_id': 'one',
          'result': {'ok': true},
        });
        emit('tool.requested', {
          'tool_call_id': 'gen',
          'tool_name': 'image.generate',
        });
        emit('tool.completed', {
          'tool_call_id': 'gen',
          'result': {
            'ok': true,
            'width': 1,
            'height': 1,
            'path': photo.path,
            'bytes': 2048,
            'model': 'test-model',
          },
        });
        emit('run.completed', {'status': 'completed'});
        await tester.pumpWidget(
          _wrap(
            RunTimeline(viewModel: vm, filterThreadId: 'r'),
            width: 330,
            dark: true,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('执行过程 · 1 步'), findsOneWidget);
        expect(find.text('poster.PNG'), findsNothing);
        expect(find.text('1×1 · 2 KB · test-model'), findsNothing);
        expect(find.byTooltip('保存原图'), findsNothing);
        await tester.tap(find.byType(RunImageTile));
        await tester.pumpAndSettle();
        expect(
          find.text('poster.PNG · 1×1 · 2 KB · test-model'),
          findsOneWidget,
        );
        expect(find.byTooltip('保存原图').hitTestable(), findsOneWidget);
        expect(find.byType(InteractiveViewer), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  });
}
