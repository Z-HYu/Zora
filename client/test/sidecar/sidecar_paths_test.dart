import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/sidecar/sidecar_paths.dart';

void main() {
  test(
    'the client checkout resolves the Agent package from a nested directory',
    () {
      final root = findRepoRoot();
      expect(root, isNotNull);
      final client = joinPath([root!, 'client']);
      expect(File(joinPath([client, 'pubspec.yaml'])).existsSync(), isTrue);
      expect(findRepoRoot(from: Directory(joinPath([client, 'lib']))), root);
      final agent = joinPath([root, 'agent']);
      expect(agentDirectoryPath(root), agent);
      expect(File(joinPath([agent, 'package.json'])).existsSync(), isTrue);
      expect(
        agentEntryPath(repoRoot: root),
        joinPath([agent, 'src', 'index.ts']),
      );
    },
  );

  test('a nested agent package alone does not shadow the workspace', () {
    final root = Directory.systemTemp.createTempSync('sidecar-root-');
    addTearDown(() => root.deleteSync(recursive: true));
    final client = Directory(joinPath([root.path, 'client']))..createSync();
    File(joinPath([client.path, 'pubspec.yaml'])).createSync();
    for (final dir in [root, client]) {
      File(joinPath([dir.path, 'agent', 'package.json']))
          .createSync(recursive: true);
    }
    expect(findRepoRoot(from: client), root.path);
  });

  test('agentEntryPath points at src/index.ts', () {
    final entry = agentEntryPath();
    expect(entry, isNotNull);
    expect(File(entry!).existsSync(), isTrue);
    expect(entry.endsWith('index.ts'), isTrue);
  });

  test('joinPath uses the platform separator', () {
    expect(
      joinPath(['a', 'b', 'c']),
      'a${Platform.pathSeparator}b${Platform.pathSeparator}c',
    );
  });

  test(
    'zora paths split app-level under .zora and user-level under users/<id>',
    () {
      final home = zoraHomeDir();
      final userId = zoraUserId();
      expect(home, isNotEmpty);
      expect(userId, isNotEmpty);
      expect(zoraStateDir(), joinPath([home, 'state']));
      expect(zoraLogDir(), joinPath([home, 'logs']));
      expect(agentLockPath(), joinPath([home, 'state', 'agent.lock']));
      expect(zoraUsersRootDir(), joinPath([home, 'users']));
      expect(zoraUserDir(), joinPath([home, 'users', userId]));
      expect(zoraDataDir(), joinPath([home, 'users', userId, 'data']));
      expect(zoraUserId('..'), 'default');
      expect(zoraUserId('alice/bob'), 'alice_bob');
    },
  );
}
