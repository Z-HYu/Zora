import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_web_host/zora_web_host.dart';

import 'fakes.dart';

void main() {
  testWidgets('a failed load uses the host retry label and can be retried', (
    tester,
  ) async {
    final repo = FakeRepository()..hold = true;
    final manager = WebViewManager(repository: repo);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: WebViewHost(
            manager: manager,
            retryLabel: 'Try loading again',
            viewBuilder: (_) => const SizedBox.shrink(),
          ),
        ),
      ),
    );
    manager.open(page('A'));
    await tester.pump();
    repo.created.single.loading!.completeError(StateError('offline'));
    await tester.pumpAndSettle();
    expect(find.text('Try loading again'), findsOneWidget);
    repo.hold = false;
    await tester.tap(find.text('Try loading again'));
    await tester.pumpAndSettle();
    expect(manager.statusOf('A'), WebViewStatus.active);
    await tester.pumpWidget(const SizedBox.shrink());
    manager.dispose();
  });

  testWidgets('reordering and trimming preserve the mounted active view', (
    tester,
  ) async {
    final repo = FakeRepository();
    final manager = WebViewManager(repository: repo);
    await tester.pumpWidget(
      MaterialApp(
        home: WebViewHost(
          manager: manager,
          viewBuilder: (instance) =>
              Text((instance as FakeInstance).loads.last),
        ),
      ),
    );
    manager.open(page('A'));
    await tester.pumpAndSettle();
    final element = tester.element(find.text('<p>A'));
    manager.open(page('B'));
    await tester.pumpAndSettle();
    expect(find.text('<p>A'), findsNothing);
    expect(find.text('<p>B'), findsOneWidget);
    manager.activate('A');
    await tester.pumpAndSettle();
    expect(tester.element(find.text('<p>A')), same(element));
    tester.binding.handleMemoryPressure();
    await tester.pumpAndSettle();
    expect(tester.element(find.text('<p>A')), same(element));
    expect(manager.residentIds, ['A']);
    await tester.pumpWidget(const SizedBox());
    manager.dispose();
  });
}
