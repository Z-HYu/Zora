import 'package:flutter/material.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../agent_client/agent_endpoint.dart';
import '../../agent_client/agent_transport.dart';
import '../../app/connection_provider.dart';
import 'zora_icon_button.dart';

/// Shared connection status and explicit retry action for the shell and settings.
class ConnectionStatusLabel extends ConsumerWidget {
  const ConnectionStatusLabel({super.key, this.desktop = false});

  final bool desktop;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionProvider);
    final scheme = ShadTheme.of(context).colorScheme;
    final host = AgentEndpoint.displayHost(connection.url);
    final (label, color) = switch (connection.phase) {
      ConnectionPhase.connected => (
        context.l10n.appConnected,
        const Color(0xFF10B981),
      ),
      ConnectionPhase.connecting => (
        context.l10n.appConnecting,
        scheme.mutedForeground,
      ),
      ConnectionPhase.disconnected => (
        context.l10n.appDisconnected,
        scheme.destructive,
      ),
    };
    final size = desktop ? 7.0 : 8.0;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Tooltip(
            message: connection.url,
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
        ),
        if (connection.phase == ConnectionPhase.disconnected) ...[
          const SizedBox(width: 4),
          ZoraIconButton.retry(
            tooltip: context.l10n.appReconnect,
            onPressed: () => ref.read(connectionProvider.notifier).reconnect(),
          ),
        ],
      ],
    );
  }
}
