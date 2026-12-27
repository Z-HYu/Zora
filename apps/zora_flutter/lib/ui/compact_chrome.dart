/// 窄屏 Control chrome：单列 + 底栏五个 tab。
///
/// # 本文件包含
/// - SafeArea 顶栏（连接状态）
/// - IndexedStack：助手 / 会话 / 审批 / 技能 / 设置
/// - 键盘弹出时隐藏 [CompactNavBar]
///
/// 桌面三栏仍在 [ZoraAppShell]；本组件不持有 [RunActions]。
library;

import 'package:flutter/material.dart';
import 'package:zora_flutter/l10n/l10n.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../features/approvals/widgets/approvals_panel.dart';
import '../features/runs/run_page.dart';
import '../features/runs/run_actions.dart';
import '../features/runs/workspace_providers.dart';
import '../features/runs/widgets/run_composer.dart';
import '../features/runs/widgets/thread_list_sidebar.dart';
import '../features/settings/settings_page.dart';
import '../features/skills/skills_page.dart';
import '../features/translation/translation_page.dart';
import 'shell_layout.dart';
import 'widgets/compact_nav_bar.dart';
import 'widgets/connection_status_label.dart';

class CompactChrome extends StatelessWidget {
  final RunActions actions;
  final GlobalKey<RunComposerState> composerKey;
  final CompactTab tab;
  final ValueChanged<CompactTab> onTabChanged;

  const CompactChrome({
    super.key,
    required this.actions,
    required this.composerKey,
    required this.tab,
    required this.onTabChanged,
  });

  void _openThread(String threadId) {
    actions.selectThread(threadId);
    onTabChanged(CompactTab.control);
  }

  void _newChat() {
    actions.selectThread(null);
    onTabChanged(CompactTab.control);
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;

    return Scaffold(
      backgroundColor: theme.colorScheme.background,
      resizeToAvoidBottomInset: true,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _CompactStatusBar(onNewChat: _newChat),
            Expanded(
              child: IndexedStack(
                index: tab.index,
                sizing: StackFit.expand,
                children: [
                  RunPage(composerKey: composerKey),
                  _buildRunsTab(context, theme),
                  _buildApprovalsTab(),
                  SkillsPage(
                    onUseSkill: (choice) {
                      onTabChanged(CompactTab.control);
                      composerKey.currentState?.useSkill(choice);
                    },
                  ),
                  const SettingsPage(),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: keyboardOpen
          ? null
          : Consumer(
              builder: (context, ref, _) {
                return CompactNavBar(
                  tab: tab,
                  approvalsCount: ref.watch(approvalCountProvider),
                  onChanged: onTabChanged,
                );
              },
            ),
    );
  }

  Widget _buildRunsTab(BuildContext context, ShadThemeData theme) {
    return ColoredBox(
      color: theme.colorScheme.card,
      child: ThreadListSidebar(
        isSettingsOpen: false,
        isSkillsOpen: false,
        showChromeLinks: false,
        onThreadSelected: _openThread,
        onThreadDeleted: actions.deleteThread,
        onThreadRenamed: actions.renameThread,
        onNewChatTap: _newChat,
        onSettingsTap: () => onTabChanged(CompactTab.settings),
        onSkillsTap: () => onTabChanged(CompactTab.skills),
        onFormatTimeLabel: (time) =>
            actions.formatTimeLabel(time, context.l10n),
      ),
    );
  }

  Widget _buildApprovalsTab() {
    return WorkspaceApprovals(
      onResolve: actions.resolveApproval,
      onOpenThread: _openThread,
    );
  }
}

class _CompactStatusBar extends StatelessWidget {
  final VoidCallback onNewChat;

  const _CompactStatusBar({required this.onNewChat});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Material(
      color: theme.colorScheme.card,
      child: Container(
        height: 48,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
        ),
        child: Row(
          children: [
            const Expanded(child: ConnectionStatusLabel()),
            if (TranslationPage.supported)
              IconButton(
                tooltip: context.l10n.appTranslate,
                onPressed: () => TranslationPage.open(context),
                icon: const Icon(Icons.translate_rounded),
              ),
            ZoraButton(
              variant: ZoraButtonVariant.ghost,
              onPressed: onNewChat,
              child: Text(context.l10n.appNewChat),
            ),
          ],
        ),
      ),
    );
  }
}
