import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_smooth_markdown/flutter_smooth_markdown.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../agent_client/agent_client.dart';
import '../../main.dart';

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
        bool isAtBottom = true;
        if (_scrollController.hasClients) {
          final pos = _scrollController.position;
          isAtBottom = pos.pixels <= 1.0;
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
          0.0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _scrollToBottomInstant() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.jumpTo(0.0);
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
    final isDark = themeModeNotifier.value == ThemeMode.dark;
    final termBg = isDark ? const Color(0xFF0A0A0B) : const Color(0xFFF9FAFB);

    return Container(
      color: termBg,
      child: _events.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      Colors.indigoAccent,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Initializing agent stream...',
                    style: TextStyle(color: isDark ? Colors.grey[400] : Colors.grey[600], fontSize: 13),
                  ),
                ],
              ),
            )
          : ListView.builder(
              controller: _scrollController,
              reverse: true,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              itemCount: _events.length,
              itemBuilder: (context, index) {
                final event = _events[_events.length - 1 - index];
                return _buildEventItem(event);
              },
            ),
    );
  }

  Widget _buildEventItem(ZoraEvent event) {
    final timeStr = _formatTimestamp(event.createdAt);
    final isDark = themeModeNotifier.value == ThemeMode.dark;

    final infoColor = isDark ? const Color(0xFFA1A1AA) : const Color(0xFF52525B);
    final runSuccessColor = const Color(0xFF10B981);
    final runFailedColor = const Color(0xFFEF4444);
    final toolRunColor = isDark ? const Color(0xFF06B6D4) : const Color(0xFF0891B2);
    final warnColor = isDark ? const Color(0xFFF59E0B) : const Color(0xFFD97706);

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
        if (event.payload is! Map<String, dynamic>)
          return const SizedBox.shrink();
        final payload = event.payload as Map<String, dynamic>;
        final msgId = payload['message_id'] as String?;
        if (msgId == null) return const SizedBox.shrink();
        final currentText = _messages[msgId] ?? '';

        final isLastDelta =
            _events.lastIndexWhere((e) {
              if (e.type != 'message.delta' ||
                  e.payload is! Map<String, dynamic>)
                return false;
              final p = e.payload as Map<String, dynamic>;
              return p['message_id'] == msgId;
            }) ==
            _events.indexOf(event);

        if (!isLastDelta) return const SizedBox.shrink();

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
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 12,
              color: Color(0xFF52525B),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontFamily: 'monospace',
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
    final isDark = themeModeNotifier.value == ThemeMode.dark;

    final bubbleBg = isAssistant
        ? (isDark ? const Color(0xFF18181B) : const Color(0xFFE4E4E7))
        : (isDark ? const Color(0xFF312E81) : const Color(0xFFEEF2FF));

    final bubbleTextColor = isDark ? Colors.white : const Color(0xFF18181B);
    final bubbleBorder = isDark
        ? const Color(0xFF27272A)
        : const Color(0xFFD4D4D8);

    return Align(
      alignment: isAssistant ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(16),
        constraints: const BoxConstraints(maxWidth: 600),
        decoration: BoxDecoration(
          color: bubbleBg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(12),
            topRight: const Radius.circular(12),
            bottomLeft: Radius.circular(isAssistant ? 2 : 12),
            bottomRight: Radius.circular(isAssistant ? 12 : 2),
          ),
          border: Border.all(color: bubbleBorder),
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
                fontFamilyFallback: const ['-apple-system', 'BlinkMacSystemFont', 'PingFang SC', 'Segoe UI', 'Microsoft YaHei', 'sans-serif'],
              ),
              listBulletStyle: TextStyle(color: bubbleTextColor, fontSize: 13),
              inlineCodeStyle: TextStyle(
                color: isDark ? const Color(0xFFFDA4AF) : const Color(0xFFBE123C),
                backgroundColor: isDark ? const Color(0xFF27272A) : const Color(0xFFF4F4F5),
                fontFamily: 'SF Mono',
                fontFamilyFallback: const ['Menlo', 'Monaco', 'Consolas', 'Courier New', 'monospace'],
                fontSize: 12,
              ),
              codeBlockStyle: TextStyle(
                color: isDark ? const Color(0xFFE4E4E7) : const Color(0xFF1F2937),
                fontFamily: 'SF Mono',
                fontFamilyFallback: const ['Menlo', 'Monaco', 'Consolas', 'Courier New', 'monospace'],
                fontSize: 11.5,
                height: 1.4,
              ),
              codeBlockPadding: const EdgeInsets.all(12),
              codeBlockDecoration: BoxDecoration(
                color: isDark ? const Color(0xFF09090B) : const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: isDark ? const Color(0xFF27272A) : const Color(0xFFE4E4E7)),
              ),
              h1Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 17,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: const ['-apple-system', 'BlinkMacSystemFont', 'PingFang SC', 'Segoe UI', 'Microsoft YaHei', 'sans-serif'],
              ),
              h2Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 15,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: const ['-apple-system', 'BlinkMacSystemFont', 'PingFang SC', 'Segoe UI', 'Microsoft YaHei', 'sans-serif'],
              ),
              h3Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 13.5,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: const ['-apple-system', 'BlinkMacSystemFont', 'PingFang SC', 'Segoe UI', 'Microsoft YaHei', 'sans-serif'],
              ),
              h4Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: const ['-apple-system', 'BlinkMacSystemFont', 'PingFang SC', 'Segoe UI', 'Microsoft YaHei', 'sans-serif'],
              ),
              h5Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 13,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: const ['-apple-system', 'BlinkMacSystemFont', 'PingFang SC', 'Segoe UI', 'Microsoft YaHei', 'sans-serif'],
              ),
              h6Style: TextStyle(
                color: bubbleTextColor,
                fontSize: 12,
                fontWeight: FontWeight.bold,
                fontFamilyFallback: const ['-apple-system', 'BlinkMacSystemFont', 'PingFang SC', 'Segoe UI', 'Microsoft YaHei', 'sans-serif'],
              ),
            ),
        ),
      ),
    );
  }

  Widget _buildApprovalCard(String approvalId, String summary, String command) {
    final isDark = themeModeNotifier.value == ThemeMode.dark;

    final cardBg = isDark
        ? const Color(0xFF451A03).withOpacity(0.2)
        : const Color(0xFFFEF3C7);
    final cardBorder = isDark
        ? const Color(0xFFD97706).withOpacity(0.4)
        : const Color(0xFFF59E0B);
    final cardTitleColor = isDark
        ? const Color(0xFFFBBF24)
        : const Color(0xFFB45309);
    final codeBlockBg = isDark
        ? const Color(0xFF070708)
        : const Color(0xFFF1F5F9);
    final bodyTextColor = isDark
        ? const Color(0xFFA1A1AA)
        : const Color(0xFF374151);

    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cardBorder, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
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
              color: isDark ? Colors.white : Colors.black,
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
                  fontFamily: 'monospace',
                  fontSize: 11,
                  color: isDark
                      ? const Color(0xFFCBD5E1)
                      : const Color(0xFF1F2937),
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
                child: const Text(
                  '拒绝驳回',
                  style: TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              ShadButton(
                size: ShadButtonSize.sm,
                backgroundColor: const Color(0xFFF59E0B),
                hoverBackgroundColor: const Color(0xFFD97706),
                onPressed: () {
                  AgentClient().resolveApproval(approvalId, 'approved');
                },
                child: const Text(
                  '授权放行并完成',
                  style: TextStyle(
                    color: Colors.black,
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
