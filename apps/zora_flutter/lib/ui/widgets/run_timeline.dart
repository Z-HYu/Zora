import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import '../../agent_client/agent_client.dart';

class RunTimeline extends StatefulWidget {
  final String? filterRunId;
  final VoidCallback? onCompleted;

  const RunTimeline({
    super.key,
    this.filterRunId,
    this.onCompleted,
  });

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
        setState(() {
          _events.add(event);
          _processEvent(event);
        });
        _scrollToBottom();
      }
    });
  }

  @override
  void dispose() {
    _eventSub.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _processEvent(ZoraEvent event) {
    if (event.type == 'message.started' || event.type == 'message.delta') {
      final payload = event.payload as Map<String, dynamic>;
      final msgId = payload['message_id'] as String;
      final delta = payload['delta'] as String? ?? '';
      _messages[msgId] = (_messages[msgId] ?? '') + delta;
    } else if (event.type == 'approval.requested') {
      final payload = event.payload as Map<String, dynamic>;
      final approvalId = payload['approval_id'] as String;
      _pendingApprovals[approvalId] = event;
    } else if (event.type == 'approval.resolved') {
      final payload = event.payload as Map<String, dynamic>;
      final approvalId = payload['approval_id'] as String;
      _pendingApprovals.remove(approvalId);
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

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    return Container(
      color: theme.colorScheme.background,
      child: _events.isEmpty
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  CircularProgressIndicator(
                    strokeWidth: 2,
                    valueColor: AlwaysStoppedAnimation<Color>(theme.colorScheme.primary),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Initializing agent stream...',
                    style: TextStyle(color: theme.colorScheme.mutedForeground),
                  ),
                ],
              ),
            )
          : ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              itemCount: _events.length,
              itemBuilder: (context, index) {
                final event = _events[index];
                return _buildEventItem(event);
              },
            ),
    );
  }

  Widget _buildEventItem(ZoraEvent event) {
    switch (event.type) {
      case 'run.started':
        return _buildStatusItem('Run started', Colors.blue);
      case 'run.completed':
        return _buildStatusItem('Run completed successfully', Colors.green);
      case 'run.failed':
        final error = event.payload['error'] ?? 'Execution failed';
        return _buildStatusItem('Run failed: $error', Colors.red);
      
      case 'message.delta':
        final payload = event.payload as Map<String, dynamic>;
        final msgId = payload['message_id'] as String;
        final currentText = _messages[msgId] ?? '';
        
        final isLastDelta = _events.lastIndexWhere((e) => 
          e.type == 'message.delta' && 
          (e.payload as Map<String, dynamic>)['message_id'] == msgId
        ) == _events.indexOf(event);

        if (!isLastDelta) return const SizedBox.shrink();
        
        return _buildMessageBubble(currentText, payload['role'] as String);

      case 'tool.requested':
        final payload = event.payload as Map<String, dynamic>;
        return _buildToolRequestCard(
          payload['tool_name'] as String,
          payload['preview']?['command'] ?? '',
          payload['risk'] as String,
        );

      case 'tool.started':
        return _buildStatusItem('Running tool...', Colors.amber);

      case 'tool.completed':
        final payload = event.payload as Map<String, dynamic>;
        final result = payload['result'] as String? ?? 'Completed';
        return _buildStatusItem('Tool completed: $result', Colors.green);

      case 'tool.denied':
        final payload = event.payload as Map<String, dynamic>;
        final reason = payload['reason'] as String? ?? 'Denied';
        return _buildStatusItem('Tool denied: $reason', Colors.red);

      case 'approval.requested':
        final payload = event.payload as Map<String, dynamic>;
        final approvalId = payload['approval_id'] as String;
        
        if (!_pendingApprovals.containsKey(approvalId)) {
          return const SizedBox.shrink();
        }

        return _buildApprovalCard(
          approvalId,
          payload['summary'] as String,
          payload['details']?['command'] ?? '',
        );

      case 'approval.resolved':
        final payload = event.payload as Map<String, dynamic>;
        final decision = payload['decision'] as String;
        return _buildStatusItem(
          decision == 'approved' ? 'Action Approved' : 'Action Denied',
          decision == 'approved' ? Colors.green : Colors.red,
        );

      default:
        return const SizedBox.shrink();
    }
  }

  Widget _buildStatusItem(String label, Color color) {
    final theme = ShadTheme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: theme.colorScheme.mutedForeground,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMessageBubble(String text, String role) {
    final isAssistant = role == 'assistant';
    final theme = ShadTheme.of(context);
    
    final bubbleBg = isAssistant 
        ? theme.colorScheme.muted 
        : theme.colorScheme.primary;
        
    final bubbleTextColor = isAssistant 
        ? theme.colorScheme.foreground 
        : theme.colorScheme.primaryForeground;
        
    return Align(
      alignment: isAssistant ? Alignment.centerLeft : Alignment.centerRight,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 8),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: bubbleBg,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isAssistant ? 4 : 16),
            bottomRight: Radius.circular(isAssistant ? 16 : 4),
          ),
          border: Border.all(color: theme.colorScheme.border),
        ),
        child: Text(
          text,
          style: TextStyle(color: bubbleTextColor, fontSize: 15),
        ),
      ),
    );
  }

  Widget _buildToolRequestCard(String name, String command, String risk) {
    final theme = ShadTheme.of(context);
    final isLight = theme.colorScheme.background == const Color(0xFFF8FAFC);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tool Call: $name',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
              ShadBadge(
                backgroundColor: isLight ? Colors.amber[100] : Colors.amber[800],
                child: Text(
                  'Risk: $risk',
                  style: TextStyle(
                    fontSize: 11,
                    color: isLight ? Colors.amber[900] : Colors.white,
                  ),
                ),
              ),
            ],
          ),
          if (command.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isLight ? const Color(0xFFF1F5F9) : Colors.black38,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                command,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: theme.colorScheme.foreground.withOpacity(0.8),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildApprovalCard(String approvalId, String summary, String command) {
    final theme = ShadTheme.of(context);
    final isLight = theme.colorScheme.background == const Color(0xFFF8FAFC);
    
    final cardBg = isLight ? const Color(0xFFEEF2FF) : const Color(0xFF1E1B4B); 
    final cardBorder = isLight ? const Color(0xFFC7D2FE) : Colors.indigo.withOpacity(0.5); 
    final cardTitleColor = isLight ? const Color(0xFF4338CA) : Colors.amber; 
    final codeBlockBg = isLight ? const Color(0xFFE0E7FF) : Colors.black38;
    
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cardBorder, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: isLight ? Colors.indigo.withOpacity(0.05) : Colors.indigo.withOpacity(0.2),
            blurRadius: 12,
            spreadRadius: 2,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.shield_outlined, color: cardTitleColor, size: 24),
              const SizedBox(width: 10),
              Text(
                'SECURITY APPROVAL REQUIRED',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.1,
                  fontSize: 13,
                  color: cardTitleColor,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            summary,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 15,
              color: theme.colorScheme.foreground,
            ),
          ),
          if (command.isNotEmpty) ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: codeBlockBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                command,
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  color: theme.colorScheme.foreground.withOpacity(0.8),
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              ShadButton.outline(
                size: ShadButtonSize.sm,
                onPressed: () {
                  AgentClient().resolveApproval(approvalId, 'denied');
                },
                child: const Text('Deny', style: TextStyle(color: Colors.red)),
              ),
              const SizedBox(width: 12),
              ShadButton(
                size: ShadButtonSize.sm,
                backgroundColor: theme.colorScheme.primary,
                onPressed: () {
                  AgentClient().resolveApproval(approvalId, 'approved');
                },
                child: Text(
                  'Approve',
                  style: TextStyle(color: theme.colorScheme.primaryForeground),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
