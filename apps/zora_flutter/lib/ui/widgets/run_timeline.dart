import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_smooth_markdown/flutter_smooth_markdown.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../agent_client/agent_client.dart';

const _sansFallbackFonts = [
  '-apple-system',
  'BlinkMacSystemFont',
  'PingFang SC',
  'Segoe UI',
  'Microsoft YaHei',
  'Roboto',
  'Ubuntu',
  'Cantarell',
  'Noto Sans CJK SC',
  'sans-serif',
];

const _monoFallbackFonts = [
  'SF Mono',
  'Menlo',
  'Monaco',
  'Consolas',
  'Fira Code',
  'JetBrains Mono',
  'Liberation Mono',
  'DejaVu Sans Mono',
  'Courier New',
  'monospace',
];

class RunTimeline extends StatefulWidget {
  final String? filterRunId;
  final VoidCallback? onCompleted;

  const RunTimeline({super.key, this.filterRunId, this.onCompleted});

  @override
  State<RunTimeline> createState() => _RunTimelineState();
}

class _RunTimelineState extends State<RunTimeline> {
  final List<ZoraEvent> _events = [];
  final ScrollController _scrollController = ScrollController();
  late StreamSubscription<ZoraEvent> _eventSub;

  // Accumulated messages by message_id
  final Map<String, String> _messages = {};

  // Pending approval events
  final Map<String, ZoraEvent> _pendingApprovals = {};

  @override
  void initState() {
    super.initState();
    _eventSub = AgentClient().events.listen((event) {
      if (widget.filterRunId != null && event.runId != widget.filterRunId) {
        return;
      }

      if (mounted) {
        // Deduplicate events by eventId to prevent duplicate bubbles from live and replayed streams
        if (_events.any((e) => e.eventId == event.eventId)) {
          return;
        }

        bool isAtBottom = true;
        if (_scrollController.hasClients) {
          final pos = _scrollController.position;
          isAtBottom = pos.pixels >= pos.maxScrollExtent - 20.0;
        }

        setState(() {
          _events.add(event);
          _processEvent(event);
        });

        if (isAtBottom) {
          if (event.isReplay) {
            _scrollToBottomInstant();
          } else {
            _scrollToBottom();
          }
        }
      }
    });

    if (widget.filterRunId != null) {
      AgentClient().replayRun(widget.filterRunId!);
    }
  }

