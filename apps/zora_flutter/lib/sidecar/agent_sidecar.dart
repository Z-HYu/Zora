/// Desktop Agent sidecar: reuse a live Node, otherwise spawn Bun.
///
/// # 本文件包含
/// - [AgentSidecar.ensureStarted]：桌面启动时调用
/// - 已有 `/health` 的进程直接复用（`make dev-agent`）
/// - 自己拉起的进程在 [AppLifecycleState.detached] 时停掉
///
/// Windows 上 runner 的 Job Object 会在 UI 崩溃时杀掉子进程。
/// 手机 / Web 不走这里。
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../agent_client/agent_endpoint.dart';
import 'sidecar_lock.dart';
import 'sidecar_paths.dart';
import 'sidecar_process.dart';

class AgentSidecar with WidgetsBindingObserver {
  AgentSidecar._();
  static final AgentSidecar instance = AgentSidecar._();

  static bool get supported =>
      !kIsWeb && (Platform.isWindows || Platform.isMacOS || Platform.isLinux);

  SidecarProcess? _owned;
  String? boundUrl;
  bool _started = false;

  /// Prefer a user-saved URL. Localhost/loopback triggers sidecar spawn.
  Future<String> ensureStarted({String? preferredUrl}) async {
    if (_started && boundUrl != null) return boundUrl!;
    _started = true;

    final normalized = AgentEndpoint.normalize(
      preferredUrl ?? AgentEndpoint.defaultUrl(),
    );
    final uri = Uri.tryParse(normalized);
    final host = uri?.host ?? '127.0.0.1';
    final port = uri?.hasPort == true ? uri!.port : AgentEndpoint.defaultPort;

    if (!_isLoopback(host)) {
      boundUrl = normalized;
      return boundUrl!;
    }

    if (await isAgentHealthy(host: host, port: port)) {
      boundUrl = normalized;
      if (kDebugMode) {
        debugPrint('Reusing live Agent Runtime at $boundUrl');
      }
      return boundUrl!;
    }

    final lock = AgentLock.readFile(agentLockPath());
    if (lock != null &&
        await isAgentHealthy(
          host: _healthHost(lock.hostname),
          port: lock.port,
        )) {
      boundUrl = lock.url;
      if (kDebugMode) {
        debugPrint('Reusing locked Agent Runtime at $boundUrl');
      }
      return boundUrl!;
    }

    final bun = resolveBunExecutable();
    final repo = findRepoRoot();
    final entry = agentEntryPath(repoRoot: repo);
    if (bun == null || repo == null || entry == null) {
      debugPrint(
        'Agent sidecar skipped: bun=${bun != null} repo=${repo != null} entry=${entry != null}',
      );
      boundUrl = normalized;
      return boundUrl!;
    }

    try {
      _owned = await spawnAgentSidecar(
        bun: bun,
        entry: entry,
        workingDirectory: joinPath([repo, 'core', 'zora_agent']),
        port: port,
        workspace: repo,
      );
      final ok = await _waitForOwnedHealth(host: host, port: port);
      if (!ok) {
        debugPrint('Agent sidecar started but /health did not answer on $port');
        await _owned?.stop();
        _owned = null;
        boundUrl = normalized;
        return boundUrl!;
      }
      boundUrl = normalized;
      if (kDebugMode) {
        debugPrint('Agent sidecar ready at $boundUrl pid=${_owned?.pid}');
      }
      return boundUrl!;
    } catch (e) {
      debugPrint('Failed to spawn Agent sidecar: $e');
      boundUrl = normalized;
      return boundUrl!;
    }
  }

  Future<void> stop() async {
    final owned = _owned;
    _owned = null;
    if (owned == null) return;
    await owned.stop();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      stop();
    }
  }

  static bool _isLoopback(String host) {
    return host == '127.0.0.1' || host == 'localhost' || host == '::1';
  }

  static String _healthHost(String hostname) {
    if (hostname == '0.0.0.0' || hostname.isEmpty) return '127.0.0.1';
    return hostname;
  }

  Future<bool> _waitForOwnedHealth({
    required String host,
    required int port,
  }) async {
    final owned = _owned;
    if (owned == null) return false;
    var processDied = false;
    owned.process.exitCode.then((_) => processDied = true);
    final deadline = DateTime.now().add(const Duration(seconds: 12));
    while (DateTime.now().isBefore(deadline)) {
      if (processDied) return false;
      if (await isAgentHealthy(host: host, port: port)) return true;
      await Future<void>.delayed(const Duration(milliseconds: 150));
    }
    return false;
  }
}
