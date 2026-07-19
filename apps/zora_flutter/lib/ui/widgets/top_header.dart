/// 窗口顶栏（macOS 风格装饰 + 状态 + 主题切换 + 调试）。
///
/// 右侧操作按钮使用明确 min 命中区，避免 `IconButton` + 零 constraints 点不中。
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../features/approvals/widgets/approvals_badge.dart';
import '../../main.dart';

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
    final headerBg = theme.colorScheme.card;
    final borderColor = theme.colorScheme.border;

    return Material(
      color: headerBg,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: borderColor)),
        ),
        child: Row(
          children: [
            // Left: traffic lights + placeholder nav
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildOSDot(const Color(0xFFFF5F56)),
                const SizedBox(width: 8),
                _buildOSDot(const Color(0xFFFFBD2E)),
                const SizedBox(width: 8),
                _buildOSDot(const Color(0xFF27C93F)),
              ],
            ),

            // Center status (expanded, does not steal right-side hits)
            Expanded(
              child: Center(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildPulsingDot(const Color(0xFF10B981)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        '本地节点状态: 正常运行 (127.0.0.1)',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: textColor,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Right actions — icon-only, hover fill, no border
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (approvalsCount > 0) ...[
                  ApprovalsBadge(
                    count: approvalsCount,
                    onTap: onApprovalsTap,
                  ),
                  const SizedBox(width: 4),
                ],
                if (onDebugTap != null) ...[
                  _HeaderIconButton(
                    tooltip: '会话调试',
                    icon: Icons.bug_report_outlined,
                    color: textColor,
                    onTap: onDebugTap!,
                  ),
                  const SizedBox(width: 2),
                ],
                ValueListenableBuilder<ThemeMode>(
                  valueListenable: themeModeNotifier,
                  builder: (context, mode, child) {
                    return _HeaderIconButton(
                      tooltip: '切换主题',
                      icon: mode == ThemeMode.dark
                          ? Icons.wb_sunny_outlined
                          : Icons.nightlight_outlined,
                      color: textColor,
                      onTap: () {
                        themeModeNotifier.value = mode == ThemeMode.dark
                            ? ThemeMode.light
                            : ThemeMode.dark;
                      },
                    );
                  },
                ),
                const SizedBox(width: 2),
                _HeaderIconButton(
                  tooltip: isRightSidebarOpen ? '收起侧栏' : '展开侧栏',
                  icon: isRightSidebarOpen
                      ? Icons.view_sidebar_outlined
                      : Icons.view_sidebar,
                  color: textColor,
                  onTap: onToggleRightSidebar,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOSDot(Color color) {
    return Container(
      width: 12,
      height: 12,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }

  Widget _buildPulsingDot(Color color) {
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

/// Icon-only header control: no border, transparent idle, tinted on hover.
class _HeaderIconButton extends StatefulWidget {
  final String tooltip;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  const _HeaderIconButton({
    required this.tooltip,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  @override
  State<_HeaderIconButton> createState() => _HeaderIconButtonState();
}

class _HeaderIconButtonState extends State<_HeaderIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    // 用同一 base 色做 idle/hover，避免 transparent(黑+0α) 插值时先闪深色。
    final base = theme.colorScheme.muted;
    final hoverBg = base.withValues(alpha: 0.85);
    final idleBg = base.withValues(alpha: 0);

    // MouseRegion 必须在最外层，否则 Tooltip 会盖住 cursor。
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: Tooltip(
        message: widget.tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOut,
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _hovered ? hoverBg : idleBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(
              widget.icon,
              size: 16,
              color: widget.color,
            ),
          ),
        ),
      ),
    );
  }
}
