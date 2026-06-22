import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../agent_client/agent_client.dart';
import 'pages/pages.dart';
import 'widgets/run_timeline.dart';
import '../main.dart';

class ZoraAppShell extends StatefulWidget {
  const ZoraAppShell({super.key});

  @override
  State<ZoraAppShell> createState() => _ZoraAppShellState();
}

class _ZoraAppShellState extends State<ZoraAppShell>
    with SingleTickerProviderStateMixin {
  List<dynamic> _runs = [];
  List<dynamic> _approvals = [];
  String? _selectedRunId;
  bool _isSettingsOpen = false;
  bool _isSkillsOpen = false;
  bool _isRightSidebarOpen = true;
  String _searchQuery = '';
  StreamSubscription<ZoraEvent>? _eventSub;
  StreamSubscription<bool>? _connSub;

  final _inputController = TextEditingController();

  final Map<String, bool> _folderExpanded = {
    'zora': true,
    'test': true,
    'security': true,
  };

  @override
  void initState() {
    super.initState();
    _eventSub = AgentClient().events.listen((event) {
      if (event.isReplay) return;
      if (event.type == 'run.list_response') {
        if (mounted) {
          setState(() {
            _runs = event.payload['runs'] as List<dynamic>;
          });
        }
      } else if (event.type == 'run.started') {
        AgentClient().fetchRuns();
        if (mounted) {
          setState(() {
            _selectedRunId = event.runId;
            _isSettingsOpen = false;
            _isSkillsOpen = false;
          });
        }
      } else if (event.type == 'run.completed' ||
          event.type == 'run.failed' ||
          event.type == 'run.status_changed') {
        AgentClient().fetchRuns();
      } else if (event.type == 'approval.list_response') {
        if (mounted) {
          setState(() {
            _approvals = event.payload['approvals'] as List<dynamic>;
          });
        }
      } else if (event.type == 'approval.requested' ||
          event.type == 'approval.resolved') {
        AgentClient().fetchPendingApprovals();
        AgentClient().fetchRuns();
      }
    });

    _connSub = AgentClient().connectionStatus.listen((connected) {
      if (connected) {
        AgentClient().fetchRuns();
        AgentClient().fetchPendingApprovals();
      }
    });

    // Also fetch immediately in case it is already connected
    if (AgentClient().isConnected) {
      AgentClient().fetchRuns();
      AgentClient().fetchPendingApprovals();
    }
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _connSub?.cancel();
    _inputController.dispose();
    super.dispose();
  }

  void _submitPrompt() {
    final prompt = _inputController.text.trim();
    if (prompt.isEmpty) return;

    AgentClient().createRun(prompt, runId: _selectedRunId);
    _inputController.clear();
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ShadToaster.of(
      context,
    ).show(ShadToast(description: Text('已复制代码段: $label')));
  }

  String _formatTimeLabel(int? timestamp) {
    if (timestamp == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inSeconds < 10) return '1秒前';
    if (diff.inMinutes < 1) return '刚刚';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分钟前';
    if (diff.inHours < 24) return '${diff.inHours}小时前';
    return '${dt.month}-${dt.day}';
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, themeMode, child) {
        final isDark = themeMode == ThemeMode.dark;
        final bgColor = isDark
            ? const Color(0xFF0F0F11)
            : const Color(0xFFF9FAFB);
        final borderColor = isDark
            ? const Color(0xFF27272A)
            : const Color(0xFFE4E4E7);

        return Scaffold(
          backgroundColor: bgColor,
          body: Column(
            children: [
              // Top macOS Window Shell Header
              _buildTopHeader(isDark, borderColor),

              // Bottom body row layout containing left-sidebar, central console, and right-helper
              Expanded(
                child: Stack(
                  children: [
                    Row(
                      children: [
                        // Left Sidebar Navigation
                        _buildLeftSidebar(isDark, borderColor),

                        // Central Main Content Pane
                        Expanded(
                          child: Column(
                            children: [
                              Expanded(child: _buildCentralContentPane()),
                              // Integrated bottom terminal output area and prompt input bar
                              if (!_isSettingsOpen && !_isSkillsOpen)
                                _buildBottomInputArea(isDark, borderColor),
                            ],
                          ),
                        ),

                        // Right Collapsible Flutter Code Helper
                        _buildRightSidebar(isDark, borderColor),
                      ],
                    ),

                    // Floating toggle button when right helper collapsed
                    if (!_isRightSidebarOpen)
                      _buildFloatingToggleHandle(isDark, borderColor),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildTopHeader(bool isDark, Color borderColor) {
    final textColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF71717A);
    final headerBg = isDark ? const Color(0xFF151518) : Colors.white;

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
              // OS Dots mimicking macOS window controls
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
              const PulsingDot(color: Color(0xFF10B981)),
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
              if (_approvals.isNotEmpty) ...[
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
                    '${_approvals.length} 个审批挂起',
                    style: const TextStyle(
                      fontSize: 10,
                      color: Colors.amber,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              IconButton(
                icon: Icon(
                  isDark ? Icons.wb_sunny_outlined : Icons.nightlight_outlined,
                  size: 15,
                  color: textColor,
                ),
                onPressed: () {
                  themeModeNotifier.value = isDark
                      ? ThemeMode.light
                      : ThemeMode.dark;
                },
                tooltip: '切换主题',
                splashRadius: 18,
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
              ),
              const SizedBox(width: 16),
              IconButton(
                icon: Icon(
                  _isRightSidebarOpen
                      ? Icons.arrow_circle_right_outlined
                      : Icons.arrow_circle_left_outlined,
                  size: 15,
                  color: textColor,
                ),
                onPressed: () {
                  setState(() {
                    _isRightSidebarOpen = !_isRightSidebarOpen;
                  });
                },
                tooltip: _isRightSidebarOpen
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

  Widget _buildLeftSidebar(bool isDark, Color borderColor) {
    final sidebarBg = isDark
        ? const Color(0xFF121214)
        : const Color(0xFFF4F4F5);
    final headingColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF71717A);
    final activeTextColor = isDark ? Colors.white : const Color(0xFF18181B);
    final inactiveTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF71717A);

    // Group runs dynamically
    final filteredRuns = _runs.where((r) {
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

    return Container(
      width: 260,
      decoration: BoxDecoration(
        color: sidebarBg,
        border: Border(right: BorderSide(color: borderColor)),
      ),
      child: Column(
        children: [
          // Sidebar top tools: New chat, search task input, plugin/automation buttons
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                // New Chat button
                InkWell(
                  onTap: () {
                    setState(() {
                      _selectedRunId = null;
                      _isSettingsOpen = false;
                      _isSkillsOpen = false;
                    });
                  },
                  mouseCursor: SystemMouseCursors.click,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color:
                          (_selectedRunId == null &&
                              !_isSettingsOpen &&
                              !_isSkillsOpen)
                          ? (isDark ? const Color(0xFF27272A) : Colors.white)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border:
                          (_selectedRunId == null &&
                              !_isSettingsOpen &&
                              !_isSkillsOpen)
                          ? Border.all(color: borderColor)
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
                const SizedBox(height: 12),

                // Search Input field
                Container(
                  height: 32,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF18181B) : Colors.white,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: borderColor),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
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
                const SizedBox(height: 12),

                // Plugin, Skills & Automation rows
                _buildSidebarToolLink(
                  Icons.explore_outlined,
                  '插件',
                  isDark,
                  activeTextColor,
                ),
                const SizedBox(height: 2),
                _buildSidebarToolLink(
                  Icons.extension_outlined,
                  '技能管理',
                  isDark,
                  (_selectedRunId == null && !_isSettingsOpen && _isSkillsOpen)
                      ? (isDark
                            ? const Color(0xFF818CF8)
                            : const Color(0xFF4F46E5))
                      : activeTextColor,
                  onTap: () {
                    setState(() {
                      _isSkillsOpen = true;
                      _isSettingsOpen = false;
                      _selectedRunId = null;
                    });
                  },
                ),
                const SizedBox(height: 2),
                _buildSidebarToolLink(
                  Icons.bolt_outlined,
                  '自动化',
                  isDark,
                  activeTextColor,
                ),
              ],
            ),
          ),

          const Divider(height: 1),

          // Projects/Runs list tree folder accordion
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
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
                          color: isDark
                              ? const Color(0xFF27272A)
                              : const Color(0xFFE4E4E7),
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
                _buildFolderSection(
                  'zora',
                  'Zora 核心线程',
                  coreRuns,
                  isDark,
                  borderColor,
                ),
                const SizedBox(height: 8),

                // Folder 2: Cleanup Tasks
                _buildFolderSection(
                  'test',
                  '测试与清理任务',
                  cleanupRuns,
                  isDark,
                  borderColor,
                ),
                const SizedBox(height: 8),

                // Folder 3: Security Approvals
                _buildFolderSection(
                  'security',
                  '安全隔离审批 (待授权)',
                  securityRuns,
                  isDark,
                  borderColor,
                ),
              ],
            ),
          ),

          // Sidebar bottom Action Center (System Settings, Upgrade Plus)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: borderColor)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    InkWell(
                      onTap: () {
                        setState(() {
                          _isSettingsOpen = true;
                          _selectedRunId = null;
                          _isSkillsOpen = false;
                        });
                      },
                      mouseCursor: SystemMouseCursors.click,
                      borderRadius: BorderRadius.circular(6),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.settings_outlined,
                              size: 15,
                              color: inactiveTextColor,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '系统设置',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: inactiveTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: () {
                        ShadToaster.of(context).show(
                          const ShadToast(
                            description: Text('正在启动 Zora Plus 订阅通道...'),
                          ),
                        );
                      },
                      mouseCursor: SystemMouseCursors.click,
                      borderRadius: BorderRadius.circular(6),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF312E81)
                              : const Color(0xFFEEF2FF),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFF4338CA)
                                : const Color(0xFFC7D2FE),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Text(
                              '💎 升级 Plus',
                              style: TextStyle(
                                fontSize: 10,
                                color: Color(0xFF818CF8),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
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
    bool isDark,
    Color textColor, {
    VoidCallback? onTap,
  }) {
    return InkWell(
      onTap: onTap ?? () {},
      mouseCursor: SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 15, color: textColor.withOpacity(0.6)),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(fontSize: 12, color: textColor.withOpacity(0.8)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFolderSection(
    String key,
    String title,
    List<dynamic> runs,
    bool isDark,
    Color borderColor,
  ) {
    final isExpanded = _folderExpanded[key] ?? true;

    return Column(
      children: [
        _buildFolderHeader(key, title, runs.length, isDark),
        if (isExpanded)
          Container(
            margin: const EdgeInsets.only(left: 12, top: 2),
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: borderColor)),
            ),
            child: Column(
              children: runs.map((run) => _buildRunItem(run, isDark)).toList(),
            ),
          ),
      ],
    );
  }

  Widget _buildFolderHeader(String key, String title, int count, bool isDark) {
    final isExpanded = _folderExpanded[key] ?? true;
    final headingColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF71717A);
    final labelColor = isDark ? Colors.white : const Color(0xFF18181B);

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
            Row(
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
                  color: isDark
                      ? const Color(0xFF818CF8)
                      : const Color(0xFF4F46E5),
                ),
                const SizedBox(width: 6),
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: labelColor,
                  ),
                ),
              ],
            ),
            Text('$count', style: TextStyle(fontSize: 10, color: headingColor)),
          ],
        ),
      ),
    );
  }

  Widget _buildRunItem(dynamic run, bool isDark) {
    final isSelected = run['id'] == _selectedRunId;
    final textSelected = isDark
        ? const Color(0xFF818CF8)
        : const Color(0xFF4F46E5);
    final textNormal = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF52525B);
    final itemBg = isSelected
        ? (isDark ? const Color(0xFF1E1E24) : const Color(0xFFEEF2FF))
        : Colors.transparent;

    Color bulletColor;
    switch (run['status']?.toString().toLowerCase()) {
      case 'running':
        bulletColor = Colors.blue;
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

    return InkWell(
      onTap: () {
        setState(() {
          _selectedRunId = run['id'] as String;
          _isSettingsOpen = false;
          _isSkillsOpen = false;
        });
      },
      mouseCursor: SystemMouseCursors.click,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.symmetric(vertical: 2),
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
        decoration: BoxDecoration(
          color: itemBg,
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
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
                      run['title']?.toString() ?? 'Untitled Run',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isSelected
                            ? FontWeight.bold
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
            const SizedBox(width: 4),
            Text(
              _formatTimeLabel(run['createdAt'] as int?),
              style: TextStyle(
                fontSize: 9,
                color: isDark
                    ? const Color(0xFF52525B)
                    : const Color(0xFFA1A1AA),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCentralContentPane() {
    if (_isSettingsOpen) {
      return SettingsWorkspace(
        onClose: () {
          setState(() {
            _isSettingsOpen = false;
          });
        },
      );
    }

    if (_isSkillsOpen) {
      return SkillsWorkspace(
        onClose: () {
          setState(() {
            _isSkillsOpen = false;
          });
        },
      );
    }

    if (_selectedRunId == null) {
      return WelcomeHomeConsole(
        onSuggestionClick: (prompt) {
          _inputController.text = prompt;
        },
      );
    }

    // Active Run log timeline screen
    final runObj = _runs.firstWhere(
      (r) => r['id'] == _selectedRunId,
      orElse: () => null,
    );
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final headerBg = isDark ? const Color(0xFF121214) : Colors.white;
    final borderColor = isDark
        ? const Color(0xFF27272A)
        : const Color(0xFFE4E4E7);
    final labelColor = isDark ? Colors.white : const Color(0xFF18181B);

    return Column(
      children: [
        // Header info bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          decoration: BoxDecoration(
            color: headerBg,
            border: Border(bottom: BorderSide(color: borderColor)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: runObj != null && runObj['status'] == 'running'
                              ? Colors.blue
                              : Colors.green,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        runObj != null ? runObj['title'] as String : '运行详情',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: labelColor,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFF27272A)
                              : const Color(0xFFE4E4E7),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          _selectedRunId!,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 10,
                            color: Colors.grey,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    '本地运行宿主：Apple M2 Macbook Engine (127.0.0.1)',
                    style: TextStyle(fontSize: 11, color: Colors.grey),
                  ),
                ],
              ),
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () {
                  setState(() {
                    _selectedRunId = null;
                  });
                },
                child: const Text('返回主控台'),
              ),
            ],
          ),
        ),

        // Logs terminal timeline
        Expanded(
          child: RunTimeline(
            key: ValueKey(_selectedRunId),
            filterRunId: _selectedRunId,
          ),
        ),
      ],
    );
  }

  Widget _buildBottomInputArea(bool isDark, Color borderColor) {
    final areaBg = isDark
        ? const Color(0xFF151518).withOpacity(0.6)
        : Colors.white;
    final terminalBg = isDark
        ? const Color(0xFF0B0B0C)
        : const Color(0xFFF4F4F5);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: areaBg,
        border: Border(top: BorderSide(color: borderColor)),
      ),
      child: Column(
        children: [
          // Embedded mini terminal
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: terminalBg,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: borderColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Text(
                        'Shell status: main [!]',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: isDark
                              ? const Color(0xFF52525B)
                              : const Color(0xFFA1A1AA),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Flexible(
                      child: Text(
                        'zora_flutter Engine Terminal',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: Colors.indigoAccent,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  '\$ git push origin main (100% complete)',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Colors.green,
                  ),
                ),
                const Text(
                  '\$ zora-node-agent --sandbox=active',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: Colors.grey,
                  ),
                ),
                Text(
                  '✔ node online | device mapping verified',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 10,
                    color: isDark
                        ? const Color(0xFF52525B)
                        : const Color(0xFFA1A1AA),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Command input bar
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF121214) : Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: borderColor),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _inputController,
                          onSubmitted: (_) => _submitPrompt(),
                          decoration: const InputDecoration(
                            hintText: '输入指令，Agent 会直接加载到左侧树状项目与历史中...',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: Colors.grey,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(vertical: 12),
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.white : Colors.black,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ShadButton(
                        size: ShadButtonSize.sm,
                        onPressed: _submitPrompt,
                        child: const Row(
                          children: [
                            Icon(Icons.send_rounded, size: 12),
                            SizedBox(width: 6),
                            Text('规划'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildRightSidebar(bool isDark, Color borderColor) {
    final sidebarBg = isDark
        ? const Color(0xFF121214)
        : const Color(0xFFF4F4F5);
    final headerTextColor = isDark ? Colors.white : const Color(0xFF18181B);
    final normalTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF52525B);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: _isRightSidebarOpen ? 280 : 0,
      decoration: BoxDecoration(
        color: sidebarBg,
        border: Border(
          left: BorderSide(
            color: _isRightSidebarOpen ? borderColor : Colors.transparent,
          ),
        ),
      ),
      child: SingleChildScrollView(
        child: Container(
          width: 280,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        color: isDark
                            ? const Color(0xFF818CF8)
                            : const Color(0xFF4F46E5),
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'FLUTTER 映射代码指南',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: headerTextColor,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.chevron_right, size: 16),
                    onPressed: () {
                      setState(() {
                        _isRightSidebarOpen = false;
                      });
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const Divider(height: 24),
              Text(
                '根据您的重构调整，以下是直接在 Flutter 中实现 “树状折叠项目侧边栏 + 内置终端” 的 shadcn_ui 经典代码：',
                style: TextStyle(
                  fontSize: 11,
                  color: normalTextColor,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 24),

              // Code snippet 1: Folder Tree
              _buildCodeSnippetSection(
                title: '1. 折叠树组件 (Folder tree)',
                code: _folderTreeCode,
                label: 'Flutter Folders',
                isDark: isDark,
                borderColor: borderColor,
              ),
              const SizedBox(height: 24),

              // Code snippet 2: Tabs selector
              _buildCodeSnippetSection(
                title: '2. 设置多选项卡 (Tabs)',
                code: _tabsCode,
                label: 'Flutter Tabs',
                isDark: isDark,
                borderColor: borderColor,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCodeSnippetSection({
    required String title,
    required String code,
    required String label,
    required bool isDark,
    required Color borderColor,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: Colors.indigoAccent,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            IconButton(
              icon: const Icon(Icons.copy, size: 12, color: Colors.grey),
              onPressed: () => _copyToClipboard(code, label),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF070708) : const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor),
          ),
          child: Text(
            code,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 10,
              color: isDark ? const Color(0xFFCBD5E1) : const Color(0xFF334155),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFloatingToggleHandle(bool isDark, Color borderColor) {
    final handleBg = isDark ? const Color(0xFF151518) : Colors.white;
    final textColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF71717A);

    return Positioned(
      right: 0,
      top: MediaQuery.of(context).size.height / 2 - 60,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: GestureDetector(
          onTap: () {
            setState(() {
              _isRightSidebarOpen = true;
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
                  color: Colors.black.withOpacity(0.1),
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
                    'CODE HELP',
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

class PulsingDot extends StatefulWidget {
  final Color color;
  const PulsingDot({super.key, required this.color});

  @override
  State<PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<PulsingDot>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 1),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        return Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: widget.color.withOpacity(0.3 + 0.7 * _controller.value),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withOpacity(0.4 * _controller.value),
                blurRadius: 4,
                spreadRadius: 2,
              ),
            ],
          ),
        );
      },
    );
  }
}

// Code snippets values
const _folderTreeCode = '''Widget buildFolderTree(BuildContext folderData) {
  return ShadcnAccordion(
    initialValue: 'folder_zora',
    items: [
      ShadcnAccordionItem(
        value: 'folder_zora',
        trigger: Row(
          children: [
            Icon(LucideIcons.folderOpen, size: 14),
            SizedBox(width: 8),
            Text("Zora 核心线程"),
          ],
        ),
        content: Column(
          children: [
            ShadcnButton.ghost(
              size: ShadcnButtonSize.sm,
              onPressed: () => loadTask("task_001"),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text("Parent Run for Events"),
                  Text("2分钟前", style: TextStyle(fontSize: 10)),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );
}''';

const _tabsCode = '''Widget buildSettingsTabs() {
  return ShadcnTabs(
    defaultValue: 'general',
    tabs: [
      ShadcnTab(
        value: 'general',
        content: buildGeneralSettings(),
      ),
      ShadcnTab(
        value: 'devices',
        content: buildDevicesList(),
      ),
      ShadcnTab(
        value: 'models',
        content: buildModelsSelector(),
      ),
    ],
  );
}''';
