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
import 'package:i18n/i18n.dart';

import '../components/icons/zora_icon.dart';
import '../components/palette.dart';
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
    final palette = ZoraPalette.of(context);
    final colors = palette.colors;
    final strings = context.l10n;

    return Container(
      width: 48,
      padding: const EdgeInsets.symmetric(vertical: 8),
      color: colors.muted,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: SizedBox(
                width: 40,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    Container(
                      height: 32,
                      alignment: Alignment.center,
                      decoration: ShapeDecoration(
                        color: isHomeActive ? palette.selectedFill : null,
                        shape: const StadiumBorder(),
                      ),
                      child: ZoraIcon(
                        isHomeActive
                            ? ZoraIcons.workspaceFilled
                            : ZoraIcons.workspace,
                        size: 16,
                        color: isHomeActive
                            ? colors.primary
                            : colors.mutedForeground,
                      ),
                    ),
                    ZoraIconButton(
                      glyph: ZoraIcons.chat,
                      tooltip: strings.appHome,
                      hoverColor: palette.container,
                      onPressed: onHomeTap,
                    ),
                    ZoraIconButton(
                      glyph: ZoraIcons.agent,
                      tooltip: strings.appManageSkills,
                      isActive: isSkillsActive && !isSettingsActive,
                      hoverColor: palette.selectedFill,
                      onPressed: onSkillsTap,
                    ),
                    if (onTranslationTap case final open?)
                      ZoraIconButton(
                        icon: Icons.translate_rounded,
                        tooltip: strings.appTranslate,
                        hoverColor: palette.container,
                        onPressed: open,
                      ),
                  ],
                ),
              ),
            ),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 10,
            children: [
              ZoraIconButton(
                glyph: ZoraIcons.settings,
                tooltip: strings.appSystemSettings,
                isActive: isSettingsActive,
                hoverColor: palette.selectedFill,
                onPressed: onSettingsTap,
              ),
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.card,
                  shape: BoxShape.circle,
                  border: Border.all(color: colors.border),
                ),
                child: Text(
                  'Z',
                  style: ZoraPalette.label.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.foreground,
                    fontSize: 11,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
