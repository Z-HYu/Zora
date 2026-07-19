/// Skills 页面状态：列表、选中项、toggle 乐观更新。
///
/// # 未来扩展
/// - 搜索 / 按 capability 过滤
/// - 与 run 激活 skill 高亮联动（只读 RunViewModel 注入，勿循环依赖）
library;

import 'dart:async';
import 'package:flutter/foundation.dart';
import 'skills_repository.dart';

class SkillsViewModel extends ChangeNotifier {
  final SkillsRepository _repository;
  StreamSubscription<List<dynamic>>? _skillsSubscription;

  List<dynamic> _skills = [];
  bool _isLoading = true;
  String? _selectedSkillId;

  SkillsViewModel({SkillsRepository? repository})
      : _repository = repository ?? SkillsRepository() {
    _init();
  }

  List<dynamic> get skills => _skills;
  bool get isLoading => _isLoading;
  String? get selectedSkillId => _selectedSkillId;

  void _init() {
    _skillsSubscription = _repository.skillsStream.listen(
      (updatedSkills) {
        _skills = updatedSkills.map((s) => Map<String, dynamic>.from(s as Map)).toList();
        _isLoading = false;
        if (_selectedSkillId == null && _skills.isNotEmpty) {
          _selectedSkillId = _skills.first['id'] as String;
        }
        notifyListeners();
      },
      onError: (error) {
        if (kDebugMode) {
          print('Error receiving skills stream in ViewModel: $error');
        }
      },
    );
    _repository.fetchSkills();
  }

  void selectSkill(String skillId) {
    if (_selectedSkillId != skillId) {
      _selectedSkillId = skillId;
      notifyListeners();
    }
  }

  void toggleSkill(String skillId, bool enabled) {
    _repository.toggleSkill(skillId, enabled);
    // Optimistic update of local state before WS roundtrip response
    final index = _skills.indexWhere((s) => s['id'] == skillId);
    if (index != -1) {
      _skills[index] = Map<String, dynamic>.from(_skills[index] as Map)..['enabled'] = enabled;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _skillsSubscription?.cancel();
    super.dispose();
  }
}