  @override
  void dispose() {
    _eventSub.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _processEvent(ZoraEvent event) {
    if (event.payload is! Map<String, dynamic>) return;
    final payload = event.payload as Map<String, dynamic>;

    if (event.type == 'message.started' || event.type == 'message.delta') {
      final msgId = payload['message_id'] as String?;
      if (msgId != null) {
        final delta = payload['delta'] as String? ?? '';
        _messages[msgId] = (_messages[msgId] ?? '') + delta;
      }
    } else if (event.type == 'approval.requested') {
      final approvalId = payload['approval_id'] as String?;
      if (approvalId != null) {
        _pendingApprovals[approvalId] = event;
      }
    } else if (event.type == 'approval.resolved') {
      final approvalId = payload['approval_id'] as String?;
      if (approvalId != null) {
        _pendingApprovals.remove(approvalId);
      }
    } else if (event.type == 'run.completed' || event.type == 'run.failed') {
      widget.onCompleted?.call();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _scrollToBottomInstant() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      }
    });
  }

  String _formatTimestamp(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    final hour = dt.hour.toString().padLeft(2, '0');
    final minute = dt.minute.toString().padLeft(2, '0');
    final second = dt.second.toString().padLeft(2, '0');
    return '[$hour:$minute:$second]';
  }

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final termBg = theme.colorScheme.background;

    return Container(
      color: termBg,
      child: _events.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      theme.colorScheme.primary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Initializing agent stream...',
                    style: TextStyle(
                      color: theme.colorScheme.mutedForeground,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            )
          : RawScrollbar(
              controller: _scrollController,
              thumbColor: theme.colorScheme.mutedForeground.withOpacity(
                Theme.of(context).brightness == Brightness.dark ? 0.45 : 0.65,
              ),
              thickness: 6.0,
              radius: const Radius.circular(3.0),
              padding: const EdgeInsets.only(right: 2.0),
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: ListView.builder(
                  controller: _scrollController,
                  reverse: false,
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
                  itemCount: _events.length,
                  itemBuilder: (context, index) {
                    final event = _events[index];
                    return _buildEventItem(event);
                  },
                ),
              ),
            ),
    );
  }

  Widget _buildEventItem(ZoraEvent event) {
    final timeStr = _formatTimestamp(event.createdAt);
    final theme = ShadTheme.of(context);

    final infoColor = theme.colorScheme.mutedForeground;
    final runSuccessColor = theme.colorScheme.primary;
    final runFailedColor = theme.colorScheme.destructive;
    final toolRunColor = theme.colorScheme.secondary;
    final warnColor = theme.colorScheme.ring;

    switch (event.type) {
      case 'run.started':
        return _buildTerminalLine(
          timeStr,
          'ℹ Run started',
          infoColor,
        );
      case 'run.completed':
        return _buildTerminalLine(
          timeStr,
          '✔ Run completed successfully',
          runSuccessColor,
        );
      case 'run.failed':
        final error = event.payload['error'] ?? 'Execution failed';
        return _buildTerminalLine(
          timeStr,
          '✖ Run failed: $error',
          runFailedColor,
        );

      case 'message.delta':
        if (event.payload is! Map<String, dynamic>) {
          return const SizedBox.shrink();
        }
        final payload = event.payload as Map<String, dynamic>;
        final msgId = payload['message_id'] as String?;
        if (msgId == null) {
          return const SizedBox.shrink();
        }
        final currentText = _messages[msgId] ?? '';

        final isLastDelta =
            _events.lastIndexWhere((e) {
              if (e.type != 'message.delta' ||
                  e.payload is! Map<String, dynamic>) {
                return false;
              }
              final p = e.payload as Map<String, dynamic>;
              return p['message_id'] == msgId;
            }) ==
            _events.indexOf(event);

        if (!isLastDelta) {
          return const SizedBox.shrink();
        }

        return _buildMessageBubble(
          currentText,
          payload['role'] as String? ?? 'assistant',
        );

      case 'tool.requested':
        if (event.payload is! Map<String, dynamic>)
          return const SizedBox.shrink();
        final payload = event.payload as Map<String, dynamic>;
        final name = payload['tool_name'] ?? 'Unknown';
        return _buildTerminalLine(
          timeStr,
          'ℹ Requested tool: $name',
          infoColor,
        );

      case 'tool.started':
        return _buildTerminalLine(
          timeStr,
          '⚡ Running tool...',
          toolRunColor,
        );

      case 'tool.completed':
        if (event.payload is! Map<String, dynamic>)
          return _buildTerminalLine(
            timeStr,
            '✔ Tool completed',
            runSuccessColor,
          );
        final payload = event.payload as Map<String, dynamic>;
        final result = payload['result'] as String? ?? 'Completed';
        return _buildTerminalLine(
          timeStr,
          '✔ Tool completed: $result',
          runSuccessColor,
        );

      case 'tool.denied':
        if (event.payload is! Map<String, dynamic>)
          return _buildTerminalLine(
            timeStr,
            '✖ Tool denied',
            runFailedColor,
          );
        final payload = event.payload as Map<String, dynamic>;
        final reason = payload['reason'] as String? ?? 'Denied';
        return _buildTerminalLine(
          timeStr,
          '✖ Tool denied: $reason',
          runFailedColor,
        );

      case 'approval.requested':
        if (event.payload is! Map<String, dynamic>)
          return const SizedBox.shrink();
        final payload = event.payload as Map<String, dynamic>;
        final approvalId = payload['approval_id'] as String?;

        if (approvalId == null || !_pendingApprovals.containsKey(approvalId)) {
          return const SizedBox.shrink();
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildTerminalLine(
              timeStr,
              '⚠ Security Gate: Action requires administrator approval',
              warnColor,
            ),
            const SizedBox(height: 8),
            _buildApprovalCard(
              approvalId,
              payload['summary'] as String? ?? 'Approval required',
              payload['details']?['command'] ??
                  payload['details']?['path'] ??
                  '',
            ),
          ],
        );

      case 'approval.resolved':
        if (event.payload is! Map<String, dynamic>)
          return const SizedBox.shrink();
        final payload = event.payload as Map<String, dynamic>;
        final decision = payload['decision'] as String? ?? 'approved';
        return _buildTerminalLine(
          timeStr,
          decision == 'approved' ? '✔ Action Approved' : '✖ Action Denied',
          decision == 'approved'
              ? runSuccessColor
              : runFailedColor,
        );

      case 'skill.activated':
        if (event.payload is! Map<String, dynamic>)
          return const SizedBox.shrink();
        final payload = event.payload as Map<String, dynamic>;
        final name = payload['skill_name'] ?? 'Unknown';
        final ver = payload['version'] ?? '0.1.0';
        final score = payload['match_score'] ?? 0;
        return _buildTerminalLine(
          timeStr,
          '⚡ 技能已激活: $name (v$ver) - 匹配评分: $score%',
          runSuccessColor,
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildTerminalLine(String timeStr, String text, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            timeStr,
            style: TextStyle(
              fontFamily: 'SF Mono',
              fontFamilyFallback: _monoFallbackFonts,
              fontSize: 12,
              color: ShadTheme.of(context).colorScheme.mutedForeground,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'SF Mono',
                fontFamilyFallback: _monoFallbackFonts,
                fontSize: 12,
                color: color,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(String text, String role) {
    if (text.trim().isEmpty) {
      return const SizedBox.shrink();
    }

    final isAssistant = role == 'assistant';
    final theme = ShadTheme.of(context);

    final bubbleBg = isAssistant
        ? Colors.transparent
        : theme.colorScheme.primary.withOpacity(0.12);

    final bubbleTextColor = theme.colorScheme.foreground;
    final bubbleBorder = theme.colorScheme.border;

    return Align(
      alignment: isAssistant ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: isAssistant
            ? const EdgeInsets.symmetric(vertical: 8)
            : const EdgeInsets.all(12),
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: bubbleBg,
          borderRadius: isAssistant
              ? null
              : BorderRadius.only(
                  topLeft: const Radius.circular(12),
                  topRight: const Radius.circular(12),
                  bottomLeft: const Radius.circular(12),
                  bottomRight: const Radius.circular(2),
                ),
          border: isAssistant ? null : Border.all(color: bubbleBorder),
        ),
        child: SmoothMarkdown(
          data: text,
          selectable: true,
          useEnhancedComponents: true,
          styleSheet: MarkdownStyleSheet.fromTheme(Theme.of(context)).copyWith(
            paragraphStyle: TextStyle(
              color: bubbleTextColor,
              fontSize: 13,
              height: 1.5,
              fontFamilyFallback: _sansFallbackFonts,
            ),
            listBulletStyle: TextStyle(color: bubbleTextColor, fontSize: 13),
            inlineCodeStyle: TextStyle(
              color: theme.colorScheme.primary,
              backgroundColor: theme.colorScheme.muted,
              fontFamily: 'SF Mono',
              fontFamilyFallback: _monoFallbackFonts,
              fontSize: 12,
            ),
            codeBlockStyle: TextStyle(
              color: theme.colorScheme.foreground,
              fontFamily: 'SF Mono',
              fontFamilyFallback: _monoFallbackFonts,
              fontSize: 11.5,
              height: 1.4,
            ),
            codeBlockPadding: const EdgeInsets.all(12),
            codeBlockDecoration: BoxDecoration(
              color: theme.colorScheme.muted,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: theme.colorScheme.border),
            ),
            h1Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 17,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: _sansFallbackFonts,
              ),
              h2Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 15,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: _sansFallbackFonts,
              ),
              h3Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: _sansFallbackFonts,
              ),
              h4Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: _sansFallbackFonts,
              ),
              h5Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: _sansFallbackFonts,
              ),
              h6Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: _sansFallbackFonts,
              ),
            ),
          ),
        ),
      );
  }

  Widget _buildApprovalCard(String approvalId, String summary, String command) {
    final theme = ShadTheme.of(context);

    final cardBg = theme.colorScheme.destructive.withOpacity(0.08);
    final cardBorder = theme.colorScheme.destructive.withOpacity(0.3);
    final cardTitleColor = theme.colorScheme.destructive;
    final codeBlockBg = theme.colorScheme.muted;
    final bodyTextColor = theme.colorScheme.mutedForeground;

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cardBorder, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 10,
            spreadRadius: 1,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: cardTitleColor,
                size: 24,
              ),
              const SizedBox(width: 10),
              Text(
                '安全预警：该本地指令涉及写操作',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 0.5,
                  fontSize: 14,
                  color: cardTitleColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '智能体请求执行特权动作或文件写入。授权后该动作将直接由 Zora Flutter 本地插件运行在您的真实宿主中。',
            style: TextStyle(fontSize: 12, color: bodyTextColor, height: 1.5),
          ),
          const SizedBox(height: 12),
          Text(
            '执行详情: $summary',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 12,
              color: theme.colorScheme.foreground,
            ),
          ),
          if (command.isNotEmpty) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: codeBlockBg,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: cardBorder.withOpacity(0.2)),
              ),
              child: Text(
                command,
                style: TextStyle(
                  fontFamily: 'SF Mono',
                  fontFamilyFallback: _monoFallbackFonts,
                  fontSize: 11,
                  color: theme.colorScheme.foreground,
                ),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () {
                  AgentClient().resolveApproval(approvalId, 'denied');
                },
                child: Text(
                  '拒绝驳回',
                  style: TextStyle(
                    color: theme.colorScheme.destructive,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ShadButton(
                size: ShadButtonSize.sm,
                backgroundColor: theme.colorScheme.primary,
                hoverBackgroundColor: theme.colorScheme.primary.withOpacity(0.9),
                onPressed: () {
                  AgentClient().resolveApproval(approvalId, 'approved');
                },
                child: Text(
                  '授权放行并完成',
                  style: TextStyle(
                    color: theme.colorScheme.primaryForeground,
                    fontWeight: FontWeight.bold,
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
