import 'dart:async';

import 'package:i18n/i18n.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:zora_flutter/app/language_provider.dart';

import '../../app/app_providers.dart';
import '../../app/runtime_events.dart';
import 'skill_models.dart';
import 'skills_repository.dart';

part 'skill_catalog.g.dart';

/// Borrows the shared event fan-out and owns just the Skill reply routing.
@Riverpod(keepAlive: true)
SkillsRepository skillsRepository(Ref ref) {
  final runtime = ref.watch(runtimeEventsProvider);
  final repository = RuntimeSkillsRepository(
    ref.watch(agentTransportProvider),
    runtime.events,
    runtime.connectionStatus,
    strings: () => ref.mounted ? ref.read(appStringsProvider) : defaultStrings,
  );
  ref.onDispose(repository.dispose);
  return repository;
}

/// Only catalogue state is shared. Filters and inspection belong to each page
/// and dialog, so opening a picker never fetches management details.
final class SkillCatalogState {
  const SkillCatalogState({
    required this.scope,
    required this.canManage,
    this.skills = const [],
    this.isLoading = true,
    this.busy = false,
    this.error,
  });

  final Object scope;
  final bool canManage;
  final List<SkillSummary> skills;
  final bool isLoading;
  final bool busy;
  final String? error;

  SkillSummary? find(String id) => skills.where((s) => s.id == id).firstOrNull;

  List<SkillSummary> visible(String filter) => skills
      .where(
        (s) => switch (filter) {
          'enabled' => s.available,
          'disabled' => !s.enabled,
          'issue' => s.issue.isNotEmpty,
          'builtin' => s.source == 'builtin',
          'imported' => s.source != 'builtin',
          _ => true,
        },
      )
      .toList();

  SkillCatalogState _update({
    List<SkillSummary>? skills,
    bool? busy,
    String? error,
    bool clearError = false,
    bool? canManage,
    bool? isLoading,
  }) => SkillCatalogState(
    scope: scope,
    canManage: canManage ?? this.canManage,
    skills: skills ?? this.skills,
    isLoading: isLoading ?? this.isLoading,
    busy: busy ?? this.busy,
    error: clearError ? null : error ?? this.error,
  );
}

/// One list request per Runtime at a time. Invalidations during a read request
/// one more pass, while concurrent UI readers join the same result.
@Riverpod(keepAlive: true)
class SkillCatalog extends _$SkillCatalog {
  late SkillsRepository _repository;
  Future<bool>? _reading;
  bool _dirty = false;
  bool _connected = false;
  bool _readFailed = false;
  int _generation = 0;
  int _changes = 0;

  @override
  SkillCatalogState build() {
    _repository = ref.watch(skillsRepositoryProvider);
    final subscription = _repository.changes.listen((_) => _invalidate());
    ref.listen(appStringsProvider, (before, after) {
      if (before?.localeName == after.localeName) return;
      if (!_repository.connected) {
        state = _initial();
      } else if (state.busy) {
        // Keep the optimistic row until the pending command is acknowledged.
        _dirty = true;
      } else {
        _scheduleRead();
      }
    });
    ref.onDispose(() {
      _generation++;
      _reading = null;
      subscription.cancel();
    });
    _connected = _repository.connected;
    if (_connected) unawaited(refresh());
    return _initial();
  }

  SkillCatalogState _initial() => SkillCatalogState(
    scope: _repository.scope,
    canManage: _repository.local && _repository.connected,
    isLoading: _repository.connected,
    error: _repository.connected
        ? null
        : ref.read(appStringsProvider).skillDisconnected,
  );

  /// Rejects dialog actions that outlived their originating Runtime.
  bool owns(Object scope) => ref.mounted && state.scope == scope;

  void _invalidate() {
    _changes++;
    if (_connected != _repository.connected ||
        _repository.scope != state.scope) {
      _connected = _repository.connected;
      _generation++;
      _reading = null;
      _dirty = false;
      _readFailed = false;
      state = _initial();
    }
    if (_repository.connected) _scheduleRead();
  }

  void _scheduleRead() {
    if (_reading != null) {
      _dirty = true;
    } else {
      unawaited(refresh());
    }
  }

  bool _current(int generation) => ref.mounted && generation == _generation;

  /// Refreshes summaries only. False means no fresh list was confirmed.
  Future<bool> refresh() => _reading ??= _load(_generation);

