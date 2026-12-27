/// `agent.lock` written by the Bun runtime. Flutter reads it to reuse a live
/// Node instead of spawning a second process.
///
/// Liveness is `/health`, not pid signals (Dart has no portable kill(pid, 0)).
library;

import 'dart:convert';
import 'dart:io';

class AgentLock {
  const AgentLock({
    required this.pid,
    required this.port,
    required this.hostname,
    required this.url,
    required this.startedAt,
  });

  final int pid;
  final int port;
  final String hostname;
  final String url;
  final int startedAt;

  static AgentLock? parse(String raw) {
    try {
      final map = jsonDecode(raw);
      if (map is! Map) return null;
      final pid = map['pid'];
      final port = map['port'];
      final hostname = map['hostname'];
      final url = map['url'];
      if (pid is! num ||
          port is! num ||
          hostname is! String ||
          url is! String) {
        return null;
      }
      return AgentLock(
        pid: pid.toInt(),
        port: port.toInt(),
        hostname: hostname,
        url: url,
        startedAt: map['startedAt'] is num
            ? (map['startedAt'] as num).toInt()
            : 0,
      );
    } catch (_) {
      return null;
    }
  }

  static AgentLock? readFile(String path) {
    final file = File(path);
    if (!file.existsSync()) return null;
    try {
      return parse(file.readAsStringSync());
    } catch (_) {
      return null;
    }
  }
}
