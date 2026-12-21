/// 窄屏 Control chrome：单列 + 底栏五个 tab。
///
/// # 本文件包含
/// - SafeArea 顶栏（连接状态）
/// - IndexedStack：助手 / 会话 / 审批 / 技能 / 设置
/// - 键盘弹出时隐藏 [CompactNavBar]
///
/// 桌面三栏仍在 [ZoraAppShell]；本组件不持有 [RunViewModel]。
library;

import 'package:flutter/material.dart';
import 'package:zora_flutter/ui/components/components.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../features/approvals/widgets/approvals_panel.dart';
import '../features/runs/run_page.dart';
import '../features/runs/run_view_model.dart';
import '../features/runs/widgets/run_composer.dart';
import '../features/runs/widgets/run_list_sidebar.dart';
import '../features/settings/settings_page.dart';
import '../features/skills/skills_page.dart';
import '../features/translation/translation_page.dart';
import 'shell_layout.dart';
import 'widgets/compact_nav_bar.dart';
import 'widgets/connection_status_label.dart';

class CompactChrome extends StatelessWidget {
  final RunViewModel runVm;
  final GlobalKey<RunComposerState> composerKey;
  final CompactTab tab;
  final ValueChanged<CompactTab> onTabChanged;

  const CompactChrome({
    super.key,
    required this.runVm,
    required this.composerKey,
    required this.tab,
    required this.onTabChanged,
  });

  void _openRun(String runId) {
    runVm.selectRun(runId);
    onTabChanged(CompactTab.control);
  }

  void _newChat() {
    runVm.selectRun(null);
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
              child: ListenableBuilder(
                listenable: runVm,
                builder: (context, _) {
                  return IndexedStack(
                    index: tab.index,
                    sizing: StackFit.expand,
                    children: [
                      RunPage(viewModel: runVm, composerKey: composerKey),
                      _buildRunsTab(theme),
                      _buildApprovalsTab(),
                      SkillsPage(
                        onUseSkill: (choice) {
                          onTabChanged(CompactTab.control);
                          composerKey.currentState?.useSkill(choice);
                        },
                      ),
                      const SettingsPage(),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: keyboardOpen
          ? null
          : ListenableBuilder(
              listenable: runVm,
              builder: (context, _) {
                return CompactNavBar(
                  tab: tab,
                  approvalsCount: runVm.approvals.length,
                  onChanged: onTabChanged,
                );
              },
            ),
    );
  }

  Widget _buildRunsTab(ShadThemeData theme) {
    final runsList = runVm.runs
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();

    return ColoredBox(
      color: theme.colorScheme.card,
      child: RunListSidebar(
        runs: runsList,
        selectedRunId: runVm.selectedRunId,
        isSettingsOpen: false,
        isSkillsOpen: false,
        showChromeLinks: false,
        onRunSelected: _openRun,
        onRunDeleted: runVm.deleteRun,
        onNewChatTap: _newChat,
        onSettingsTap: () => onTabChanged(CompactTab.settings),
        onSkillsTap: () => onTabChanged(CompactTab.skills),
        onFormatTimeLabel: runVm.formatTimeLabel,
      ),
    );
  }

  Widget _buildApprovalsTab() {
    return ApprovalsPanel(
      approvals: runVm.approvals
          .map((a) => Map<String, dynamic>.from(a as Map))
          .toList(),
      onResolve: runVm.resolveApproval,
      onOpenRun: _openRun,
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
                tooltip: '翻译',
                onPressed: () => TranslationPage.open(context),
                icon: const Icon(Icons.translate_rounded),
              ),
            ZoraButton(
              variant: ZoraButtonVariant.ghost,
              onPressed: onNewChat,
              child: const Text('新对话'),
            ),
          ],
        ),
      ),
    );
  }
}
