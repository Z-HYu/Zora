/// 应用外壳（Chrome）：布局与导航，不承载领域业务逻辑。
///
/// # 本文件包含
/// - 宽屏：顶栏 [TopHeader]、左侧 [LeftNavigationRail]、[RunListSidebar]
/// - 窄屏：[CompactChrome] 底栏五个 Control tab
/// - 中栏槽位：Skills / [RunPage]
/// - 右侧 helper 栏（窄窗按 [ShellLayout] 自动收起）；审批弹层入口
/// - 持有并启动 [RunViewModel]（工作区唯一事件订阅源）
///
/// # 状态更新
/// - 本地 UI 标志（settings/skills/sidebar）用 [setState]
/// - RunViewModel 数据用 [ListenableBuilder] 订阅，**禁止**在 listener 里
///   对整页 setState（会导致持续 rebuild，点不中 header 按钮）
///
/// 总览见 `lib/README.md`。
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../features/approvals/approvals_sheet.dart';
import '../features/runs/run_page.dart';
import '../features/runs/run_view_model.dart';
import '../features/runs/widgets/run_composer.dart';
import '../features/runs/widgets/run_list_sidebar.dart';
import '../features/runs/widgets/session_debug_sheet.dart';
import '../features/settings/settings_page.dart';
import '../features/settings/widgets/settings_surfaces.dart';
import '../features/skills/skills_page.dart';
import 'compact_chrome.dart';
import 'shell_layout.dart';
import 'widgets/left_navigation_rail.dart';
import 'widgets/right_sidebar.dart';
import 'widgets/top_header.dart';

/// Application chrome: layout + navigation only.
class ZoraAppShell extends StatefulWidget {
  const ZoraAppShell({super.key});

  @override
  State<ZoraAppShell> createState() => _ZoraAppShellState();
}

class _ZoraAppShellState extends State<ZoraAppShell> {
  late final RunViewModel _runVm;
  final _composerKey = GlobalKey<RunComposerState>();
  String? _lastKnownSelectedRunId;

  bool _isSettingsOpen = false;
  bool _isSkillsOpen = false;
  bool _isRightSidebarOpen = true;

  /// User explicitly opened the inspector on a narrow window.
  bool _inspectorPinned = false;

  CompactTab _compactTab = CompactTab.control;

  @override
  void initState() {
    super.initState();
    _runVm = RunViewModel()..start();
    // Only reacts to selection changes for local nav flags — not full rebuilds.
    _runVm.addListener(_onSelectionMaybeChanged);
  }

