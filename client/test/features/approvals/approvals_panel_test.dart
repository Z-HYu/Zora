import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/features/approvals/widgets/approvals_panel.dart';
import 'package:zora_flutter/theme.dart';

void main() {
  testWidgets('ApprovalsPanel shows empty state', (tester) async {
    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        home: Scaffold(
          body: ApprovalsPanel(approvals: const [], onResolve: (_, _) {}),
        ),
      ),
    );

    expect(find.textContaining('没有待处理审批'), findsOneWidget);
  });

  testWidgets('English approval labels preserve details and decision codes', (
    tester,
  ) async {
    String? decision;
    await tester.pumpWidget(
      ShadApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ZoraTheme.lightTheme,
        home: Scaffold(
          body: ApprovalsPanel(
            approvals: const [
              {
                'id': 'approval',
                'details': {'path': '/tmp/我的文件'},
              },
            ],
            onResolve: (_, value) => decision = value,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pending approvals (1)'), findsOneWidget);
    expect(find.text('Action requires approval'), findsOneWidget);
    expect(find.text('/tmp/我的文件'), findsOneWidget);
    await tester.tap(find.text('Reject'));
    expect(decision, 'denied');
  });

  testWidgets('ApprovalsPanel lists item and fires resolve', (tester) async {
    String? resolvedId;
    String? decision;

    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        home: Scaffold(
          body: ApprovalsPanel(
            approvals: [
              {
                'id': 'appr_1',
                'runId': 'run_1',
                'summary': 'Agent 计划执行工具 shell.run',
                'details': {'command': 'echo hi'},
              },
            ],
            onResolve: (id, d) {
              resolvedId = id;
              decision = d;
            },
          ),
        ),
      ),
    );

    expect(find.textContaining('shell.run'), findsOneWidget);
    expect(find.text('echo hi'), findsOneWidget);

    await tester.tap(find.text('批准'));
    await tester.pump();

    expect(resolvedId, 'appr_1');
    expect(decision, 'approved');
  });
}
