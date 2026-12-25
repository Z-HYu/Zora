/// 应用外壳（Chrome）：布局与导航，不承载领域业务逻辑。
///
/// # 本文件包含
/// - 宽屏：顶栏 [TopHeader]、左侧 [LeftNavigationRail]、[ThreadListSidebar]
/// - 窄屏：[CompactChrome] 底栏五个 Control tab
/// - 中栏槽位：Skills / [RunPage]
/// - 右侧 helper 栏（窄窗按 [ShellLayout] 自动收起）；审批弹层入口
/// - Borrows the root [RunViewModel] adapter for the shared Runs projection.
///
/// # 状态更新
/// - 本地 UI 标志（settings/skills）用 [setState]，右栏由 [RightSidebarController] 管理
/// - Leaf consumers watch their own slices. The shell listens for effects only.
///
/// 总览见 `lib/README.md`。
library;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../features/approvals/approvals_sheet.dart';
import '../features/runs/run_page.dart';
import '../features/runs/run_providers.dart';
import '../features/runs/run_view_model.dart';
import '../features/runs/workspace_providers.dart';
import '../features/runs/widgets/run_composer.dart';
import '../features/runs/widgets/thread_list_sidebar.dart';
import '../features/runs/widgets/session_debug_sheet.dart';
import '../features/settings/settings_page.dart';
import '../features/settings/widgets/settings_surfaces.dart';
import '../features/skills/skill_models.dart';
import '../features/skills/skills_page.dart';
import '../features/translation/translation_page.dart';
import 'compact_chrome.dart';
import 'shell_layout.dart';
import 'widgets/app_toast.dart';
import 'widgets/left_navigation_rail.dart';
import 'widgets/right_sidebar.dart';
import 'widgets/top_header.dart';

/// Application chrome: layout + navigation only.
class ZoraAppShell extends ConsumerStatefulWidget {
  const ZoraAppShell({super.key, this.sidebarPanels = const {}});

  final Map<SidebarPanel, WidgetBuilder> sidebarPanels;

  @override
  ConsumerState<ZoraAppShell> createState() => _ZoraAppShellState();
}

class _ZoraAppShellState extends ConsumerState<ZoraAppShell> {
  late final RunViewModel _runVm;
  final _composerKey = GlobalKey<RunComposerState>();

  bool _isSettingsOpen = false;
  bool _isSkillsOpen = false;
  late final _sidebar = RightSidebarController(
    extensions: widget.sidebarPanels,
  );

  CompactTab _compactTab = CompactTab.control;

  @override
  void initState() {
    super.initState();
    _runVm = ref.read(runBindingProvider).viewModel;
    // Establish the baseline even for events delivered before the shell mounted.
    ref.listenManual(
      runProjectionProvider.select((s) {
        final id = s.selectedThreadId;
        return (s.scope, id, id == null ? null : s.timelineFor(id));
      }),
      (previous, next) {
        final (scope, id, timeline) = next;
        if (previous?.$1 != scope) _sidebar.observeThread(null, null);
        _sidebar.observeThread(id, timeline);
        if (id != null &&
            previous?.$2 != id &&
            (_isSettingsOpen || _isSkillsOpen)) {
          _goHome();
        }
      },
      fireImmediately: true,
    );
  }

