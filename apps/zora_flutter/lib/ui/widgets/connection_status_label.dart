/// Agent 连接状态短标签（点 + host），给 compact 顶栏用。
///
/// 订阅 [AgentClient.connectionStatus]，首帧用 [AgentClient.isConnected]。
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../agent_client/agent_client.dart';

class ConnectionStatusLabel extends StatelessWidget {
  const ConnectionStatusLabel({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final muted = theme.colorScheme.mutedForeground;

    return StreamBuilder<bool>(
      stream: AgentClient().connectionStatus,
      initialData: AgentClient().isConnected,
      builder: (context, snap) {
        final on = snap.data ?? false;
        final host = AgentEndpoint.displayHost(AgentClient().serverUrl);
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: on
                    ? const Color(0xFF10B981)
                    : theme.colorScheme.destructive,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                on ? '已连接 · $host' : '未连接 · $host',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: muted,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
