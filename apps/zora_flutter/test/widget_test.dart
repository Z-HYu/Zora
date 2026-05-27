import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/main.dart';
import 'package:zora_flutter/src/rust/frb_generated.dart';

class MockRustLibApi extends RustLibApi {
  @override
  Future<String> crateApiZoraCoreVersion() async {
    return '0.1.0-mock';
  }
}

void main() {
  setUpAll(() {
    RustLib.initMock(api: MockRustLibApi());
  });

  testWidgets('Zora welcome message smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const MyApp());

    // Verify that the welcome message is present.
    expect(find.text('Welcome to Zora Node'), findsOneWidget);
  });
}
