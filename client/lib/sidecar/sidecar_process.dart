/// Spawn and wait for a local Bun Agent Runtime.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'sidecar_paths.dart';

Future<bool> isAgentHealthy({
  required String host,
  required int port,
  Duration timeout = const Duration(seconds: 1),
}) async {
  HttpClient? client;
  try {
    client = HttpClient();
    client.connectionTimeout = timeout;
    final uri = Uri.parse('http://$host:$port/health');
    final request = await client.getUrl(uri).timeout(timeout);
    final response = await request.close().timeout(timeout);
    await response.drain<void>();
    return response.statusCode == 200;
  } catch (_) {
    return false;
  } finally {
    client?.close(force: true);
  }
}

class SidecarProcess {
  SidecarProcess(this.process);

  final Process process;

  int get pid => process.pid;

  Future<void> stop({Duration wait = const Duration(seconds: 2)}) async {
    process.kill(ProcessSignal.sigterm);
    try {
      await process.exitCode.timeout(wait);
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
    }
  }
}

Future<SidecarProcess> spawnAgentSidecar({
  required String bun,
  required String entry,
  required String workingDirectory,
  required int port,
  String? workspace,
  Map<String, String>? extraEnv,
}) async {
  final env = <String, String>{
    ...Platform.environment,
    'ZORA_AGENT_PORT': '$port',
    'ZORA_BIND_HOST': '127.0.0.1',
    if (workspace != null && workspace.isNotEmpty) 'ZORA_WORKSPACE': workspace,
    ...?extraEnv,
  };

  final logDir = zoraLogDir();
  Directory(logDir).createSync(recursive: true);
  final logFile = File(joinPath([logDir, 'sidecar.log']));
  // Rotate sidecar.log once it reaches 5 MB so it never grows unbounded.
  if (logFile.existsSync() && logFile.lengthSync() >= 5 * 1024 * 1024) {
    final backup = File(joinPath([logDir, 'sidecar.log.1']));
    if (backup.existsSync()) {
      backup.deleteSync();
    }
    logFile.renameSync(backup.path);
  }
  final log = logFile.openWrite(mode: FileMode.append);

  if (kDebugMode) {
    debugPrint('Starting agent sidecar: $bun $entry :$port');
  }

  final process = await Process.start(
    bun,
    [entry],
    workingDirectory: workingDirectory,
    environment: env,
    runInShell: false,
    mode: ProcessStartMode.normal,
  );
  process.stdout.listen(log.add);
  process.stderr.listen(log.add);
  process.exitCode.then((_) => log.close());

  return SidecarProcess(process);
}

Future<bool> waitUntilHealthy({
  required String host,
  required int port,
  Duration timeout = const Duration(seconds: 12),
  Duration interval = const Duration(milliseconds: 150),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (DateTime.now().isBefore(deadline)) {
    if (await isAgentHealthy(host: host, port: port)) return true;
    await Future<void>.delayed(interval);
  }
  return false;
}
