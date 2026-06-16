import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/main.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Can render app shell', (WidgetTester tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.text('本地节点状态: 正常运行 (127.0.0.1)'), findsOneWidget);
  });
}
