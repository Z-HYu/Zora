/// Stateless user commands and synchronous validation for the Runs workspace.
library;

import 'dart:convert';

import 'package:i18n/i18n.dart';

import '../../agent_client/event_reducer.dart';
import '../../agent_client/run_operation.dart';
import '../settings/settings_providers.dart';
import 'run_repository.dart';
import 'state/run_drafts.dart';
import 'state/run_projection.dart';
import 'state/runs_snapshot.dart';
import 'state/workspace_models.dart';
import 'widgets/timeline_builder.dart';

part 'run_debug.dart';

/// Reads the same immutable projection as Riverpod consumers and forwards
/// explicit actions. It owns neither event subscriptions nor business state.
class RunActions {
  RunActions(
    this._projection,
    this._repository,
    this.drafts,
    this._catalog, {
    AppLocalizations Function()? strings,
  }) : _strings = strings ?? (() => defaultStrings);

  final RunProjection _projection;
  final RunRepository _repository;
  final ModelCatalogState Function() _catalog;
  final AppLocalizations Function() _strings;

  /// Container-owned text drafts survive editor and route disposal.
  final RunDrafts drafts;

  RunsSnapshot get _snapshot => _projection.snapshot;
  WorkspaceEventState get _workspace => _snapshot.workspace;
  String? get _draftModelId => _snapshot.draftModelId;
  List<Map<String, dynamic>> get threads => _workspace.threads;
  List<Map<String, dynamic>> get approvals => _workspace.approvals;
  List<Map<String, dynamic>> get models => _catalog().chatModels;
  List<Map<String, dynamic>> get imageModels => _catalog().imageModels;
  bool get hasActiveImageModel =>
      imageModels.any((m) => ModelConfig(m).isActive);
  bool get supportsSkillSelection => _repository.supportsSkillSelection;
  String? get selectedThreadId => _snapshot.selectedThreadId;
  int get scope => _snapshot.scope;

  /// Only a confirmed execution may receive pause, model or stop commands.
  String? get confirmedActiveRunId =>
      RunSummary(_thread(selectedThreadId)).activeRunId;

  Map<String, dynamic>? _thread(String? id) =>
      threads.where((row) => row['id'] == id).firstOrNull;

  String? get activeRunId {
    final id = selectedThreadId;
    if (id == null) return null;
    final turn = timelineFor(id).pendingTurn;
    return confirmedActiveRunId ??
        (turn != null && turn.busy ? turn.runId : null);
  }

  bool get canSend => _snapshot.canSend && _repository.isConnected;
  RunTimelineState timelineFor(String threadId) =>
      _snapshot.timelineFor(threadId);

  /// Idempotent for callers that attach after bootstrap.
  void start() => _projection.start();

  /// Reserve the new conversation for the user's unsent input.
  void claimDraft() => _projection.claimDraft();

  /// Returns true only for a confirmed removal in this Runtime scope.
  bool wasThreadRemoved(String id) => _projection.wasThreadRemoved(id);

  void selectThread(String? threadId) => _projection.selectThread(threadId);

  bool canRetrySync(String threadId) =>
      _repository.isConnected && _snapshot.byThread[threadId]?.canRetry == true;

  void retrySync(String threadId) => _projection.retrySync(threadId);

  bool hasOlderMessages(String threadId) =>
      _snapshot.byThread[threadId]?.hasOlder == true;

  void loadOlderMessages(String threadId) =>
      _projection.loadOlderMessages(threadId);

  /// Retain the local timeline until the Runtime confirms deletion.
  void deleteThread(String threadId) => _projection.deleteThread(threadId);

  void renameThread(String threadId, String title) {
    if (title.trim().isNotEmpty) {
      _projection.renameThread(threadId, title.trim());
    }
  }

  void cancelRun(String runId) => _projection.controlRun('run.cancel', runId);

  void pauseRun(String runId) {
    _projection.controlRun('run.pause', runId);
  }

  void resumeRun(String runId) {
    _projection.controlRun('run.resume', runId);
  }

  void setRunModel(String runId, String modelId) {
    _projection.controlRun('run.model.set', runId, modelId: modelId);
  }

  void revealArtifact(String path) {
    _repository.revealArtifact(path);
  }

  String? get composerModelId => _catalog().resolveChat(
    draft: _draftModelId,
    pinned: RunSummary(_thread(selectedThreadId)).modelId,
  );

  void selectComposerModel(String modelId) {
    final active = confirmedActiveRunId;
    if (active != null) {
      setRunModel(active, modelId);
    } else {
      _projection.selectDraftModel(modelId);
    }
  }

