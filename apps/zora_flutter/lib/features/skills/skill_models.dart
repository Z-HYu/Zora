import '../runs/immutable_json.dart';

typedef SkillData = Map<String, dynamic>;

class SkillSummary {
  SkillSummary(Map data) : data = freezeRow(data);
  final SkillData data;
  String get id => data['id'] as String;
  String get name => data['name'] as String? ?? id;
  String get description => data['description'] as String? ?? '';
  String get version => data['version'] as String? ?? '';
  String get source => data['source'] as String? ?? '';
  String get sourceLabel => switch (source) {
    'builtin' => '内置',
    'legacy' => '待迁移',
    _ => '本地导入',
  };
  String get issue => data['issue'] as String? ?? '';
  bool get enabled => data['enabled'] == true;
  bool get automatic => data['auto'] == true;
  bool get available => enabled && issue.isEmpty;
  String get permissionLabel => switch (data['permission_profile']) {
    'delete_approval' => '删除需审批',
    'none' => '无需敏感权限',
    'read_only' => '只读分析',
    'high' => '高风险需审批',
    'declared' => '含工具或权限声明',
    _ => sourceLabel,
  };
  SkillData get target => {'id': id, 'revision': data['revision']};
  Object? operator [](String key) => data[key];
}

class SkillDetail {
  SkillDetail(SkillData data) : data = freezeRow(data);
  final SkillData data;
  String get instructions => data['instructions'] as String? ?? '';
  String get issue => data['issue'] as String? ?? '';
  List<String> strings(String key) =>
      (data[key] as List? ?? []).map((e) => e.toString()).toList();
  List<SkillData> records(String key) => (data[key] as List? ?? [])
      .whereType<Map>()
      .map((v) => SkillData.from(v))
      .toList();
}

class SkillChoice {
  const SkillChoice(this.id, this.name);
  final String? id;
  final String name;
  SkillData get payload =>
      id == null ? {'mode': 'off'} : {'mode': 'explicit', 'id': id};
}
