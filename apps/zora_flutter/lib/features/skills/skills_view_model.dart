import 'dart:async';
import 'package:flutter/foundation.dart';
import 'skill_models.dart';
import 'skills_repository.dart';

class SkillsViewModel extends ChangeNotifier {
  SkillsViewModel({SkillsRepository? repository, this.summaryOnly = false})
    : _repository = repository ?? SkillsRepository() {
    _subscriptions.addAll([
      _repository.skillsStream.listen(_receive),
      _repository.changes.listen((_) => refresh()),
      _repository.connections.listen((connected) {
        if (connected) {
          refresh();
        } else {
          error = '连接已断开';
          _notify();
        }
      }),
    ]);
    refresh();
  }
  final SkillsRepository _repository;
  final bool summaryOnly;
  final _subscriptions = <StreamSubscription<dynamic>>[];
  bool _disposed = false;
  int _generation = 0;
  bool isLoading = true;
  bool busy = false;
  String? error;
  String? selectedSkillId;
  String? _detailId;
  SkillDetail? detail;
  bool loadingDetail = false;
  List<SkillSummary> skills = [];
  String filter = '全部';
  bool get canManage => _repository.local;
  SkillSummary? get selected =>
      skills.where((s) => s.id == selectedSkillId).firstOrNull;
  SkillSummary? get inspected =>
      skills.where((s) => s.id == _detailId).firstOrNull;
  List<SkillSummary> get visible => skills
      .where(
        (s) => switch (filter) {
          '启用' => s.available,
          '停用' => !s.enabled,
          '异常' => s.issue.isNotEmpty,
          '内置' => s.source == 'builtin',
          '导入' => s.source != 'builtin',
          _ => true,
        },
      )
      .toList();

  void refresh() => _repository.fetchSkills();
  void _notify() {
    if (!_disposed) notifyListeners();
  }

  void _receive(List<dynamic> data) {
    skills = data
        .whereType<Map>()
        .map((v) => SkillSummary(SkillData.from(v)))
        .toList();
    // Keep Zora's own controls first without reordering other installed skills.
    final self = skills.indexWhere(
      (s) => s.source == 'builtin' && s.id == 'zora-self-management',
    );
    if (self > 0) skills.insert(0, skills.removeAt(self));
    isLoading = false;
    _selectVisible();
  }

  void setFilter(String value) {
    filter = value;
    _selectVisible();
  }

  void _selectVisible() {
    final list = visible;
    if (!list.any((s) => s.id == selectedSkillId)) {
      selectedSkillId = list.firstOrNull?.id;
    }
    _load();
  }

  void selectSkill(String id) {
    selectedSkillId = id;
    _detailId = id;
    error = null;
    _load();
  }

  void closeDetails() {
    _detailId = null;
    loadingDetail = false;
    ++_generation;
    detail = null;
  }

  void _load() async {
    final current = inspected;
    final generation = ++_generation;
    detail = null;
    loadingDetail = !summaryOnly && canManage && current?['revision'] != null;
    _notify();
    if (!loadingDetail || current == null) return;
    try {
      final response = await _repository.request('skill.detail', {
        'id': current.id,
        'digest': current['digest'],
      });
      if (generation == _generation) detail = SkillDetail(response);
    } catch (e) {
      if (generation == _generation) error = _message(e);
    }
    if (generation == _generation) {
      loadingDetail = false;
      _notify();
    }
  }

  String _message(Object e) => e is StateError ? e.message : '技能操作失败，请重试';
  void clearError() {
    error = null;
    _notify();
  }

  Future<SkillData?> command(
    String type, [
    SkillData payload = const {},
  ]) async {
    if (busy || !canManage) return null;
    busy = true;
    error = null;
    _notify();
    try {
      final result = await _repository.request(type, payload);
      if (type == 'skill.import.commit') {
        selectedSkillId = result['id'] as String?;
      }
      if (type == 'skill.rescan') {
        final errors = (result['errors'] as List? ?? []).join('\n');
        if (errors.isNotEmpty) error = errors;
      }
      if (!type.endsWith('.preview') && !type.endsWith('.cancel')) refresh();
      return result;
    } catch (e) {
      error = _message(e);
      refresh();
      return null;
    } finally {
      busy = false;
      _notify();
    }
  }

  Future<void> toggleSkill(String id, bool enabled) async {
    final index = skills.indexWhere((s) => s.id == id);
    if (index < 0 || busy || !canManage) return;
    final old = skills[index];
    final optimistic = SkillSummary({...old.data, 'enabled': enabled});
    skills[index] = optimistic;
    final result = await command('skill.toggle', {
      ...old.target,
      'enabled': enabled,
    });
    if (result == null &&
        index < skills.length &&
        identical(skills[index], optimistic)) {
      skills[index] = old;
      _notify();
    }
  }

  Future<bool> available(String id) async {
    try {
      final data = await _repository.request('skill.list');
      return (data['skills'] as List)
          .whereType<Map>()
          .map((v) => SkillSummary(SkillData.from(v)))
          .any((s) => s.id == id && s.available);
    } catch (_) {
      return false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    super.dispose();
  }
}
