/// Compact Control 底栏：助手 / 会话 / 审批 / 技能 / 设置。
///
/// 键盘弹出时由 [CompactChrome] 整栏卸掉，避免挡住 Composer。
library;

import 'package:flutter/material.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../shell_layout.dart';

class CompactNavBar extends StatelessWidget {
  final CompactTab tab;
  final int approvalsCount;
  final ValueChanged<CompactTab> onChanged;

  const CompactNavBar({
    super.key,
    required this.tab,
    required this.approvalsCount,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final scheme = Theme.of(context).colorScheme;

    return NavigationBar(
      selectedIndex: tab.index,
      backgroundColor: theme.colorScheme.card,
      indicatorColor: theme.colorScheme.accent,
      surfaceTintColor: Colors.transparent,
      onDestinationSelected: (i) => onChanged(CompactTab.values[i]),
      destinations: [
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline_rounded),
          selectedIcon: Icon(Icons.chat_bubble_rounded),
          label: context.l10n.appAssistant,
        ),
        NavigationDestination(
          icon: Icon(Icons.forum_outlined),
          selectedIcon: Icon(Icons.forum_rounded),
          label: context.l10n.appThreads,
        ),
        NavigationDestination(
          icon: Badge(
            isLabelVisible: approvalsCount > 0,
            backgroundColor: scheme.error,
            label: Text(
              approvalsCount > 99 ? '99+' : '$approvalsCount',
              style: const TextStyle(fontSize: 10),
            ),
            child: const Icon(Icons.gavel_outlined),
          ),
          selectedIcon: Badge(
            isLabelVisible: approvalsCount > 0,
            backgroundColor: scheme.error,
            label: Text(
              approvalsCount > 99 ? '99+' : '$approvalsCount',
              style: const TextStyle(fontSize: 10),
            ),
            child: const Icon(Icons.gavel_rounded),
          ),
          label: context.l10n.appApprovals,
        ),
        NavigationDestination(
          icon: Icon(Icons.auto_awesome_outlined),
          selectedIcon: Icon(Icons.auto_awesome_rounded),
          label: context.l10n.appSkills,
        ),
        NavigationDestination(
          icon: Icon(Icons.settings_outlined),
          selectedIcon: Icon(Icons.settings_rounded),
          label: context.l10n.appSettings,
        ),
      ],
    );
  }
}
