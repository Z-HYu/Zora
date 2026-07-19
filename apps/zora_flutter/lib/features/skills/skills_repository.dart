/// Skills 数据访问：list / toggle 命令与响应流过滤。
///
/// # 未来扩展
/// - install/uninstall skill、读 SKILL.md 预览
/// - 响应解析改为强类型 SkillSummary
/// - 过滤逻辑可逐步迁到统一 EventReducer（若要全局单一订阅）
library;

import 'dart:async';
import '../../agent_client/agent_client.dart';

class SkillsRepository {
  Stream<List<dynamic>> get skillsStream => AgentClient()
      .events
      .where((event) => event.type == 'skill.list_response')
      .map((event) => event.payload['skills'] as List<dynamic>);

  void fetchSkills() {
    AgentClient().fetchSkills();
  }

  void toggleSkill(String skillId, bool enabled) {
    AgentClient().toggleSkill(skillId, enabled);
  }
}
