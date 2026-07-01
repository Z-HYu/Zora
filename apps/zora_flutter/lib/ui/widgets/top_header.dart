import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../main.dart'; // To access themeModeNotifier

class TopHeader extends StatelessWidget {
  final int approvalsCount;
  final bool isRightSidebarOpen;
  final VoidCallback onToggleRightSidebar;

  const TopHeader({
    super.key,
    required this.approvalsCount,
    required this.isRightSidebarOpen,
    required this.onToggleRightSidebar,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final textColor = theme.colorScheme.mutedForeground;
    final headerBg = theme.colorScheme.card;
    final borderColor = theme.colorScheme.border;

    return Container(
      height: 44,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: headerBg,
        border: Border(bottom: BorderSide(color: borderColor)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // OS Dots & Arrows
          Row(
            children: [
              _buildOSDot(const Color(0xFFFF5F56)), // Close
              const SizedBox(width: 8),
              _buildOSDot(const Color(0xFFFFBD2E)), // Minimize
              const SizedBox(width: 8),
              _buildOSDot(const Color(0xFF27C93F)), // Zoom
              const SizedBox(width: 24),
              // Navigation buttons
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {},
                  child: Icon(
                    Icons.arrow_back_ios_new,
                    size: 13,
                    color: textColor.withOpacity(0.6),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {},
                  child: Icon(
                    Icons.arrow_forward_ios,
                    size: 13,
                    color: textColor.withOpacity(0.3),
                  ),
                ),
              ),
              const SizedBox(width: 16),
              MouseRegion(
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {},
                  child: Icon(
                    Icons.download_outlined,
                    size: 16,
                    color: textColor.withOpacity(0.6),
                  ),
                ),
              ),
            ],
          ),

          // Middle Status Info
          Row(
            children: [
              _buildPulsingDot(const Color(0xFF10B981)),
              const SizedBox(width: 8),
              Text(
                '本地节点状态: 正常运行 (127.0.0.1)',
                style: TextStyle(
                  fontSize: 12,
                  color: textColor,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
          ),

          // Right Controls
          Row(
            children: [
              if (approvalsCount > 0) ...[
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.amber.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.amber.withOpacity(0.2)),
                  ),
                  child: Text(
                    '$approvalsCount 个审批挂起',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.amber,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              ValueListenableBuilder<ThemeMode>(
                valueListenable: themeModeNotifier,
                builder: (context, mode, child) {
                  return IconButton(
                    icon: Icon(
                      mode == ThemeMode.dark ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
                      size: 15,
                      color: textColor,
                    ),
                    onPressed: () {
                      themeModeNotifier.value =
                          mode == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark;
                    },
                    tooltip: '切换主题',
                    splashRadius: 18,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  );
                },
              ),
              const SizedBox(width: 16),
              IconButton(
                icon: Icon(
                  isRightSidebarOpen
                      ? Icons.arrow_circle_right_outlined
                      : Icons.arrow_circle_left_outlined,
                  size: 15,
                  color: textColor,
                ),
                onPressed: onToggleRightSidebar,
                tooltip: isRightSidebarOpen
                    ? '收起 Flutter 代码助手'
                    : '展开 Flutter 代码助手',
                splashRadius: 18,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
            ],
          ),
        ],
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
    // Return a simplified static dot or just delegating to a small dot
    return Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }
}
