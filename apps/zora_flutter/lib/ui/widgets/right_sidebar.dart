/// 右侧检查器栏：实时渲染当前 Run 的链路追踪面板 ([RunTraceInspector])。
library;

import 'package:flutter/material.dart';

import '../../agent_client/event_reducer.dart';
import '../../features/runs/widgets/run_trace_inspector.dart';

class RightSidebar extends StatelessWidget {
  final VoidCallback onClose;
  final String? selectedRunId;
  final RunTimelineState? timelineState;

  const RightSidebar({
    super.key,
    required this.onClose,
    this.selectedRunId,
    this.timelineState,
  });

  @override
  Widget build(BuildContext context) {
    return RunTraceInspector(
      runId: selectedRunId,
      timelineState: timelineState,
      onClose: onClose,
    );
  }
}
