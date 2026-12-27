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
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import 'zora_icon_button.dart';

class LeftNavigationRail extends StatelessWidget {
  final bool isHomeActive;
  final bool isSkillsActive;
  final bool isSettingsActive;
  final VoidCallback onHomeTap;
  final VoidCallback onSkillsTap;
  final VoidCallback onSettingsTap;
  final VoidCallback? onTranslationTap;

  const LeftNavigationRail({
    super.key,
    required this.isHomeActive,
    required this.isSkillsActive,
    required this.isSettingsActive,
    required this.onHomeTap,
    required this.onSkillsTap,
    required this.onSettingsTap,
    this.onTranslationTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Container(
      width: 48,
      decoration: BoxDecoration(color: theme.colorScheme.muted),
      child: Column(
        children: [
          const SizedBox(height: 10),
          // Top circular Workspace icon
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.22),
              ),
            ),
            child: Icon(
              Icons.grid_view_rounded,
              color: theme.colorScheme.primary,
              size: 16,
            ),
          ),
          const SizedBox(height: 20),

          // Mid navigation icons
          _buildRailItem(
            context: context,
            icon: Icons.chat_bubble_outline_rounded,
            activeIcon: Icons.chat_bubble_rounded,
            isActive: isHomeActive,
            tooltip: context.l10n.appHome,
            onTap: onHomeTap,
          ),
          const SizedBox(height: 10),
          _buildRailItem(
            context: context,
            icon: Icons.auto_awesome_outlined,
            activeIcon: Icons.auto_awesome_rounded,
            isActive: isSkillsActive,
            tooltip: context.l10n.appManageSkills,
            onTap: onSkillsTap,
          ),

          if (onTranslationTap case final open?) ...[
            const SizedBox(height: 10),
            _buildRailItem(
              context: context,
              icon: Icons.translate_rounded,
              activeIcon: Icons.translate_rounded,
              isActive: false,
              tooltip: context.l10n.appTranslate,
              onTap: open,
            ),
          ],
          const Spacer(),

          _buildRailItem(
            context: context,
            icon: Icons.settings_outlined,
            activeIcon: Icons.settings_rounded,
            isActive: isSettingsActive,
            tooltip: context.l10n.appSystemSettings,
            onTap: onSettingsTap,
          ),
          const SizedBox(height: 12),

          // Bottom profile avatar
          Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: theme.colorScheme.card,
              shape: BoxShape.circle,
              border: Border.all(color: theme.colorScheme.border),
            ),
            child: Center(
              child: Text(
                'Z',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.foreground,
                  fontSize: 10.5,
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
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
    return ZoraIconButton(
      icon: icon,
      activeIcon: activeIcon,
      isActive: isActive,
      tooltip: tooltip,
      size: 36,
      iconSize: 17,
      onPressed: onTap,
    );
  }
}
