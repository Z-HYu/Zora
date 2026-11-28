import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:zora_flutter/features/security/security_panel.dart';
import 'package:zora_flutter/theme.dart';

void main() {
  testWidgets('security panel shows kill switch and export', (tester) async {
    var kill = false;
    var exported = false;
    await tester.pumpWidget(
      ShadApp(
        theme: ZoraTheme.lightTheme,
        darkTheme: ZoraTheme.darkTheme,
        home: Scaffold(
          body: SecurityPanel(
            killEngaged: false,
            denylist: const ['shell.run'],
            onToggleKill: (value) => kill = value,
            onExport: () => exported = true,
          ),
        ),
      ),
    );

    expect(find.text('全局 Kill Switch'), findsOneWidget);
    expect(find.textContaining('拒绝列表：shell.run'), findsOneWidget);
    await tester.tap(find.text('导出审计 JSON'));
    expect(exported, isTrue);

    await tester.tap(find.byType(ShadSwitch));
    await tester.pump();
    expect(kill, isTrue);
  });
}