  List<Map<String, dynamic>> _extractAttachmentsFromInput(
    List<Map<String, dynamic>>? input,
  ) {
    if (input == null || input.isEmpty) return const [];
    final attachments = <Map<String, dynamic>>[];
    for (final part in input) {
      final type = part['type']?.toString();
      if (type != 'image' && type != 'file') continue;
      final path = part['path']?.toString();
      final uri = part['uri']?.toString();
      final mime = part['mime']?.toString();
      final rawName = part['name']?.toString();
      final fallbackName = (path ?? uri ?? type ?? 'file').split('/').last;
      final name = (rawName != null && rawName.trim().isNotEmpty)
          ? rawName.trim()
          : fallbackName;
      final isImage =
          type == 'image' || (mime != null && mime.startsWith('image/'));
      attachments.add({
        'kind': isImage ? 'image' : 'file',
        'name': name,
        if (path != null && path.isNotEmpty) 'path': path,
        if (uri != null && uri.isNotEmpty) 'uri': uri,
        if (mime != null && mime.isNotEmpty) 'mime': mime,
        if (part['size'] is num) 'size': part['size'],
      });
    }
    return attachments;
  }

  bool canRetryTurn(String threadId, TimelineUserMessage message) {
    if (threadId != selectedThreadId || !canSend) return false;
    final timeline = timelineFor(threadId);
    final op = message.delivery;
    final eligible = op == null
        ? timeline.isTerminal
        : op.failed && timeline.pendingTurn?.commandId == op.commandId;
    return eligible &&
        timeline.pendingApprovals.isEmpty &&
        !message.isRemote &&
        message.attachments.every((file) => file.path?.isNotEmpty == true);
  }

  void retryTurn(String threadId, TimelineUserMessage message) {
    // Recheck synchronously: a second click can precede the optimistic rebuild.
    if (!canRetryTurn(threadId, message)) return;
    final input = <Map<String, dynamic>>[
      {
        'type': 'text',
        'text': message.text,
        if (message.directImage) 'intent': 'image.generate',
      },
      for (final file in message.attachments)
        {
          'type': file.isImage ? 'image' : 'file',
          'name': file.name,
          'path': ?file.path,
          'uri': ?file.uri,
          'mime': ?file.mime,
          'size': ?file.size,
        },
    ];
    createSkillRun(
      message.text,
      threadId: threadId,
      input: input,
      skillSelection: message.skillSelection,
      privacyMode: message.privacyMode,
    );
  }

  void createRun(
    String prompt, {
    String? threadId,
    List<Map<String, dynamic>>? input,
  }) => createSkillRun(prompt, threadId: threadId, input: input);

  /// Forward the input and the presentation metadata for its local echo.
  void createSkillRun(
    String prompt, {
    String? threadId,
    List<Map<String, dynamic>>? input,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  }) {
    final attachments = _extractAttachmentsFromInput(input);
    _projection.submit(
      prompt.trim().isEmpty ? _strings().runEmptyMessage : prompt,
      threadId: threadId,
      modelId: composerModelId,
      input: input,
      skillSelection: skillSelection,
      privacyMode: privacyMode,
      echo: {
        if (attachments.isNotEmpty) 'attachments': attachments,
        if (input?.any((part) => part['intent'] == 'image.generate') == true)
          'direct_image': true,
      },
    );
  }

  /// Bind approvals to the original execution even when another thread is open.
  void resolveApproval(String approvalId, String decision) =>
      _projection.resolveApproval(approvalId, decision);

  String formatTimeLabel(int? timestamp, [AppLocalizations? strings]) {
    final l10n = strings ?? _strings();
    if (timestamp == null) return '';
    final dt = DateTime.fromMillisecondsSinceEpoch(timestamp);
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inSeconds == 1) return l10n.runOneSecondAgo;
    if (diff.inMinutes < 1) return l10n.runJustNow;
    if (diff.inMinutes < 60) return l10n.runMinutesAgo(diff.inMinutes);
    if (diff.inHours < 24) return l10n.runHoursAgo(diff.inHours);
    return l10n.runCalendarDate(dt.month, dt.day);
  }
}

/// Resolves local receipt failures at display time so a locale change also
/// updates pending turns. Server-provided messages stay verbatim.
extension LocalizedRunOperation on RunOperation {
  /// Returns the explanation for this command, or null if no detail was recorded.
  String? localizedMessage(AppLocalizations l10n) => switch (message) {
    'run.dispatch_failed' => l10n.runSendError,
    'run.not_created' => l10n.runNotCreated,
    'run.rejected' => l10n.runRejected,
    'run.sync_pending' => l10n.runSyncPending,
    'run.disconnected_sync' => l10n.runDisconnectedSync,
    _ => message,
  };
}
