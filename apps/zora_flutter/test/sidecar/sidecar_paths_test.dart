import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/sidecar/sidecar_paths.dart';

void main() {
  test('findRepoRoot walks up to the monorepo marker', () {
    final nested = Directory(
      joinPath([Directory.current.path, 'apps', 'zora_flutter']),
    );
    final from = nested.existsSync() ? nested : Directory.current;
    final root = findRepoRoot(from: from);
    expect(root, isNotNull);
    expect(
      File(
        joinPath([root!, 'core', 'zora_agent', 'package.json']),
      ).existsSync(),
      isTrue,
    );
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

  test('zora paths split app-level under .zora and user-level under users/<id>', () {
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
  });
}
