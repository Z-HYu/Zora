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