  @override
  void didUpdateWidget(ZoraAppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.sidebarPanels != widget.sidebarPanels) {
      _sidebar.updateExtensions(widget.sidebarPanels);
    }
  }

  @override
  void dispose() {
    _sidebar.dispose();
    super.dispose();
  }

  void _showSettingsDialog() {
    setState(() => _isSettingsOpen = true);
    showDialog(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      builder: (context) {
        final palette = SettingsSurfacePalette.of(context);
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 28,
            vertical: 24,
          ),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 1040, maxHeight: 760),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: palette.outline),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.15),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: SettingsPage(onClose: () => Navigator.of(context).pop()),
            ),
          ),
        );
      },
    ).then((_) {
      if (mounted) setState(() => _isSettingsOpen = false);
    });
  }

  void _goHome() {
    setState(() {
      _isSettingsOpen = false;
      _isSkillsOpen = false;
    });
  }

  void _useSkill(SkillChoice choice) {
    final target = (_runVm.scope, _runVm.selectedThreadId);
    _goHome();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && target == (_runVm.scope, _runVm.selectedThreadId)) {
        _composerKey.currentState?.useSkill(choice);
      }
    });
  }

  void _goSkills() {
    setState(() {
      _isSkillsOpen = true;
      _isSettingsOpen = false;
    });
    _runVm.selectThread(null);
  }

  void _showApprovalsSheet() {
    showApprovalsSheet(
      context: context,
      onResolve: _runVm.resolveApproval,
      onOpenThread: (threadId) {
        setState(() {
          _isSettingsOpen = false;
          _isSkillsOpen = false;
        });
        _runVm.selectThread(threadId);
      },
    );
  }

  void _onDebugTap() {
    debugPrint('[Zora] Debug button pressed');
    showSessionDebugSheet(context: context, viewModel: _runVm);
  }

  void _toggleInspector() {
    final width = MediaQuery.sizeOf(context).width;
    final showing = ShellLayout.showInspector(
      width: width,
      userOpen: _sidebar.isOpen,
      userPinned: _sidebar.isPinned,
    );
    if (showing) {
      _sidebar.close();
    } else {
      _sidebar.show(_sidebar.panel);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(runProjectionProvider.select((s) => s.operations), (
      previous,
      next,
    ) {
      if (previous != null &&
          previous.values.any(
            (op) =>
                op.turn != null &&
                op.busy &&
                !next.containsKey(op.commandId) &&
                _runVm.wasThreadRemoved(op.threadId),
          )) {
        AppToast.info(context, '发送期间会话已删除。若要继续，请在新会话中重新发送。');
      }
      for (final op in next.values) {
        final message = op.message;
        if (message != null &&
            op.commandType != 'run.create' &&
            previous?[op.commandId]?.message != message) {
          if (op.failed) {
            AppToast.error(context, message);
          } else {
            AppToast.info(context, message);
          }
        }
      }
    });
    return RightSidebar(
      controller: _sidebar,
      child: Builder(builder: _buildChrome),
    );
  }

  Widget _buildChrome(BuildContext context) {
    final theme = ShadTheme.of(context);
    final bgColor = theme.colorScheme.muted;
    final width = MediaQuery.sizeOf(context).width;
    if (ShellLayout.isCompact(width)) {
      return CompactChrome(
        runVm: _runVm,
        composerKey: _composerKey,
        tab: _compactTab,
        onTabChanged: (tab) => setState(() => _compactTab = tab),
      );
    }
    final sidebar = RightSidebar.of(context);
    final showInspector = ShellLayout.showInspector(
      width: width,
      userOpen: sidebar.isOpen,
      userPinned: sidebar.isPinned,
    );
    final showRunList = ShellLayout.showRunList(width);

    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          Consumer(
            builder: (context, ref, _) {
              return TopHeader(
                approvalsCount: ref.watch(approvalCountProvider),
                isRightSidebarOpen: showInspector,
                onToggleRightSidebar: _toggleInspector,
                onApprovalsTap: _showApprovalsSheet,
                onDebugTap: _onDebugTap,
              );
            },
          ),
          Expanded(
            child: Row(
              children: [
                const SizedBox(width: 8),
                LeftNavigationRail(
                  isHomeActive: !_isSettingsOpen && !_isSkillsOpen,
                  isSkillsActive: _isSkillsOpen,
                  isSettingsActive: _isSettingsOpen,
                  onHomeTap: _goHome,
                  onTranslationTap: TranslationPage.supported
                      ? () => TranslationPage.open(context)
                      : null,
                  onSkillsTap: _goSkills,
                  onSettingsTap: _showSettingsDialog,
                ),
                Expanded(
                  child: Row(
                    children: [
                      if (showRunList) const SizedBox(width: 8),
                      if (showRunList) _buildLeftSidebarCard(),
                      Expanded(
                        child: Stack(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Expanded(
                                  child: Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      8,
                                      2,
                                      8,
                                      8,
                                    ),
                                    child: _buildCentralCard(theme),
                                  ),
                                ),
                                if (showInspector)
                                  _buildRightSidebarCard(theme),
                              ],
                            ),
                            if (!showInspector)
                              _buildFloatingToggleHandle(theme),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftSidebarCard() {
    // Seamlessly blends into the outer canvas background like the Stitch design.
    return SizedBox(
      width: 208,
      child: ThreadListSidebar(
        isSettingsOpen: _isSettingsOpen,
        isSkillsOpen: _isSkillsOpen,
        onThreadSelected: (threadId) {
          setState(() {
            _isSettingsOpen = false;
            _isSkillsOpen = false;
          });
          _runVm.selectThread(threadId);
        },
        onThreadDeleted: _runVm.deleteThread,
        onThreadRenamed: _runVm.renameThread,
        onNewChatTap: () {
          setState(() {
            _isSettingsOpen = false;
            _isSkillsOpen = false;
          });
          _runVm.selectThread(null);
        },
        onSettingsTap: _showSettingsDialog,
        onSkillsTap: _goSkills,
        onFormatTimeLabel: _runVm.formatTimeLabel,
      ),
    );
  }

  Widget _workspaceCard(ShadThemeData theme, Widget child) {
    const radius = BorderRadius.all(Radius.circular(24));
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: radius,
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: ClipRRect(borderRadius: radius, child: child),
    );
  }

  Widget _buildCentralCard(ShadThemeData theme) => _workspaceCard(
    theme,
    _isSkillsOpen
        ? SkillsPage(onClose: _goHome, onUseSkill: _useSkill)
        : RunPage(
            viewModel: _runVm,
            composerKey: _composerKey,
            showComposer: !_isSettingsOpen,
          ),
  );

  Widget _buildRightSidebarCard(ShadThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 2, 8, 8),
      child: SizedBox(
        width: 256,
        child: _workspaceCard(
          theme,
          Consumer(
            builder: (context, ref, _) {
              final (scope, selectedId) = ref.watch(
                runProjectionProvider.select(
                  (s) => (s.scope, s.selectedThreadId),
                ),
              );
              return RightSidebarHost(
                preferredPanel: _isSkillsOpen ? SidebarPanel.media : null,
                selectedThreadId: selectedId,
                timelineState: selectedId != null
                    ? ref.watch(
                        threadTimelineProvider((
                          scope: scope,
                          threadId: selectedId,
                        )),
                      )
                    : null,
                onReveal: _runVm.revealArtifact,
                onAttach: _isSkillsOpen || _isSettingsOpen
                    ? null
                    : (files) {
                        if (scope == _runVm.scope &&
                            selectedId == _runVm.selectedThreadId) {
                          _composerKey.currentState?.addFiles(files);
                        }
                      },
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildFloatingToggleHandle(ShadThemeData theme) {
    final handleBg = theme.colorScheme.card;
    final textColor = theme.colorScheme.mutedForeground;
    final borderColor = theme.colorScheme.border;

    return Positioned(
      right: 0,
      top: MediaQuery.of(context).size.height / 2 - 60,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: _toggleInspector,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
            decoration: BoxDecoration(
              color: handleBg,
              border: Border.all(color: borderColor),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(8),
                bottomLeft: Radius.circular(8),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.1),
                  blurRadius: 4,
                  offset: const Offset(-2, 0),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.keyboard_double_arrow_left,
                  size: 14,
                  color: textColor,
                ),
                const SizedBox(height: 8),
                RotatedBox(
                  quarterTurns: 3,
                  child: Text(
                    _sidebar.panel.name.toUpperCase(),
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.5,
                      color: textColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
