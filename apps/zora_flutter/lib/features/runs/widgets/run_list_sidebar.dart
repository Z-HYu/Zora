/// 左侧 run 历史 / 分组列表（原 LeftSidebar）。
///
/// # 本文件包含
/// - 搜索过滤、按 security / test / core 分组展示
/// - 选中 run、新建对话、跳转 skills/settings 的回调（导航由 shell 处理）
/// - 纯展示：runs 数据由外部（[RunViewModel]）注入
///
/// # 未来扩展
/// - 分组规则可配置或按 project 维度（需后端 metadata）
/// - 虚拟滚动：runs 很多时替换 List 结构
/// - 右键菜单：rename / pin / delete（命令走 Repository）
/// - 与 skills/settings 入口解耦：导航 item 可上移到 shell rail
///
/// 兼容：`ui/widgets/left_sidebar.dart` re-export。
library;

import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';

import '../../../ui/widgets/app_toast.dart';

class RunListSidebar extends StatefulWidget {
  final List<Map<String, dynamic>> runs;
  final String? selectedRunId;
  final bool isSettingsOpen;
  final bool isSkillsOpen;
  final void Function(String) onRunSelected;
  final void Function(String)? onRunDeleted;
  final VoidCallback onNewChatTap;
  final VoidCallback onSettingsTap;
  final VoidCallback onSkillsTap;
  final String Function(int?) onFormatTimeLabel;

  /// Compact Control 底栏已有技能/设置入口时关掉侧栏重复链接。
  final bool showChromeLinks;

  const RunListSidebar({
    super.key,
    required this.runs,
    required this.selectedRunId,
    required this.isSettingsOpen,
    required this.isSkillsOpen,
    required this.onRunSelected,
    this.onRunDeleted,
    required this.onNewChatTap,
    required this.onSettingsTap,
    required this.onSkillsTap,
    required this.onFormatTimeLabel,
    this.showChromeLinks = true,
  });

  @override
  State<RunListSidebar> createState() => _RunListSidebarState();
}

class _RunListSidebarState extends State<RunListSidebar> {
  String _searchQuery = '';
  final Map<String, bool> _folderExpanded = {
    'zora': true,
    'test': true,
    'security': true,
  };

  String? _hoveredRunId;
  bool _hoveredNewChat = false;
  String? _hoveredToolLink;

