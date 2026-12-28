import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:i18n/i18n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../agent_client/agent_endpoint.dart';
import '../../agent_client/agent_transport.dart';
import '../../app/connection_provider.dart';
import '../components/palette.dart';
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
        desktop ? scheme.primary : const Color(0xFF10B981),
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
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Tooltip(
            message: connection.url,
            child: desktop
                ? Text.rich(
                    TextSpan(
                      text: 'Zora Desktop · $label',
                      children: [
                        TextSpan(
                          text: ' ($host)',
                          style: ZoraPalette.mono.copyWith(
                            fontSize: 11,
                            color: scheme.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: ZoraPalette.label.copyWith(
                      fontSize: 12.5,
                      color: scheme.foreground,
                    ),
                  )
                : Text(
                    '$label · $host',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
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
