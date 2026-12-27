/// Runtime endpoint defaults, normalization, and display formatting.
///
/// No connection is opened or persistence performed here.
library;

import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

/// Stateless endpoint utility shared by Settings and connection setup.
///
/// Normalization is formatting, not authorization or reachability validation.
abstract final class AgentEndpoint {
  /// SharedPreferences key for the configured Runtime endpoint.
  static const prefsKey = 'agent_ws_url';

  /// Default Runtime WebSocket port if omitted.
  static const defaultPort = 8080;

  /// Loopback on desktop and iOS simulator; Android emulator host loopback.
  static String defaultUrl() {
    if (!kIsWeb && Platform.isAndroid) {
      return 'ws://10.0.2.2:$defaultPort';
    }
    return 'ws://127.0.0.1:$defaultPort';
  }

  /// Normalizes [raw] into a URL with scheme, host, and explicit port.
  ///
  /// Missing or unparseable host falls back to [defaultUrl]. Path/query data
  /// is not retained. This does not open or validate a network connection.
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

  /// Returns the parsed hostname for display or the original URL if unavailable.
  static String displayHost(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return url;
    return uri.host;
  }
}
