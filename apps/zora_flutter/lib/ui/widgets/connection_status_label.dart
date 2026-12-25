import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../agent_client/agent_endpoint.dart';
import '../../agent_client/agent_transport.dart';
import '../../app/connection_provider.dart';

/// Displays the actual WebSocket phase and host in both shell layouts.
class ConnectionStatusLabel extends ConsumerWidget {
  const ConnectionStatusLabel({super.key, this.desktop = false});

  final bool desktop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionProvider);
    final scheme = ShadTheme.of(context).colorScheme;
    final host = AgentEndpoint.displayHost(connection.url);
    final (label, color) = switch (connection.phase) {
      ConnectionPhase.connected => ('已连接', const Color(0xFF10B981)),
      ConnectionPhase.connecting => ('连接中', scheme.mutedForeground),
      ConnectionPhase.reconnecting => ('重连中', const Color(0xFFD97706)),
      ConnectionPhase.disconnected => ('未连接', scheme.destructive),
    };
    final size = desktop ? 7.0 : 8.0;
    return Tooltip(
      message: connection.url,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              desktop ? 'Zora Desktop · $label ($host)' : '$label · $host',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: desktop ? 11.5 : 12,
                color: scheme.mutedForeground,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
