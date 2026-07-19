/// 最左侧图标导航轨（Home / Skills / Settings）。
///
/// # 本文件包含
/// - 纯 UI 导航项与 active 态
/// - 所有跳转通过 callback 交给 [ZoraAppShell]
///
/// # 未来扩展
/// - 增加 Devices / Models / Audit 入口：加 icon + callback，shell 负责路由
/// - 角标（如未读审批）可通过 optional badge 参数扩展
/// - 保持无业务数据依赖
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

class LeftNavigationRail extends StatelessWidget {
  final bool isHomeActive;
  final bool isSkillsActive;
  final bool isSettingsActive;
  final VoidCallback onHomeTap;
  final VoidCallback onSkillsTap;
  final VoidCallback onSettingsTap;

  const LeftNavigationRail({
    super.key,
    required this.isHomeActive,
    required this.isSkillsActive,
    required this.isSettingsActive,
    required this.onHomeTap,
    required this.onSkillsTap,
    required this.onSettingsTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Container(
      width: 52,
      decoration: BoxDecoration(
        color: theme.colorScheme.muted,
      ),
      child: Column(
        children: [
          const SizedBox(height: 16),
          // Top circular Workspace icon
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withOpacity(0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: theme.colorScheme.primary.withOpacity(0.2)),
            ),
            child: Icon(
              Icons.grid_view_rounded,
              color: theme.colorScheme.primary,
              size: 16,
            ),
          ),
          const SizedBox(height: 24),

          // Mid navigation icons
          _buildRailItem(
            context: context,
            icon: Icons.chat_bubble_outline_rounded,
            activeIcon: Icons.chat_bubble_rounded,
            isActive: isHomeActive,
            tooltip: '智能助手',
            onTap: onHomeTap,
          ),
          const SizedBox(height: 12),
          _buildRailItem(
            context: context,
            icon: Icons.auto_awesome_outlined,
            activeIcon: Icons.auto_awesome_rounded,
            isActive: isSkillsActive,
            tooltip: '技能管理',
            onTap: onSkillsTap,
          ),
          const SizedBox(height: 12),
          _buildRailItem(
            context: context,
            icon: Icons.settings_outlined,
            activeIcon: Icons.settings_rounded,
            isActive: isSettingsActive,
            tooltip: '系统设置',
            onTap: onSettingsTap,
          ),

          const Spacer(),

          // Bottom profile avatar
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: theme.colorScheme.accent,
              shape: BoxShape.circle,
              border: Border.all(color: theme.colorScheme.border),
            ),
            child: Center(
              child: Text(
                'Z',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.foreground,
                  fontSize: 11,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _buildRailItem({
    required BuildContext context,
    required IconData icon,
    required IconData activeIcon,
    required bool isActive,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    final theme = ShadTheme.of(context);
    return Tooltip(
      message: tooltip,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              // Material 3 Active Indicator
              color: isActive ? theme.colorScheme.accent : Colors.transparent,
              borderRadius: BorderRadius.circular(isActive ? 10 : 18),
            ),
            child: Icon(
              isActive ? activeIcon : icon,
              color: isActive ? theme.colorScheme.primary : theme.colorScheme.mutedForeground,
              size: 16,
            ),
          ),
        ),
      ),
    );
  }
}
