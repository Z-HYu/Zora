/// 窗口顶栏（macOS 风格装饰 + 状态 + 主题切换 + 调试）。
///
/// 右侧操作按钮使用明确 min 命中区，避免 `IconButton` + 零 constraints 点不中。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../agent_client/agent_client.dart';
import '../../app/theme_provider.dart';
import '../../features/approvals/widgets/approvals_badge.dart';
import 'zora_icon_button.dart';

class TopHeader extends StatelessWidget {
  final int approvalsCount;
  final bool isRightSidebarOpen;
  final VoidCallback onToggleRightSidebar;
  final VoidCallback? onApprovalsTap;
  final VoidCallback? onDebugTap;

  const TopHeader({
    super.key,
    required this.approvalsCount,
    required this.isRightSidebarOpen,
    required this.onToggleRightSidebar,
    this.onApprovalsTap,
    this.onDebugTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final textColor = theme.colorScheme.mutedForeground;

    return Container(
      height: 38,
      padding: const EdgeInsets.fromLTRB(16, 4, 12, 0),
      color: theme.colorScheme.muted,
      child: Row(
        children: [
          // Left: compact node title & connection indicator
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildPulsingDot(const Color(0xFF10B981)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Zora Desktop · 正常运行 (${AgentEndpoint.displayHost(AgentClient().serverUrl)})',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: textColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Right actions — pill badge + circular ZoraIconButton
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (approvalsCount > 0) ...[
                ApprovalsBadge(count: approvalsCount, onTap: onApprovalsTap),
                const SizedBox(width: 4),
              ],
              if (onDebugTap != null) ...[
                ZoraIconButton(
                  tooltip: '会话调试',
                  icon: Icons.bug_report_outlined,
                  color: textColor,
                  size: 28,
                  iconSize: 15,
                  onPressed: onDebugTap!,
                ),
                const SizedBox(width: 2),
              ],
              Consumer(
                builder: (context, ref, child) {
                  final mode = ref.watch(
                    themeSettingsProvider.select((theme) => theme.mode),
                  );
                  return ZoraIconButton(
                    tooltip: '切换主题',
                    icon: mode == ThemeMode.dark
                        ? Icons.wb_sunny_outlined
                        : Icons.nightlight_outlined,
                    color: textColor,
                    size: 28,
                    iconSize: 15,
                    onPressed: () {
                      ref.read(themeSettingsProvider.notifier).toggleMode();
                    },
                  );
                },
              ),
              const SizedBox(width: 2),
              ZoraIconButton(
                tooltip: isRightSidebarOpen ? '收起侧栏' : '展开侧栏',
                icon: isRightSidebarOpen
                    ? Icons.view_sidebar_outlined
                    : Icons.view_sidebar,
                color: textColor,
                size: 28,
                iconSize: 15,
                onPressed: onToggleRightSidebar,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPulsingDot(Color color) {
    return Container(
      width: 7,
      height: 7,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}