  String _cleanTitle(String? rawTitle) {
    if (rawTitle == null) return 'Untitled Run';
    String clean = rawTitle.replaceFirst(RegExp(r'^(清理任务|测试任务):\s*'), '');
    if ((clean.startsWith('"') && clean.endsWith('"')) ||
        (clean.startsWith("'") && clean.endsWith("'"))) {
      if (clean.length >= 2) {
        clean = clean.substring(1, clean.length - 1);
      }
    }
    return clean.trim();
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final sidebarBg = theme.colorScheme.muted;
    final borderColor = theme.colorScheme.border;
    final headingColor = theme.colorScheme.mutedForeground;
    final activeTextColor = theme.colorScheme.foreground;
    final inactiveTextColor = theme.colorScheme.mutedForeground;

    // Group runs dynamically
    final filteredRuns = widget.runs.where((r) {
      if (_searchQuery.isEmpty) return true;
      final title = r['title']?.toString().toLowerCase() ?? '';
      return title.contains(_searchQuery.toLowerCase());
    }).toList();

    final securityRuns = filteredRuns
        .where((r) => r['status'] == 'waiting_for_approval')
        .toList();
    final cleanupRuns = filteredRuns
        .where(
          (r) =>
              r['status'] != 'waiting_for_approval' &&
              ((r['title']?.toString().toLowerCase().contains('测试') ?? false) ||
                  (r['title']?.toString().toLowerCase().contains('清理') ??
                      false) ||
                  (r['title']?.toString().toLowerCase().contains('clean') ??
                      false) ||
                  (r['title']?.toString().toLowerCase().contains('test') ??
                      false)),
        )
        .toList();
    final coreRuns = filteredRuns
        .where(
          (r) =>
              r['status'] != 'waiting_for_approval' && !cleanupRuns.contains(r),
        )
        .toList();

    final isHomeActive =
        widget.selectedRunId == null &&
        !widget.isSettingsOpen &&
        !widget.isSkillsOpen;

    return Container(
      color: sidebarBg,
      child: Column(
        children: [
          // Sidebar top tools: New chat, search task input, plugin/automation buttons
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Column(
              children: [
                // New Chat button
                MouseRegion(
                  onEnter: (_) => setState(() => _hoveredNewChat = true),
                  onExit: (_) => setState(() => _hoveredNewChat = false),
                  cursor: SystemMouseCursors.click,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: widget.onNewChatTap,
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 140),
                      curve: Curves.easeOut,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: isHomeActive
                            ? theme.colorScheme.card.withValues(alpha: 0.9)
                            : (_hoveredNewChat
                                  ? theme.colorScheme.card.withValues(
                                      alpha: 0.65,
                                    )
                                  : theme.colorScheme.card.withValues(
                                      alpha: 0.0,
                                    )),
                        borderRadius: BorderRadius.circular(999),
                        border: isHomeActive
                            ? Border.all(
                                color: borderColor.withValues(alpha: 0.7),
                              )
                            : null,
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.add, size: 16, color: activeTextColor),
                          const SizedBox(width: 8),
                          Text(
                            '新对话',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: activeTextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),

                // Search Input field
                Container(
                  height: 30,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.card.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: borderColor.withValues(alpha: 0.65),
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      Icon(Icons.search, size: 14, color: headingColor),
                      const SizedBox(width: 6),
                      Expanded(
                        child: TextField(
                          onChanged: (val) {
                            setState(() {
                              _searchQuery = val;
                            });
                          },
                          decoration: const InputDecoration(
                            hintText: '搜索历史任务...',
                            hintStyle: TextStyle(
                              fontSize: 11,
                              color: Colors.grey,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          style: TextStyle(
                            fontSize: 11,
                            color: activeTextColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.showChromeLinks) ...[
                  const SizedBox(height: 12),
                  _buildSidebarToolLink(
                    Icons.explore_outlined,
                    '插件',
                    activeTextColor,
                    onTap: () {},
                  ),
                  const SizedBox(height: 2),
                  _buildSidebarToolLink(
                    Icons.extension_outlined,
                    '技能管理',
                    (widget.selectedRunId == null &&
                            !widget.isSettingsOpen &&
                            widget.isSkillsOpen)
                        ? theme.colorScheme.primary
                        : activeTextColor,
                    onTap: widget.onSkillsTap,
                  ),
                  const SizedBox(height: 2),
                  _buildSidebarToolLink(
                    Icons.bolt_outlined,
                    '自动化',
                    activeTextColor,
                    onTap: () {},
                  ),
                ],
              ],
            ),
          ),

          Divider(
            height: 1,
            indent: 12,
            endIndent: 12,
            color: borderColor.withValues(alpha: 0.45),
          ),

          // Projects/Runs list tree folder accordion
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '项目 / 运行历史',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: headingColor,
                          letterSpacing: 1.0,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.muted,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          'Local',
                          style: TextStyle(
                            fontSize: 8,
                            fontWeight: FontWeight.bold,
                            color: headingColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),

                // Folder 1: Zora Core Runs
                _buildFolderSection('zora', 'Zora 核心线程', coreRuns),
                const SizedBox(height: 8),

                // Folder 2: Cleanup Tasks
                _buildFolderSection('test', '测试与清理任务', cleanupRuns),
                const SizedBox(height: 8),

                // Folder 3: Security Approvals
                _buildFolderSection('security', '安全隔离审批 (待授权)', securityRuns),
              ],
            ),
          ),

          if (widget.showChromeLinks)
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 12),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: Material(
                          color: theme.colorScheme.card.withValues(alpha: 0),
                          child: InkWell(
                            onTap: widget.onSettingsTap,
                            mouseCursor: SystemMouseCursors.click,
                            borderRadius: BorderRadius.circular(999),
                            hoverColor: theme.colorScheme.accent.withValues(
                              alpha: 0.65,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.settings_outlined,
                                    size: 14,
                                    color: inactiveTextColor,
                                  ),
                                  const SizedBox(width: 6),
                                  Flexible(
                                    child: Text(
                                      '系统设置',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: inactiveTextColor,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Material(
                        color: theme.colorScheme.primary.withValues(alpha: 0),
                        child: InkWell(
                          onTap: () {
                            AppToast.loading(
                              context,
                              '正在启动订阅通道…',
                              title: 'Zora Plus',
                            );
                          },
                          mouseCursor: SystemMouseCursors.click,
                          borderRadius: BorderRadius.circular(999),
                          hoverColor: theme.colorScheme.primary.withValues(
                            alpha: 0.16,
                          ),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.1,
                              ),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.22,
                                ),
                              ),
                            ),
                            child: Text(
                              '💎 升级 Plus',
                              style: TextStyle(
                                fontSize: 10,
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSidebarToolLink(
    IconData icon,
    String label,
    Color activeColor, {
    required VoidCallback onTap,
  }) {
    final theme = ShadTheme.of(context);
    final isHovered = _hoveredToolLink == label;

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredToolLink = label),
      onExit: (_) => setState(() => _hoveredToolLink = null),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: isHovered
                ? theme.colorScheme.accent.withValues(alpha: 0.72)
                : theme.colorScheme.accent.withValues(alpha: 0.0),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            children: [
              Icon(icon, size: 15, color: activeColor),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.normal,
                  color: activeColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFolderSection(String key, String title, List<dynamic> runs) {
    final isExpanded = _folderExpanded[key] ?? true;

    return Column(
      children: [
        _buildFolderHeader(key, title, runs.length),
        if (isExpanded)
          Padding(
            padding: const EdgeInsets.only(left: 12, top: 2),
            child: Column(
              children: runs.map((run) => _buildRunItem(run)).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildFolderHeader(String key, String title, int count) {
    final isExpanded = _folderExpanded[key] ?? true;
    final theme = ShadTheme.of(context);
    final headingColor = theme.colorScheme.mutedForeground;
    final labelColor = theme.colorScheme.foreground;

    return InkWell(
      onTap: () {
        setState(() {
          _folderExpanded[key] = !isExpanded;
        });
      },
      mouseCursor: SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(4),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 8),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Row(
                children: [
                  Icon(
                    isExpanded
                        ? Icons.keyboard_arrow_down
                        : Icons.keyboard_arrow_right,
                    size: 14,
                    color: headingColor,
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    isExpanded
                        ? Icons.folder_open_outlined
                        : Icons.folder_outlined,
                    size: 14,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: labelColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            Text('$count', style: TextStyle(fontSize: 10, color: headingColor)),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteRun(dynamic run) async {
    final id = run['id']?.toString();
    if (id == null || widget.onRunDeleted == null) return;
    final title = _cleanTitle(run['title']?.toString());
    final theme = ShadTheme.of(context);
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (ctx) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          title: const Text(
            '确认删除会话？',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          content: Text(
            '将永久删除「$title」及其全部消息与事件记录。\n此操作不可恢复。',
            style: TextStyle(
              fontSize: 13,
              height: 1.45,
              color: theme.colorScheme.mutedForeground,
            ),
          ),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: Text(
                '取消',
                style: TextStyle(color: theme.colorScheme.mutedForeground),
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: Text(
                '确认删除',
                style: TextStyle(
                  color: theme.colorScheme.destructive,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        );
      },
    );
    if (ok == true && mounted) {
      widget.onRunDeleted!(id);
    }
  }

  Widget _buildRunItem(dynamic run) {
    final isSelected = run['id'] == widget.selectedRunId;
    final theme = ShadTheme.of(context);
    final textSelected = theme.colorScheme.primary;
    final textNormal = theme.colorScheme.mutedForeground;
    final isHovered = run['id'] == _hoveredRunId;
    final itemBg = isSelected
        ? theme.colorScheme.primary.withValues(alpha: 0.14)
        : (isHovered
              ? theme.colorScheme.accent.withValues(alpha: 0.65)
              : theme.colorScheme.accent.withValues(alpha: 0.0));

    Color bulletColor;
    switch (run['status']?.toString().toLowerCase()) {
      case 'running':
        bulletColor = Colors.blue;
        break;
      case 'paused':
        bulletColor = Colors.orange;
        break;
      case 'completed':
        bulletColor = Colors.green;
        break;
      case 'waiting_for_approval':
        bulletColor = Colors.amber;
        break;
      case 'failed':
        bulletColor = Colors.red;
        break;
      default:
        bulletColor = Colors.grey;
    }

    // One hover background only (AnimatedContainer). No Material/InkWell splash.
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredRunId = run['id'] as String),
      onExit: (_) => setState(() => _hoveredRunId = null),
      cursor: SystemMouseCursors.click,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 1.5),
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
        decoration: BoxDecoration(
          color: itemBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => widget.onRunSelected(run['id'] as String),
                child: Row(
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        color: bulletColor,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _cleanTitle(run['title']?.toString()),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isSelected
                              ? FontWeight.w600
                              : FontWeight.normal,
                          color: isSelected ? textSelected : textNormal,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (isHovered && widget.onRunDeleted != null)
              GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => _confirmDeleteRun(run),
                child: Tooltip(
                  message: '删除会话',
                  child: Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      Icons.delete_outline_rounded,
                      size: 14,
                      color: theme.colorScheme.destructive,
                    ),
                  ),
                ),
              )
            else
              Text(
                widget.onFormatTimeLabel(run['createdAt'] as int?),
                style: TextStyle(
                  fontSize: 9,
                  color: theme.colorScheme.mutedForeground,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
