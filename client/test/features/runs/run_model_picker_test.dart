import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/features/runs/run_providers.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/agent_client/models.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/widgets/run_composer.dart';
import 'package:zora_flutter/features/runs/widgets/run_detail_pane.dart';
import 'package:zora_flutter/theme.dart';
import 'package:zora_flutter/ui/components/fields.dart';

import '../../support/fake_agent_transport.dart';
import '../../support/test_run_actions.dart';

class _Repository extends RunRepository {
  _Repository(FakeAgentTransport transport) : super(client: transport);

  String? sentModel;
  String? sentRun;
  String? cancelledRun;

  @override
  Future<bool> cancelRun(String runId, {String? commandId}) async {
    cancelledRun = runId;
    return true;
  }

  @override
  Future<bool> createRun(
    String prompt, {
    required String runId,
    required String threadId,
    String? commandId,
    List<Map<String, dynamic>>? input,
    String? modelId,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) async {
    sentRun = runId;
    sentModel = modelId;
    return true;
  }
}

class _ModelPickerViewModel extends TestRunActions {
  _ModelPickerViewModel({
    required super.repository,
    required FakeAgentTransport transport,
  }) : super(transport: transport) {
    transport.emit(
      ZoraEvent(
        eventId: 'catalog',
        type: 'model.list_response',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {'models': models},
      ),
    );
  }

  String? pinned;
  @override
  bool get supportsSkillSelection => true;

  @override
  List<Map<String, dynamic>> get threads => [
    {'id': 'thread', 'active_run_id': 'run', 'title': '测试', 'model_id': pinned},
    ...super.threads,
  ];

  @override
  List<Map<String, dynamic>> get models => const [
    {
      'id': 'endpoint-a',
      'name': 'DeepSeek',
      'modelId': 'deepseek-chat',
      'isActive': 1,
    },
    {'id': 'endpoint-b', 'name': 'DeepSeek', 'model_id': 'deepseek-reasoner'},
    {'id': 'legacy', 'name': '本地模型', 'modelId': '  '},
  ];

  @override
  void setRunModel(String runId, String modelId) {
    expect(runId, 'run');
    pinned = modelId;
    container.read(runProjectionProvider.notifier).selectDraftModel(modelId);
  }
}

void main() {
  late FakeAgentTransport transport;
  setUp(() => transport = FakeAgentTransport()..connect());
  tearDown(() => transport.dispose());

  Widget app(TestRunActions vm, {double width = 780}) => ShadApp(
    theme: ZoraTheme.lightTheme,
    home: Scaffold(
      body: Align(
        alignment: Alignment.bottomCenter,
        child: SizedBox(
          width: width,
          child: vm.wrap(
            Consumer(
              builder: (_, ref, _) {
                ref.watch(runProjectionProvider);
                return RunComposer(actions: vm);
              },
            ),
          ),
        ),
      ),
    ),
  );

  final picker = find.byType(ZoraSelect<String>);

  testWidgets('send and Enter wait for history without losing the draft', (
    tester,
  ) async {
    final vm = TestRunActions(transport: transport)
      ..start()
      ..selectThread('t');
    addTearDown(vm.dispose);
    await tester.pumpWidget(app(vm));
    await tester.enterText(find.byType(TextField), '草稿');
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(find.text('草稿'), findsOneWidget);
    expect(transport.lastCreate, isNull);
    transport.emit(
      ZoraEvent(
        eventId: 'history',
        type: 'thread.messages_response',
        seq: 0,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        payload: {
          'command_id': transport.messageCommandIds['t'],
          'thread_id': 't',
          'messages': [],
          'has_more': false,
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(transport.lastCreate, isNull);
    await tester.tap(find.text('发送'));
    await tester.pumpAndSettle();
    expect(transport.lastCreate?['prompt'], '草稿');
    expect(transport.lastCreate?['threadId'], 't');
    await tester.pumpWidget(const SizedBox.shrink());
    vm.dispose();
  });

  testWidgets(
    'compact picker is left of Send and switches an existing run by endpoint ID',
    (tester) async {
      final vm = _ModelPickerViewModel(
        transport: transport,
        repository: _Repository(transport),
      )..selectThread('thread');
      addTearDown(vm.dispose);
      await tester.pumpWidget(
        ShadApp(
          theme: ZoraTheme.lightTheme,
          home: Scaffold(
            body: vm.wrap(const RunDetailPane(threadId: 'thread')),
          ),
        ),
      );
      expect(picker, findsNothing);
      for (final width in [320.0, 430.0, 460.0, 660.0, 780.0]) {
        await tester.pumpWidget(app(vm, width: width));
        await tester.pump();
        final select = tester.getRect(picker);
        final send = tester.getRect(find.byType(FilledButton));
        expect(select.height, lessThanOrEqualTo(32));
        expect(select.center.dy, closeTo(send.center.dy, 1));
        expect(send.left - select.right, closeTo(8, 1));
        expect(tester.takeException(), isNull);
      }
      expect(find.text('deepseek-chat'), findsOneWidget);
      expect(find.text('默认'), findsOneWidget);
      await tester.tap(find.text('deepseek-chat'));
      await tester.pumpAndSettle();
      expect(find.text('DeepSeek'), findsNothing);
      expect(find.text('deepseek-chat'), findsNWidgets(2));
      expect(find.text('deepseek-reasoner'), findsOneWidget);
      expect(find.text('本地模型'), findsOneWidget);
      expect(
        tester.getRect(find.byType(MenuItemButton).last).bottom,
        lessThanOrEqualTo(tester.getRect(picker).top),
      );
      await tester.tap(find.text('deepseek-reasoner'));
      await tester.pumpAndSettle();
      expect(vm.pinned, 'endpoint-b');
      expect(find.text('deepseek-reasoner'), findsOneWidget);
      expect(find.text('deepseek-chat'), findsNothing);
      expect(find.text('默认'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      vm.dispose();
    },
  );

  testWidgets(
    'first send uses the draft model and leaves the next new chat on its default',
    (tester) async {
      final repo = _Repository(transport);
      final vm = _ModelPickerViewModel(transport: transport, repository: repo)
        ..start();
      addTearDown(vm.dispose);
      await tester.pumpWidget(app(vm, width: 320));
      await tester.enterText(find.byType(TextField), '你好');
      await tester.tap(find.text('deepseek-chat'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('deepseek-reasoner'));
      await tester.pumpAndSettle();
      expect(vm.activeRunId, isNull);
      expect(vm.pinned, isNull);
      expect(find.text('你好'), findsOneWidget);
      await tester.tap(find.text('发送'));
      await tester.pumpAndSettle();
      expect(repo.sentModel, 'endpoint-b');
      expect(repo.sentRun, isNotNull);
      expect(repo.sentRun, vm.activeRunId);
      expect(repo.sentRun, isNot(vm.selectedThreadId));
      expect(find.text('停止'), findsNothing);
      transport.emit(
        ZoraEvent(
          eventId: 'started',
          type: 'run.started',
          runId: repo.sentRun,
          threadId: vm.selectedThreadId,
          runSeq: 1,
          seq: 1,
          createdAt: 1,
          source: 'agent',
          scope: 'local',
          payload: const {},
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('停止'));
      await tester.pump();
      expect(repo.cancelledRun, repo.sentRun);
      expect(find.text('deepseek-reasoner'), findsOneWidget);
      vm.selectThread(null);
      await tester.pumpAndSettle();
      expect(find.text('deepseek-chat'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      vm.dispose();
    },
  );
}
