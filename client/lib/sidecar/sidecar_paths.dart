/// OS paths shared with `agent/src/host/paths.ts`.
///
/// Keep the two copies in lockstep: lock file, data dir, bun discovery.
library;

import 'dart:io';

import 'package:flutter/foundation.dart';

String joinPath(List<String> parts) {
  if (parts.isEmpty) return '';
  return parts.reduce((a, b) {
    if (a.isEmpty) return b;
    if (a.endsWith('/') || a.endsWith(r'\')) return '$a$b';
    return '$a${Platform.pathSeparator}$b';
  });
}

/// Mirrors `getZoraHome("Zora")` in `agent/src/host/paths.ts`.
/// Uses `ZORA_HOME` when set; otherwise `~/.zora`.
String zoraHomeDir() {
  final override = Platform.environment['ZORA_HOME']?.trim();
  if (override != null && override.isNotEmpty) {
    return override;
  }
  final home = Platform.isWindows
      ? (Platform.environment['USERPROFILE'] ??
            Platform.environment['HOME'] ??
            '')
      : (Platform.environment['HOME'] ?? '');
  return joinPath([home, '.zora']);
}

/// Mirrors `getZoraUserId()` in `agent/src/host/paths.ts`.
String zoraUserId([String? raw]) {
  final candidate = (raw ?? Platform.environment['ZORA_USER'] ?? '').trim();
  if (candidate.isEmpty) return 'default';
  final sanitized = candidate.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
  if (sanitized.isEmpty ||
      sanitized == '.' ||
      sanitized == '..' ||
      RegExp(r'^\.+$').hasMatch(sanitized)) {
    return 'default';
  }
  return sanitized;
}

/// Shared root for user-scoped directories: `~/.zora/users`.
String zoraUsersRootDir() => joinPath([zoraHomeDir(), 'users']);

/// User-scoped home: `~/.zora/users/<userId>`.
String zoraUserDir([String? userId]) =>
    joinPath([zoraUsersRootDir(), zoraUserId(userId)]);

/// Mirrors `getAppPaths("Zora").data` in `agent/src/host/paths.ts`.
String zoraDataDir([String? userId]) => joinPath([zoraUserDir(userId), 'data']);

/// Mirrors `getAppPaths("Zora").state` in `agent/src/host/paths.ts`.
String zoraStateDir() => joinPath([zoraHomeDir(), 'state']);

/// Mirrors `getAppPaths("Zora").log` in `agent/src/host/paths.ts`.
String zoraLogDir() => joinPath([zoraHomeDir(), 'logs']);

String agentLockPath() => joinPath([zoraStateDir(), 'agent.lock']);

/// Source checkout used for both the Bun entry point and its working directory.
String agentDirectoryPath(String root) => joinPath([root, 'agent']);

String? findRepoRoot({Directory? from}) {
  var dir = from ?? Directory.current;
  for (var i = 0; i < 10; i++) {
    final agent = File(
      joinPath([agentDirectoryPath(dir.path), 'package.json']),
    );
    final client = File(joinPath([dir.path, 'client', 'pubspec.yaml']));
    if (agent.existsSync() && client.existsSync()) return dir.path;
    final parent = dir.parent;
    if (parent.path == dir.path) break;
    dir = parent;
  }
  return null;
}

String? agentEntryPath({String? repoRoot}) {
  final root = repoRoot ?? findRepoRoot();
  if (root == null) return null;
  final entry = joinPath([agentDirectoryPath(root), 'src', 'index.ts']);
  return File(entry).existsSync() ? entry : null;
}

String? resolveBunExecutable({List<String>? extraCandidates}) {
  final override = Platform.environment['ZORA_BUN']?.trim();
  final candidates = <String>[
    if (override != null && override.isNotEmpty) override,
    ...?extraCandidates,
    if (Platform.isWindows) ...[
      joinPath([
        Platform.environment['USERPROFILE'] ?? '',
        '.bun',
        'bin',
        'bun.exe',
      ]),
      joinPath([
        Platform.environment['LOCALAPPDATA'] ?? '',
        'Programs',
        'bun',
        'bun.exe',
      ]),
    ] else
      joinPath([Platform.environment['HOME'] ?? '', '.bun', 'bin', 'bun']),
  ];

  for (final c in candidates) {
    if (c.isNotEmpty && File(c).existsSync()) return c;
  }

  try {
    final result = Process.runSync(Platform.isWindows ? 'where' : 'which', [
      Platform.isWindows ? 'bun.exe' : 'bun',
    ]);
    if (result.exitCode == 0) {
      final line = result.stdout
          .toString()
          .split(RegExp(r'\r?\n'))
          .first
          .trim();
      if (line.isNotEmpty && File(line).existsSync()) return line;
    }
  } catch (e) {
    if (kDebugMode) {
      debugPrint('bun lookup failed: $e');
    }
  }
  return null;
}
