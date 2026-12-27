import 'package:i18n/i18n.dart';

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
  String displayName(AppLocalizations l10n) => source != 'builtin'
      ? name
      : switch (id) {
          'zora-self-management' => l10n.runtimeHistoryName,
          'file-organizer' => l10n.runtimeOrganizerName,
          _ => name,
        };
  String displayDescription(AppLocalizations l10n) => source != 'builtin'
      ? description
      : switch (id) {
          'zora-self-management' => l10n.runtimeHistoryDescription,
          'file-organizer' => l10n.runtimeOrganizerDescription,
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

/// Risk names belong to the protocol. Keep new values visible to older clients.
String skillRiskLabel(AppLocalizations strings, Object? risk) => switch (risk) {
  'low' => strings.runRiskLow,
  'medium' => strings.runRiskMedium,
  'high' => strings.runRiskHigh,
  'critical' => strings.runRiskCritical,
  _ => risk?.toString() ?? '—',
};

String skillStatusLabel(AppLocalizations strings, Object? status) =>
    switch (status) {
      'activated' => strings.runRunning,
      'completed' => strings.runCompleted,
      'cancelled' => strings.runCancelled,
      'failed' => strings.runFailed,
      _ => status?.toString() ?? '—',
    };

/// Keep identifiers and permission reasons exactly as declared in the skill.
String skillPermissionSummary(AppLocalizations strings, SkillData permission) =>
    [
      skillRiskLabel(strings, permission['risk']),
      if (permission['id'] case final String id) id,
      if (permission['reason'] case final String reason) reason,
    ].join(' · ');

class SkillChoice {
  const SkillChoice(this.id, this.name);
  final String? id;
  final String name;
  SkillData get payload =>
      id == null ? {'mode': 'off'} : {'mode': 'explicit', 'id': id};
}
