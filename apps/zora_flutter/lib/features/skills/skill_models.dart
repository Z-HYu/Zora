import 'package:zora_flutter/l10n/l10n.dart';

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

  /// Only built-in labels are translated. Imported names and descriptions belong to the user.
  String displayName(AppLocalizations l10n) =>
      source == 'builtin' &&
          id == 'zora-self-management' &&
          name == defaultStrings.skillManagerName
      ? l10n.skillManagerName
      : name;
  String displayDescription(AppLocalizations l10n) => source != 'builtin'
      ? description
      : switch (id) {
          'zora-self-management'
              when description == defaultStrings.skillManagerDescription =>
            l10n.skillManagerDescription,
          'file-organizer'
              when description == defaultStrings.skillOrganizerDescription =>
            l10n.skillOrganizerDescription,
          _ => description,
        };
  String sourceLabel(AppLocalizations l10n) => switch (source) {
    'builtin' => l10n.skillBuiltIn,
    'legacy' => l10n.skillMigrate,
    _ => l10n.skillImported,
  };
  String get issue => data['issue'] as String? ?? '';
  bool get enabled => data['enabled'] == true;
  bool get automatic => data['auto'] == true;
  bool get available => enabled && issue.isEmpty;
  String permissionLabel(AppLocalizations l10n) =>
      switch (data['permission_profile']) {
        'delete_approval' => l10n.skillPermissionDelete,
        'none' => l10n.skillPermissionNone,
        'read_only' => l10n.skillPermissionReadOnly,
        'high' => l10n.skillPermissionRisk,
        'declared' => l10n.skillPermissionTools,
        _ => sourceLabel(l10n),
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