  Future<bool> _load(int generation) async {
    try {
      do {
        _dirty = false;
        final data = await _repository.request('skill.list');
        if (!_current(generation)) return false;
        if (_dirty) continue;
        final skills = (data['skills'] as List)
            .whereType<Map>()
            .map(SkillSummary.new)
            .toList();
        final self = skills.indexWhere(
          (s) => s.source == 'builtin' && s.id == 'zora-self-management',
        );
        if (self > 0) skills.insert(0, skills.removeAt(self));
        state = state._update(
          skills: List.unmodifiable(skills),
          canManage: _repository.local && data['can_manage'] != false,
          isLoading: false,
          clearError: state.isLoading || _readFailed,
        );
        _readFailed = false;
      } while (_dirty);
      return true;
    } catch (error) {
      if (_current(generation)) {
        _readFailed = true;
        state = state._update(
          error: skillError(error, ref.read(appStringsProvider)),
          isLoading: false,
        );
      }
      return false;
    } finally {
      if (_current(generation)) _reading = null;
    }
  }

  /// Checks the current Runtime before submitting an explicitly chosen Skill.
  Future<bool> available(String id) async {
    final generation = _generation;
    return await refresh() &&
        _current(generation) &&
        state.find(id)?.available == true;
  }

  void clearError() => state = state._update(clearError: true);

  /// Dispatches one local management operation. No mutation is retried.
  Future<SkillData?> command(
    String type, [
    SkillData payload = const {},
  ]) async {
    if (!state.canManage || state.busy) return null;
    final generation = _generation;
    final changes = _changes;
    _readFailed = false;
    state = state._update(busy: true, clearError: true);
    try {
      final result = await _repository.request(type, payload);
      if (!_current(generation)) return null;
      if (type == 'skill.rescan') {
        final errors = (result['errors'] as List? ?? []).join('\n');
        if (errors.isNotEmpty) state = state._update(error: errors);
      }
      // A successful write normally broadcasts skill.changed before its reply.
      if (changes == _changes &&
          !type.endsWith('.preview') &&
          !type.endsWith('.cancel')) {
        unawaited(refresh());
      }
      return result;
    } catch (error) {
      if (_current(generation)) {
        state = state._update(
          error: skillError(error, ref.read(appStringsProvider)),
        );
        unawaited(refresh());
      }
      return null;
    } finally {
      if (_current(generation)) {
        state = state._update(busy: false);
        if (_dirty && _reading == null) unawaited(refresh());
      }
    }
  }

  /// Roll back a failed optimistic update only if no newer summary replaced it.
  Future<void> toggleSkill(String id, bool enabled) async {
    final previous = state.find(id);
    if (previous == null || state.busy || !state.canManage) return;
    final optimistic = SkillSummary({...previous.data, 'enabled': enabled});
    _replace(previous, optimistic);
    final result = await command('skill.toggle', {
      ...previous.target,
      'enabled': enabled,
    });
    if (ref.mounted &&
        result == null &&
        identical(state.find(id), optimistic)) {
      _replace(optimistic, previous);
    }
  }

  void _replace(SkillSummary old, SkillSummary next) {
    state = state._update(
      skills: List.unmodifiable([
        for (final skill in state.skills) identical(skill, old) ? next : skill,
      ]),
    );
  }
}

String skillError(Object error, AppLocalizations l10n) =>
    error is StateError ? error.message : l10n.skillRetryOperation;

typedef SkillDetailKey = ({
  Object scope,
  String id,
  Object? revision,
  Object? digest,
});

/// A new scope, revision or digest creates a separate read. Closing a dialog
/// releases its result, and a late older reply cannot replace the new details.
@riverpod
Future<SkillDetail> skillDetail(Ref ref, SkillDetailKey key) async {
  final repository = ref.watch(skillsRepositoryProvider);
  ref.listen(appStringsProvider, (before, after) {
    if (before?.localeName != after.localeName) ref.invalidateSelf();
  });
  if (!repository.local ||
      repository.scope != key.scope ||
      key.revision == null) {
    throw StateError(ref.read(appStringsProvider).skillReadFailed);
  }
  final data = await repository.request('skill.detail', {
    'id': key.id,
    'digest': key.digest,
  });
  return SkillDetail(data);
}
