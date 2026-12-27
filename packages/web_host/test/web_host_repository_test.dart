import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:zora_web_host/zora_web_host.dart';

import 'fakes.dart';

void main() {
  test('prewarm is opt-in, single use and never reuses a bound page', () async {
    final repo = FakeRepository();
    final manager = WebViewManager(repository: repo);
    addTearDown(manager.dispose);
    expect(repo.created, isEmpty);
    expect(await manager.prewarm(), isTrue);
    expect(await manager.prewarm(), isFalse);
    manager.open(page('A'));
    expect(repo.created.single.loads, ['', '<p>A']);
    expect(manager.hasSpare, isFalse);
    manager.open(page('B'));
    expect(repo.created.last.loads, ['<p>B']);
    expect(await manager.prewarm(), isFalse);
    await Future<void>.delayed(Duration.zero);
  });

  test('opening never waits for an unfinished spare', () async {
    final repo = FakeRepository()..hold = true;
    final manager = WebViewManager(repository: repo);
    addTearDown(manager.dispose);
    final warming = manager.prewarm();
    repo.hold = false;
    manager.open(page('A'));
    repo.created.first.loading!.complete();
    expect(await warming, isFalse);
    expect(repo.created.first.disposals, 1);
    expect(manager.instanceFor('A'), same(repo.created.last));
  });

  test('memory pressure disposes unused spare', () async {
    final repo = FakeRepository();
    final manager = WebViewManager(repository: repo);
    addTearDown(manager.dispose);
    await manager.prewarm();
    await manager.trimMemory();
    expect(manager.hasSpare, isFalse);
    expect(repo.created.single.disposals, 1);
  });

  test('unsupported backend fails without silently loading another page', () {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      final manager = WebViewManager();
      manager.open(page('A'));
      expect(manager.statusOf('A'), WebViewStatus.failed);
      expect(manager.errorFor('A'), isA<UnsupportedError>());
      manager.dispose();
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
