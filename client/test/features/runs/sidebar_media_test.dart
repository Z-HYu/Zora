import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/media_input.dart';
import 'package:zora_flutter/features/runs/run_media.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late RunTimelineState state;
  setUp(() => state = const RunTimelineState());

  void emit(String type, Map<String, dynamic> payload) {
    final n = state.events.length + 1;
    state = const EventReducer().reduceTimeline(
      state,
      ZoraEvent(
        eventId: 'e$n',
        type: type,
        seq: n,
        runId: 'r',
        createdAt: n,
        source: 'system',
        scope: 'local',
        payload: payload,
      ),
    )!;
  }

  test(
    'matches chat attachments, image batches and screenshots, not arbitrary tool paths',
    () {
      emit('run.started', {});
      emit('message.started', {
        'message_id': 'm',
        'role': 'user',
        'attachments': [
          {
            'uri': Uri.file('/tmp/user input.png').toString(),
            'kind': 'image',
            'name': 'photo.png',
          },
          {'path': '/tmp/user input.png', 'kind': 'image'},
          {'path': '/tmp/plan.md', 'kind': 'file', 'size': 1024},
          {
            'path': 'https://example.com/remote.png',
            'name': 'remote.png',
            'kind': 'image',
          },
        ],
      });
      emit('tool.requested', {'tool_call_id': 'f', 'tool_name': 'file.read'});
      emit('tool.completed', {
        'tool_call_id': 'f',
        'result': {'path': '/tmp/log'},
      });
      emit('tool.requested', {
        'tool_call_id': 'g',
        'tool_name': 'image.generate',
      });
      emit('tool.completed', {
        'tool_call_id': 'g',
        'result': {
          'images': [
            {
              'path': '/tmp/gen.png',
              'width': 800,
              'height': 600,
              'bytes': 2048,
            },
            {'path': '/tmp/gen2.png'},
          ],
        },
      });
      emit('tool.requested', {
        'tool_call_id': 's',
        'tool_name': 'screen.capture',
      });
      emit('tool.completed', {
        'tool_call_id': 's',
        'result': {'path': '/tmp/screen.png'},
      });
      emit('run.completed', {});
      final media = RunMedia.fromTimeline(state);
      expect(media.images.map((i) => i.name), [
        'photo.png',
        'gen.png',
        'gen2.png',
        'screen.png',
      ]);
      expect(media.images[1].dimensions, '800×600');
      expect(media.images[1].size, '2 KB');
      expect(media.files.map((f) => f.name), ['plan.md', 'remote.png']);
      expect(media.files.last.path, isNull);
      expect(media.generating, isNull);
    },
  );

  test('skips unrelated streaming deltas and clears cancelled progress', () {
    emit('run.started', {});
    emit('tool.requested', {
      'tool_call_id': 'g',
      'tool_name': 'image.generate',
    });
    emit('tool.progress', {'tool_call_id': 'g', 'progress': 0.45});
    expect(RunMedia.fromTimeline(state).generating?.progress, 0.45);
    final before = state;
    emit('message.delta', {'message_id': 'a', 'delta': 'text'});
    emit('reasoning.message.delta', {'message_id': 'b', 'delta': 'reason'});
    expect(RunMedia.changed(before, state), isFalse);
    emit('run.cancelled', {});
    expect(RunMedia.changed(before, state), isTrue);
    expect(RunMedia.fromTimeline(state).generating, isNull);
    expect(RunMedia.changed(state, const RunTimelineState()), isTrue);
  });

  test('drop skips folders, missing files and duplicates', () async {
    final file = File('pubspec.yaml').absolute;
    final files = await MediaInput.fromPaths([
      file.path,
      file.uri.toString(),
      file.parent.path,
      '${file.path}.missing',
      'data:image/png;base64,AAAA',
    ]);
    expect(files.single.path, file.path);
    expect(files.single.size, file.lengthSync());
  });

  test('clipboard images are staged for the path-based composer', () async {
    if (Platform.isWindows) return; // Native plugin returns a path on Windows.
    final bytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    const channel = MethodChannel('pasteboard');
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => call.method == 'image' ? bytes : [],
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final file = (await MediaInput.paste()).single;
    final staged = File(file.path!);
    addTearDown(() => staged.parent.delete(recursive: true));
    expect(file.extension, 'png');
    expect(await staged.readAsBytes(), bytes);
  });
}
