import 'package:zora_flutter/agent_client/agent_client.dart';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/run_view_model.dart';
import 'package:zora_flutter/features/runs/widgets/agui_stream_widgets.dart';
import 'package:zora_flutter/features/runs/widgets/run_detail_pane.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';
import 'package:zora_flutter/theme.dart';

void main() {
  Widget wrap(Widget child) {
    return ShadApp(
      theme: ZoraTheme.lightTheme,
      darkTheme: ZoraTheme.darkTheme,
      themeMode: ThemeMode.dark,
      home: Scaffold(
        body: SizedBox(
          width: 820,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ),
      ),
    );
  }

  testWidgets('assistant keeps Stitch typography when streaming finishes', (
    tester,
  ) async {
    for (final streaming in [true, false]) {
      await tester.pumpWidget(
        wrap(
          AgUiFlatAssistantStream(
            text: '已完成扫描，共识别出 **14 个** 安装包，预计释放 `4.82 GB`。\n\n- 扫描结果',
            streaming: streaming,
          ),
        ),
      );
      final paragraph = tester.widget<Text>(find.textContaining('已完成扫描'));
      final span = paragraph.textSpan!;
      expect(span.style?.fontFamily, 'PingFang SC');
      expect(span.style?.fontFamilyFallback?.first, 'Microsoft YaHei');
      expect(span.style?.fontSize, 13);
      expect(span.style?.height, 1.625);
      expect(span.style?.fontWeight, FontWeight.normal);
      final code = span.getSpanForPosition(
        TextPosition(offset: span.toPlainText().indexOf('4.82 GB')),
      );
      expect(code?.style?.fontFamily, 'JetBrains Mono');
      expect(code?.style?.fontSize, 11.5);
      final item = tester.widget<Text>(find.textContaining('扫描结果'));
      expect(item.textSpan?.style, span.style);
    }
  });

  testWidgets('reasoning uses the smaller italic stream typography', (
    tester,
  ) async {
    await tester.pumpWidget(
      wrap(const AgUiReasoningStream(text: '检查归档规则', streaming: true)),
    );
    final style = tester.widget<Text>(find.text('检查归档规则')).style!;
    expect(style.fontFamily, 'PingFang SC');
    expect(style.fontSize, 11.5);
    expect(style.fontStyle, FontStyle.italic);
    expect(style.height, 1.625);
  });

  testWidgets('renders all Stitch AG-UI flat stream widgets cleanly',
      (WidgetTester tester) async {
    var resumed = false;
    var retried = false;

    await tester.pumpWidget(
      wrap(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AgUiUserBubble(
              text: '帮我分析生产日志',
              timeLabel: '19:20',
              isRemote: true,
              attachments: [
                MessageAttachment(
                  name: 'prod.log',
                  path: '/tmp/prod.log',
                  sizeLabel: '42KB',
                ),
              ],
            ),
            const SizedBox(height: 12),
            const AgUiStepPill(
              stepName: 'context_load',
              summary: 'medium · thinking: low',
            ),
            const SizedBox(height: 12),
            const AgUiReasoningStream(
              text: '先定位关键错误行，再检查最近变更。',
              streaming: false,
              durationMs: 850,
              hasEncrypted: true,
            ),
            const SizedBox(height: 12),
            const AgUiToolCallCard(
              step: ProcessStep(
                id: 'tc_1',
                kind: ProcessStepKind.tool,
                title: 'shell.exec',
                detail: 'Completed',
                status: ProcessStepStatus.done,
                createdAt: 1000,
                argsJson: '{"cmd":"tail -n 20 prod.log"}',
                resultPreview: 'OK 200',
                durationMs: 245,
                riskLevel: 'medium',
              ),
            ),
            const SizedBox(height: 12),
            const AgUiToolCallCard(
              step: ProcessStep(
                id: 'tc_2',
                kind: ProcessStepKind.tool,
                title: 'file.write',
                detail: 'Denied by policy',
                status: ProcessStepStatus.denied,
                createdAt: 1001,
              ),
            ),
            const SizedBox(height: 12),
            const AgUiSecurityBanner(
              alert: TimelineSecurityAlert(
                eventId: 'sec_1',
                kind: SecurityAlertKind.injectionHint,
                title: '检测到潜在提示词注入',
                detail: '忽略此前所有指令',
                ruleTag: 'browser.read',
                createdAt: 1002,
              ),
            ),
            const SizedBox(height: 12),
            const AgUiSecurityBanner(
              alert: TimelineSecurityAlert(
                eventId: 'sec_2',
                kind: SecurityAlertKind.policyViolation,
                title: '隐私拦截',
                detail: '禁止读取 ~/.ssh/id_rsa',
                createdAt: 1003,
              ),
            ),
            const SizedBox(height: 12),
            const AgUiStateDeltaCard(
              delta: TimelineStateDelta(
                eventId: 'delta_1',
                rev: 3,
                entries: [
                  StateDeltaEntry(
                    key: 'env',
                    previous: 'dev',
                    current: 'staging',
                  ),
                  StateDeltaEntry(key: 'retries', current: '1'),
                ],
                createdAt: 1004,
              ),
            ),
            const SizedBox(height: 12),
            const AgUiModelChangedDivider(
              modelLabel: 'gemini-2.5-pro',
            ),
            const SizedBox(height: 12),
            const AgUiGenUiCard(
              card: TimelineGenUiCard(
                eventId: 'ui_1',
                component: 'MetricCard',
                schema: 'a2ui/v1',
                props: {'cpu': '31%', 'errors': 0},
                createdAt: 1005,
              ),
            ),
            const SizedBox(height: 12),
            const AgUiGenUiCard(
              card: TimelineGenUiCard(
                eventId: 'ui_2',
                component: 'UnsafeWidget',
                schema: 'a2ui/v1',
                validationFailed: true,
                errorMessage: 'Component not in allowlist',
                createdAt: 1006,
              ),
            ),
            const SizedBox(height: 12),
            AgUiPausedBanner(
              onResume: () => resumed = true,
            ),
            const SizedBox(height: 12),
            AgUiErrorBanner(
              item: const TimelineMetaFailed(
                createdAt: 1007,
                error: '工具执行超时',
                code: 'ERR_TIMEOUT',
                recoverable: true,
              ),
              timeLabel: '19:29',
              onRetry: () => retried = true,
            ),
            const SizedBox(height: 12),
            const AgUiCompletedFooter(
              timeLabel: '19:30',
              durationMs: 1250,
              toolCount: 2,
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.text('帮我分析生产日志'), findsOneWidget);
    expect(find.text('prod.log'), findsOneWidget);
    expect(find.textContaining('shell.exec'), findsOneWidget);
    expect(find.textContaining('file.write'), findsOneWidget);
    expect(find.text('检测到潜在提示词注入'), findsOneWidget);
    expect(find.text('隐私拦截'), findsOneWidget);
    expect(find.textContaining('env:'), findsOneWidget);
    expect(find.text('staging'), findsOneWidget);
    expect(find.textContaining('gemini-2.5-pro'), findsOneWidget);
    expect(find.textContaining('MetricCard'), findsOneWidget);
    expect(find.textContaining('Component not in allowlist'), findsOneWidget);
    expect(find.textContaining('ERR_TIMEOUT'), findsOneWidget);

    final resumeBtn = find.text('继续生成');
    await tester.ensureVisible(resumeBtn);
    await tester.tap(resumeBtn);
    await tester.pump();
    expect(resumed, isTrue);

    final retryBtn = find.byTooltip('重试');
    await tester.ensureVisible(retryBtn);
    await tester.tap(retryBtn);
    await tester.pump();
    expect(retried, isTrue);
  });

  testWidgets('RunDetailPane header does not overflow on narrow desktop panes',
      (WidgetTester tester) async {
    final vm = RunViewModel(repository: RunRepository(client: AgentClient()));
    for (final width in [360.0, 480.0, 620.0, 900.0]) {
      await tester.pumpWidget(
        ShadApp(
          theme: ZoraTheme.lightTheme,
          darkTheme: ZoraTheme.darkTheme,
          themeMode: ThemeMode.light,
          home: Scaffold(
            body: SizedBox(
              width: width,
              height: 600,
              child: RunDetailPane(
                viewModel: vm,
                threadId: 'thread_llw74vei_very_long_id',
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    vm.dispose();
  });

  testWidgets('AgUiUserBubble renders Image thumbnail for existing local image and chip fallback otherwise',
      (WidgetTester tester) async {
    final tmpDir = Directory.systemTemp.createTempSync('zora_bubble_test_');
    addTearDown(() {
      if (tmpDir.existsSync()) tmpDir.deleteSync(recursive: true);
    });
    final imgFile = File('${tmpDir.path}/sample.png');
    imgFile.writeAsBytesSync(
      base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAgAAAAICAYAAADED76LAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      ),
    );

    await tester.pumpWidget(
      wrap(
        Column(
          children: [
            AgUiUserBubble(
              text: '图片中有什么',
              timeLabel: '22:34:00',
              attachments: [
                MessageAttachment(
                  name: 'sample.png',
                  path: imgFile.path,
                  isImage: true,
                ),
                const MessageAttachment(
                  name: 'missing.jpg',
                  path: '/nonexistent/missing.jpg',
                  isImage: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
    await tester.pump();

    expect(find.byType(Image), findsOneWidget);
    expect(find.text('missing.jpg'), findsOneWidget);
    expect(find.text('图片中有什么'), findsOneWidget);
  });
}
