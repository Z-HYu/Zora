import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/main.dart';

void main() {
  testWidgets('Zora app shell render test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify that the desktop layout starts on default screen size (800x600)
    expect(find.text('Zora Node Status'), findsOneWidget);
  });
}
