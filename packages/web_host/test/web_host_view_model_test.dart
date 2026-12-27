import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_web_host/zora_web_host.dart';

import 'fakes.dart';

Future<void> flush() => Future<void>.delayed(Duration.zero);

void main() {
  late FakeRepository repo;
  late WebViewManager manager;
  setUp(() {
    repo = FakeRepository();
    manager = WebViewManager(repository: repo, maxResident: 2);
  });
  tearDown(() => manager.dispose());

  test(
    'deduplicates loading, late completion cannot steal selection',
    () async {
      repo.hold = true;
      manager.open(page('A'));
      manager.open(page('A'));
      manager.open(page('B'));
      expect(repo.created, hasLength(2));
      repo.created.last.loading!.complete();
      repo.created.first.loading!.complete();
      await flush();
      expect(manager.statusOf('B'), WebViewStatus.active);
      expect(manager.statusOf('A'), WebViewStatus.suspended);
      expect(repo.created.first.visibility, [false]);
      manager.activate('A');
      expect(repo.created.first.visibility, [false, true]);
      expect(repo.created.last.visibility, [true, false]);
      expect(repo.created, hasLength(2));
    },
  );

  test(
    'workspace ID cannot be rebound to a second plugin or document',
    () async {
      manager.open(page('A'));
      expect(
        () => manager.open((
          workspaceId: 'A',
          pluginId: 'other',
          documentId: 'X',
          html: 'bad',
        )),
        throwsStateError,
      );
      expect(repo.created, hasLength(1));
      await flush();
    },
  );

  test(
    'LRU evicts the least recently activated instance, restores state',
    () async {
      for (final id in ['A', 'B', 'A', 'C']) {
        manager.open(page(id));
        await flush();
      }
      expect(manager.residentIds, ['A', 'C']);
      expect(repo.created[1].disposals, 1);
      expect(manager.statusOf('B'), WebViewStatus.evicted);
      manager.activate('B');
      await flush();
      expect(repo.created.last.restored, 'scroll=50');
      expect(manager.residentIds, ['C', 'B']);
      expect(await manager.evict('B'), isFalse);
    },
  );

  test('dirty document is protected even on close, trim and reload', () async {
    manager.open(page('A'));
    await flush();
    manager.setDirty('A', true);
    expect(await manager.reload('A'), isFalse);
    expect(await manager.close('A'), isFalse);
    manager.open(page('B'));
    manager.open(page('C'));
    await flush();
    await manager.trimMemory();
    expect(manager.residentIds, ['A', 'C']);
    manager.setDirty('A', false);
    await manager.trimMemory();
    expect(manager.residentIds, ['C']);
  });

  test('failed checkpoint skips victim and tries the next candidate', () async {
    manager.open(page('A'));
    await flush();
    repo.created.first.snapshot = null;
    manager.open(page('B'));
    await flush();
    manager.open(page('C'));
    await flush();
    expect(manager.residentIds, ['A', 'C']);
    expect(await manager.close('A'), isFalse);
  });

  test('reactivation invalidates pending eviction', () async {
    manager.open(page('A'));
    await flush();
    final a = repo.created.first;
    a.saving = Completer();
    manager.suspend();
    final release = manager.evict('A');
    manager.activate('A');
    a.saving!.complete('stale');
    expect(await release, isFalse);
    expect(manager.instanceFor('A'), same(a));
    expect(a.disposals, 0);
  });

  test('old load failure after close and reopen is ignored', () async {
    repo.hold = true;
    manager.open(page('A'));
    expect(await manager.close('A'), isTrue);
    repo.hold = false;
    manager.open(page('A'));
    repo.created.first.loading!.completeError(StateError('old'));
    await flush();
    expect(manager.errorFor('A'), isNull);
    expect(manager.statusOf('A'), WebViewStatus.active);
    expect(repo.created.first.disposals, 1);
  });

  testWidgets('load timeout releases native handle, retry creates a new one', (
    tester,
  ) async {
    repo.hold = true;
    manager.open(page('A'));
    await tester.pump(manager.loadTimeout);
    expect(manager.statusOf('A'), WebViewStatus.failed);
    expect(repo.created.first.disposals, 1);
    repo.hold = false;
    manager.activate('A');
    await tester.pump();
    expect(manager.statusOf('A'), WebViewStatus.active);
    repo.created.first.loading!.complete();
    await tester.pump();
    expect(manager.instanceFor('A'), same(repo.created.last));
  });

  testWidgets('idle timeout, background trim and foreground recreation', (
    tester,
  ) async {
    manager.open(page('A'));
    await tester.pump();
    manager.open(page('B'));
    await tester.pump(manager.idleTimeout);
    expect(manager.residentIds, ['B']);
    manager.setForeground(false);
    await manager.trimMemory();
    expect(manager.residentIds, isEmpty);
    manager.setForeground(true);
    await tester.pump();
    expect(manager.statusOf('B'), WebViewStatus.active);
    expect(repo.created.last.restored, 'scroll=50');
    manager.dispose();
  });

  test('dispose cancels pending operations and is idempotent', () async {
    repo.hold = true;
    manager.open(page('A'));
    manager.dispose();
    manager.dispose();
    repo.created.single.loading!.complete();
    await flush();
    expect(repo.created.single.disposals, 1);
    expect(manager.residentIds, isEmpty);
    expect(() => manager.open(page('B')), throwsStateError);
  });

  test(
    'renderer termination is scoped to one instance, retry is safe',
    () async {
      manager.open(page('A'));
      await flush();
      final crash = repo.created.single.onTerminated!;
      crash();
      expect(manager.statusOf('A'), WebViewStatus.failed);
      manager.activate('A');
      await flush();
      crash();
      expect(manager.statusOf('A'), WebViewStatus.active);
      expect(repo.created.first.disposals, 1);
    },
  );

  test('rapid switching converges to the configured budget', () async {
    for (var i = 0; i < 100; i++) {
      manager.open(page('page-$i'));
      expect(manager.residentIds.length, lessThanOrEqualTo(2));
    }
    await flush();
    expect(manager.residentIds, ['page-98', 'page-99']);
    expect(manager.statusOf('page-99'), WebViewStatus.active);
    expect(repo.created.where((e) => e.disposals == 1), hasLength(98));
  });

  test(
    'reload keeps the checkpoint but replaces the physical instance',
    () async {
      manager.open(page('A'));
      await flush();
      expect(await manager.reload('A'), isTrue);
      await flush();
      expect(repo.created.first.disposals, 1);
      expect(repo.created.last.restored, 'scroll=50');
      expect(manager.statusOf('A'), WebViewStatus.active);
    },
  );
}
