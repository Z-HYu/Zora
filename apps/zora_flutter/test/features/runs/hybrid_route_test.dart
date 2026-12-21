import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/widgets/timeline_builder.dart';

void main() {
  String summary(
    String reason, {
    String source = 'heuristic',
    String? classifier,
  }) {
    final state = const EventReducer().reduceTimeline(
      const RunTimelineState(),
      ZoraEvent(
        eventId: 'route',
        runId: 'r',
        seq: 1,
        createdAt: 1,
        source: 'system',
        scope: 'local',
        type: 'step.finished',
        isReplay: true,
        payload: {
          'step_name': 'task_route',
          'complexity': 'complex',
          'thinking': 'off',
          'source': source,
          'reason': reason,
          'classifier': classifier,
          'skill_id': 'file-organizer',
        },
      ),
    )!;
    return buildTimelineItems(
      state,
    ).whereType<TimelineStepPill>().single.summary;
  }

  test(
    'replay distinguishes local execution, model-assisted routing and clarification',
    () {
      expect(summary('self_management'), '本地执行 · 自管理技能 · 未调用模型');
      expect(
        summary('self_management', source: 'model'),
        '模型识别意图 · 自管理技能 · 本地执行',
      );
      expect(
        summary('history_clarify', classifier: 'failed'),
        contains('路由失败'),
      );
      expect(
        summary('history_clarify', classifier: 'clarify'),
        contains('确认范围'),
      );
      expect(
        summary('model_skill', source: 'model'),
        contains('file-organizer'),
      );
      expect(
        summary('model_route', source: 'model'),
        '模型路由 · complex · 请求关闭思考',
      );
    },
  );
}
