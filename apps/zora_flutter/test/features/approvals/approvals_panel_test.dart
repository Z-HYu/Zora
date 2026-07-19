import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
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
          body: ApprovalsPanel(
            approvals: const [],
            onResolve: (_, __) {},
          ),
        ),
      ),
    );

    expect(find.textContaining('没有待处理审批'), findsOneWidget);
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
