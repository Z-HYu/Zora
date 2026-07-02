import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:file_picker/file_picker.dart';
import '../agent_client/agent_client.dart';
import 'pages/pages.dart';
import 'widgets/run_timeline.dart';
import 'widgets/top_header.dart';
import 'widgets/left_navigation_rail.dart';
import 'widgets/left_sidebar.dart';
import 'widgets/right_sidebar.dart';
import '../features/settings/settings_page.dart';
import '../features/skills/skills_page.dart';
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
  final String _searchQuery = '';
  StreamSubscription<ZoraEvent>? _eventSub;
  StreamSubscription<bool>? _connSub;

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

  final List<PlatformFile> _selectedFiles = [];

  Future<void> _pickFiles() async {
    try {
      final result = await FilePicker.pickFiles(
        allowMultiple: true,
        type: FileType.any,
      );
      if (result != null) {
        setState(() {
          _selectedFiles.addAll(result.files);
        });
      }
    } catch (e) {
      debugPrint('Error picking files: $e');
    }
  }

  String _formatFileSize(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  void _submitPrompt() {
    var prompt = _inputController.text.trim();
    if (prompt.isEmpty && _selectedFiles.isEmpty) return;

    if (prompt.isEmpty) {
      prompt = "我上传了文件，请帮我处理。";
    }

    final inputList = <Map<String, dynamic>>[
      {'type': 'text', 'text': prompt},
      ..._selectedFiles.map((f) => {
        'type': 'file',
        'name': f.name,
        'path': f.path,
        'size': f.size,
      }),
    ];

    if (_selectedFiles.isNotEmpty) {
      final fileInfo = _selectedFiles.map((f) => '- ${f.name} (路径: ${f.path})').join('\n');
      prompt = '$prompt\n\n【已上传文件】:\n$fileInfo';
    }

    AgentClient().createRun(prompt, runId: _selectedRunId, input: inputList);
    
    setState(() {
      _selectedFiles.clear();
    });
    _inputController.clear();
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
    final theme = ShadTheme.of(context);
    final bgColor = theme.colorScheme.muted;

    return Scaffold(
      backgroundColor: bgColor,
      body: Column(
        children: [
          // Top macOS Window Shell Header
          TopHeader(
            approvalsCount: _approvals.length,
            isRightSidebarOpen: _isRightSidebarOpen,
            onToggleRightSidebar: () {
              setState(() {
                _isRightSidebarOpen = !_isRightSidebarOpen;
              });
            },
          ),

          // Bottom body row layout containing left navigation rail and floating workspace cards
          Expanded(
            child: Row(
              children: [
                // Column 0: Left navigation rail (pinned to the edge, flat, borderless)
                LeftNavigationRail(
                  isHomeActive: !_isSettingsOpen && !_isSkillsOpen,
                  isSkillsActive: _isSkillsOpen,
                  isSettingsActive: _isSettingsOpen,
                  onHomeTap: () {
                    setState(() {
                      _isSettingsOpen = false;
                      _isSkillsOpen = false;
                    });
                  },
                  onSkillsTap: () {
                    setState(() {
                      _isSkillsOpen = true;
                      _isSettingsOpen = false;
                    });
                  },
                  onSettingsTap: () {
                    _showSettingsDialog();
                  },
                ),

                Expanded(
                  child: Row(
                    children: [
                      // Column 1: Left Sidebar Card (Flat top/bottom, only right corners rounded, borderless)
                      _buildLeftSidebarCard(),
                      // Remaining workspace containing floating central card and right panel
                      Expanded(
                        child: Stack(
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const SizedBox(width: 10),

                                // Column 2: Central Content Card (Floating rounded card with margins, borderless)
                                Expanded(
                                  child: Padding(
                                    padding: EdgeInsets.only(
                                      top: 12,
                                      bottom: 12,
                                      right: _isRightSidebarOpen ? 10 : 12,
                                    ),
                                    child: _buildCentralContentCard(),
                                  ),
                                ),

                                // Column 3: Right Collapsible Code Helper Card (Flat, flush to top/bottom/right, borderless)
                                if (_isRightSidebarOpen) ...[
                                  _buildRightSidebarCard(),
                                ],
                              ],
                            ),

                            // Floating toggle button when right helper collapsed
                            if (!_isRightSidebarOpen)
                              _buildFloatingToggleHandle(),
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

  void _showSettingsDialog() {
    setState(() {
      _isSettingsOpen = true;
    });
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (context) {
        return Dialog(
          backgroundColor: Colors.transparent,
          insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 30),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 800, maxHeight: 600),
            decoration: BoxDecoration(
              color: ShadTheme.of(context).colorScheme.background,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: ShadTheme.of(context).colorScheme.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.15),
                  blurRadius: 24,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SettingsPage(
                onClose: () {
                  Navigator.of(context).pop();
                },
              ),
            ),
          ),
        );
      },
    ).then((_) {
      setState(() {
        _isSettingsOpen = false;
      });
    });
  }

  Widget _buildCentralContentPane() {
    if (_isSkillsOpen) {
      return SkillsPage(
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
    final theme = ShadTheme.of(context);
    final headerBg = theme.colorScheme.card;
    final borderColor = theme.colorScheme.border;
    final labelColor = theme.colorScheme.foreground;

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
                        runObj != null ? _cleanTitle(runObj['title'] as String) : '运行详情',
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
                          color: theme.colorScheme.muted,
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

  Widget _buildBottomInputArea() {
    final theme = ShadTheme.of(context);
    final areaBg = theme.colorScheme.card;
    final terminalBg = theme.colorScheme.background;
    final borderColor = theme.colorScheme.border;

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
                          color: theme.colorScheme.mutedForeground,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'zora_flutter Engine Terminal',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10,
                          color: theme.colorScheme.primary,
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
                    color: theme.colorScheme.mutedForeground,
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
                  decoration: BoxDecoration(
                    color: theme.colorScheme.background,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: borderColor),
                  ),
                  padding: const EdgeInsets.all(8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_selectedFiles.isNotEmpty)
                        Container(
                          height: 64,
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _selectedFiles.length,
                            itemBuilder: (context, index) {
                              final file = _selectedFiles[index];
                              final isImage = ['jpg', 'jpeg', 'png', 'gif', 'webp'].contains(file.extension?.toLowerCase());
                              return Container(
                                margin: const EdgeInsets.only(right: 8),
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.muted,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: theme.colorScheme.border),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (isImage && file.path != null)
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(4),
                                        child: Image.file(
                                          File(file.path!),
                                          width: 36,
                                          height: 36,
                                          fit: BoxFit.cover,
                                        ),
                                      )
                                    else
                                      Icon(Icons.insert_drive_file_outlined, size: 24, color: theme.colorScheme.mutedForeground),
                                    const SizedBox(width: 8),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          constraints: const BoxConstraints(maxWidth: 120),
                                          child: Text(
                                            file.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w500,
                                              color: theme.colorScheme.foreground,
                                            ),
                                          ),
                                        ),
                                        Text(
                                          _formatFileSize(file.size),
                                          style: TextStyle(
                                            fontSize: 9,
                                            color: theme.colorScheme.mutedForeground,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(width: 4),
                                    GestureDetector(
                                      onTap: () {
                                        setState(() {
                                          _selectedFiles.removeAt(index);
                                        });
                                      },
                                      child: MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: Padding(
                                          padding: const EdgeInsets.all(2),
                                          child: Icon(
                                            Icons.close_rounded,
                                            size: 14,
                                            color: theme.colorScheme.mutedForeground,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      Row(
                        children: [
                          IconButton(
                            icon: Icon(
                              Icons.add_circle_outline_rounded,
                              color: theme.colorScheme.mutedForeground,
                              size: 20,
                            ),
                            padding: const EdgeInsets.all(4),
                            constraints: const BoxConstraints(),
                            onPressed: _pickFiles,
                            hoverColor: theme.colorScheme.accent,
                            splashRadius: 16,
                            tooltip: '上传文件与图片',
                          ),
                          const SizedBox(width: 8),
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
                                contentPadding: EdgeInsets.symmetric(vertical: 8),
                              ),
                              style: TextStyle(
                                fontSize: 12,
                                color: theme.colorScheme.foreground,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            width: 28,
                            height: 28,
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              shape: BoxShape.circle,
                            ),
                            child: IconButton(
                              icon: Icon(Icons.send_rounded, size: 12, color: theme.colorScheme.primaryForeground),
                              padding: EdgeInsets.zero,
                              onPressed: _submitPrompt,
                              splashRadius: 14,
                            ),
                          ),
                        ],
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

  Widget _buildFloatingToggleHandle() {
    final theme = ShadTheme.of(context);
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

  Widget _buildLeftNavigationRail() {
    final theme = ShadTheme.of(context);
    final isHomeActive = !_isSettingsOpen && !_isSkillsOpen;
    final isSkillsActive = _isSkillsOpen;
    final isSettingsActive = _isSettingsOpen;

    return Container(
      width: 52,
      decoration: BoxDecoration(color: theme.colorScheme.muted),
      child: Column(
        children: [
          const SizedBox(height: 16),
          // Top circular Workspace icon
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.2),
              ),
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
            icon: Icons.chat_bubble_outline_rounded,
            activeIcon: Icons.chat_bubble_rounded,
            isActive: isHomeActive,
            tooltip: '智能助手',
            onTap: () {
              setState(() {
                _isSettingsOpen = false;
                _isSkillsOpen = false;
              });
            },
          ),
          const SizedBox(height: 12),
          _buildRailItem(
            icon: Icons.auto_awesome_outlined,
            activeIcon: Icons.auto_awesome_rounded,
            isActive: isSkillsActive,
            tooltip: '技能管理',
            onTap: () {
              setState(() {
                _isSkillsOpen = true;
                _isSettingsOpen = false;
              });
            },
          ),
          const SizedBox(height: 12),
          _buildRailItem(
            icon: Icons.settings_outlined,
            activeIcon: Icons.settings_rounded,
            isActive: isSettingsActive,
            tooltip: '系统设置',
            onTap: () {
              setState(() {
                _isSettingsOpen = true;
                _isSkillsOpen = false;
              });
            },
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
              color: isActive
                  ? theme.colorScheme.primary
                  : theme.colorScheme.mutedForeground,
              size: 16,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLeftSidebarCard() {
    final theme = ShadTheme.of(context);
    final runsList = _runs
        .map((r) => Map<String, dynamic>.from(r as Map))
        .toList();

    return Container(
      width: 250,
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          bottomLeft: Radius.circular(16),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.015),
            blurRadius: 10,
            offset: const Offset(2, 0),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.only(
          topLeft: Radius.circular(16),
          bottomLeft: Radius.circular(16),
        ),
        child: LeftSidebar(
          runs: runsList,
          selectedRunId: _selectedRunId,
          isSettingsOpen: _isSettingsOpen,
          isSkillsOpen: _isSkillsOpen,
          onRunSelected: (runId) {
            setState(() {
              _selectedRunId = runId;
              _isSettingsOpen = false;
              _isSkillsOpen = false;
            });
          },
          onNewChatTap: () {
            setState(() {
              _selectedRunId = null;
              _isSettingsOpen = false;
              _isSkillsOpen = false;
            });
          },
          onSettingsTap: () {
            _showSettingsDialog();
          },
          onSkillsTap: () {
            setState(() {
              _isSkillsOpen = true;
              _isSettingsOpen = false;
              _selectedRunId = null;
            });
          },
          onFormatTimeLabel: _formatTimeLabel,
        ),
      ),
    );
  }

  Widget _buildCentralContentCard() {
    final theme = ShadTheme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Column(
          children: [
            Expanded(child: _buildCentralContentPane()),
            // Integrated bottom terminal output area and prompt input bar
            if (!_isSettingsOpen && !_isSkillsOpen) _buildBottomInputArea(),
          ],
        ),
      ),
    );
  }

  Widget _buildRightSidebarCard() {
    final theme = ShadTheme.of(context);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      width: _isRightSidebarOpen ? 280 : 0,
      decoration: BoxDecoration(color: theme.colorScheme.card),
      child: RightSidebar(
        onClose: () {
          setState(() {
            _isRightSidebarOpen = false;
          });
        },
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
            color: widget.color.withValues(
              alpha: 0.3 + 0.7 * _controller.value,
            ),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: widget.color.withValues(alpha: 0.4 * _controller.value),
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