  void _onSelectionMaybeChanged() {
    final selected = _runVm.selectedRunId;
    if (selected == null || selected == _lastKnownSelectedRunId) return;
    _lastKnownSelectedRunId = selected;
    if (!_isSettingsOpen && !_isSkillsOpen) return;
    // Close settings/skills when a new run is selected (e.g. run.started).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (_isSettingsOpen || _isSkillsOpen) {
        setState(() {
          _isSettingsOpen = false;
          _isSkillsOpen = false;
        });
      }
    });
  }

  @override
  void dispose() {
    _runVm.removeListener(_onSelectionMaybeChanged);
    _runVm.dispose();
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
              border: Border.all(
                color: palette.outline,
              ),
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

  void _goSkills() {
    setState(() {
      _isSkillsOpen = true;
      _isSettingsOpen = false;
    });
    _runVm.selectRun(null);
  }

  void _showApprovalsSheet() {
    showApprovalsSheet(
      context: context,
      listenable: _runVm,
      approvalsOf: () => _runVm.approvals
          .map((a) => Map<String, dynamic>.from(a as Map))
          .toList(),
      onResolve: (id, decision) {
        _runVm.resolveApproval(id, decision);
      },
      onOpenRun: (runId) {
        setState(() {
          _isSettingsOpen = false;
          _isSkillsOpen = false;
        });
        _runVm.selectRun(runId);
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
      userOpen: _isRightSidebarOpen,
      userPinned: _inspectorPinned,
    );
    setState(() {
      if (showing) {
        _isRightSidebarOpen = false;
        _inspectorPinned = false;
      } else {
        _isRightSidebarOpen = true;
        _inspectorPinned = true;
      }
    });
  }

  @override
  Widget build(BuildContext context) {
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
    final showInspector = ShellLayout.showInspector(
      width: width,
      userOpen: _isRightSidebarOpen,
      userPinned: _inspectorPinned,
    );
    final showRunList = ShellLayout.showRunList(width);

    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // Header listens to VM for approval count only — not shell setState.
          ListenableBuilder(
            listenable: _runVm,
            builder: (context, _) {
              return TopHeader(
                approvalsCount: _runVm.approvals.length,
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
                LeftNavigationRail(
                  isHomeActive: !_isSettingsOpen && !_isSkillsOpen,
                  isSkillsActive: _isSkillsOpen,
                  isSettingsActive: _isSettingsOpen,
                  onHomeTap: _goHome,
                  onSkillsTap: _goSkills,
                  onSettingsTap: _showSettingsDialog,
                ),
                Expanded(
                  // Body rebuilds when runs/selection change without touching header setState path.
                  child: ListenableBuilder(
                    listenable: _runVm,
                    builder: (context, _) {
                      return Row(
                        children: [
                          if (showRunList) _buildLeftSidebarCard(theme),
                          Expanded(
                            child: Stack(
                              children: [
                                Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    Expanded(
                                      child: Padding(
                                        padding: EdgeInsets.fromLTRB(
                                          8,
                                          4,
                                          showInspector ? 10 : 12,
                                          12,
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
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLeftSidebarCard(ShadThemeData theme) {
    final runsList = _runVm.runs
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();

    // Seamlessly blends into the outer canvas background like the Stitch design.
    return SizedBox(
      width: 228,
      child: RunListSidebar(
        runs: runsList,
        selectedRunId: _runVm.selectedRunId,
        isSettingsOpen: _isSettingsOpen,
        isSkillsOpen: _isSkillsOpen,
        onRunSelected: (runId) {
          setState(() {
            _isSettingsOpen = false;
            _isSkillsOpen = false;
          });
          _runVm.selectRun(runId);
        },
        onRunDeleted: (runId) {
          _runVm.deleteRun(runId);
        },
        onNewChatTap: () {
          setState(() {
            _isSettingsOpen = false;
            _isSkillsOpen = false;
          });
          _runVm.selectRun(null);
        },
        onSettingsTap: _showSettingsDialog,
        onSkillsTap: _goSkills,
        onFormatTimeLabel: _runVm.formatTimeLabel,
      ),
    );
  }

  Widget _buildCentralCard(ShadThemeData theme) {
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: theme.colorScheme.border.withValues(alpha: 0.7),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 14,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: _isSkillsOpen
            ? SkillsPage(onClose: () => setState(() => _isSkillsOpen = false))
            : RunPage(
                viewModel: _runVm,
                composerKey: _composerKey,
                showComposer: !_isSettingsOpen && !_isSkillsOpen,
              ),
      ),
    );
  }

  Widget _buildRightSidebarCard(ShadThemeData theme) {
    final selectedId = _runVm.selectedRunId;
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 4, 12, 12),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        width: _isRightSidebarOpen ? 280 : 0,
        decoration: BoxDecoration(
          color: theme.colorScheme.card,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: theme.colorScheme.border.withValues(alpha: 0.7),
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: RightSidebar(
            selectedRunId: selectedId,
            timelineState:
                selectedId != null ? _runVm.timelineFor(selectedId) : null,
            onClose: () => setState(() {
              _isRightSidebarOpen = false;
              _inspectorPinned = false;
            }),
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
          onTap: () {
            setState(() {
              _isRightSidebarOpen = true;
              _inspectorPinned = true;
            });
          },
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
                    'TRACE',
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
