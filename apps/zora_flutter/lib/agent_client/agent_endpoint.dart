/// Agent Runtime 连接地址：默认值、规范化、展示用 host。
///
/// # 本文件包含
/// - [AgentEndpoint.defaultUrl]：桌面/iOS `127.0.0.1`，Android 模拟器 `10.0.2.2`
/// - [AgentEndpoint.normalize] / [displayHost]
/// - SharedPreferences 键 [prefsKey]
///
/// # 不包含
/// - 真正的 WebSocket：在 [AgentClient]
/// - 持久化读写：SettingsRepository 经 [prefsKey] 完成
///
/// 真机 Android 请在设置里改成桌面 Node 的局域网地址。
library;

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

abstract final class AgentEndpoint {
  static const prefsKey = 'agent_ws_url';
  static const defaultPort = 8080;

  /// Loopback on desktop and iOS simulator; Android emulator host loopback.
  static String defaultUrl() {
    if (!kIsWeb && Platform.isAndroid) {
      return 'ws://10.0.2.2:$defaultPort';
    }
    return 'ws://127.0.0.1:$defaultPort';
  }

  /// Accept `ws://host:port`, `host:port`, or `host`.
  static String normalize(String raw) {
    var s = raw.trim();
    if (s.isEmpty) return defaultUrl();
    if (!s.startsWith('ws://') && !s.startsWith('wss://')) {
      s = 'ws://$s';
    }
    final uri = Uri.tryParse(s);
    if (uri == null || uri.host.isEmpty) return defaultUrl();
    final port = uri.hasPort ? uri.port : defaultPort;
    return '${uri.scheme}://${uri.host}:$port';
  }

  static String displayHost(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    return uri.host;
  }
}
