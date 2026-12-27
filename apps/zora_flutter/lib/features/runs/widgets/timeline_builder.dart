/// Project thread events into presentation items, one segment per run.
library;

import 'package:zora_flutter/l10n/l10n.dart';

import 'dart:convert';

import '../../../agent_client/event_reducer.dart';
import '../../../agent_client/models.dart';
import '../../../agent_client/run_operation.dart';
import '../immutable_json.dart';
import '../thread_timeline.dart';
import '../tool_presentation.dart';
import 'tool_surface.dart';

part 'timeline_projection.dart';

/// 时间线渲染单元。
sealed class TimelineItem {
  const TimelineItem();
}

/// 用户消息附件元数据（从消息体或 payload 提取）。
class MessageAttachment {
  final String name;
  final String? path;
  final String? sizeLabel;
  final String? mime;
  final int? size;
  final String? uri;
  final bool isImage;

  const MessageAttachment({
    required this.name,
    this.path,
    this.sizeLabel,
    this.mime,
    this.size,
    this.uri,
    this.isImage = false,
  });
}

class TimelineUserMessage extends TimelineItem {
  final String messageId;
  final String text;
  final int createdAt;
  final String scope;
  final List<MessageAttachment> attachments;
  final bool directImage;
  final String privacyMode;
  final Map<String, dynamic>? skillSelection;
  final RunOperation? delivery;
  final String? runId;

  /// User input is unique per execution even before its message ID arrives.
  String get stableId => runId ?? messageId;

  const TimelineUserMessage({
    required this.messageId,
    required this.text,
    required this.createdAt,
    this.scope = 'local',
    this.attachments = const [],
    this.directImage = false,
    this.privacyMode = 'allow_cloud',
    this.skillSelection,
    this.delivery,
    this.runId,
  });

  bool get isRemote => scope == 'remote' || scope == 'relay';
}

class TimelineAssistantMessage extends TimelineItem {
  final String messageId;
  final String text;
  final int createdAt;
  final bool streaming;
  const TimelineAssistantMessage({
    required this.messageId,
    required this.text,
    required this.createdAt,
    this.streaming = false,
  });
}

class TimelineMetaStarted extends TimelineItem {
  final int createdAt;

  /// True while this turn is still running — UI pulses the play icon (text stays「已开始」).
  final bool live;
  const TimelineMetaStarted({required this.createdAt, this.live = false});
}

class TimelineMetaCompleted extends TimelineItem {
  final TimelineUserMessage? retryMessage;
  final int createdAt;
  final int? durationMs;
  final int toolCount;
  const TimelineMetaCompleted({
    this.retryMessage,
    required this.createdAt,
    this.durationMs,
    this.toolCount = 0,
  });
}

class TimelineMetaCancelled extends TimelineItem {
  final TimelineUserMessage? retryMessage;
  final int createdAt;
  final bool interruptedReply;
  const TimelineMetaCancelled({
    required this.createdAt,
    this.retryMessage,
    this.interruptedReply = false,
  });
}

class TimelineRunPaused extends TimelineItem {
  final int createdAt;
  const TimelineRunPaused({required this.createdAt});
}

class TimelineModelChanged extends TimelineItem {
  final String eventId;
  final String modelId;
  final int createdAt;
  const TimelineModelChanged({
    required this.eventId,
    required this.modelId,
    required this.createdAt,
  });
}

class TimelineMetaFailed extends TimelineItem {
  final TimelineUserMessage? retryMessage;
  final int createdAt;
  final String error;
  final String? code;
  final bool recoverable;
  const TimelineMetaFailed({
    this.retryMessage,
    required this.createdAt,
    required this.error,
    this.code,
    this.recoverable = false,
  });
}

class TimelineStepPill extends TimelineItem {
  final String eventId;
  final String stepName;
  final String summary;
  final int createdAt;
  const TimelineStepPill({
    required this.eventId,
    required this.stepName,
    required this.summary,
    required this.createdAt,
  });
}

enum SecurityAlertKind { injectionHint, policyViolation }

class TimelineSecurityAlert extends TimelineItem {
  final String eventId;
  final SecurityAlertKind kind;
  final String title;
  final String detail;
  final String? ruleTag;
  final int createdAt;

  const TimelineSecurityAlert({
    required this.eventId,
    required this.kind,
    required this.title,
    required this.detail,
    this.ruleTag,
    required this.createdAt,
  });
}

class StateDeltaEntry {
  final String key;
  final String? previous;
  final String current;

  const StateDeltaEntry({
    required this.key,
    this.previous,
    required this.current,
  });
}

class TimelineStateDelta extends TimelineItem {
  final String eventId;
  final int? rev;
  final List<StateDeltaEntry> entries;
  final int createdAt;

  const TimelineStateDelta({
    required this.eventId,
    this.rev,
    required this.entries,
    required this.createdAt,
  });
}

class TimelineGenUiCard extends TimelineItem {
  final String eventId;
  final String component;
  final String schema;
  final Map<String, dynamic> props;
  final bool validationFailed;
  final String? errorMessage;
  final int createdAt;

  const TimelineGenUiCard({
    required this.eventId,
    required this.component,
    required this.schema,
    this.props = const {},
    this.validationFailed = false,
    this.errorMessage,
    required this.createdAt,
  });
}

enum ProcessStepKind { skill, tool, approval }

enum ProcessStepStatus {
  pending,
  running,
  done,
  failed,
  denied,
  waiting,
  expired,
}

class ToolImageItem {
  final String path;
  final String? uri;
  final String mime;
  final int? width;
  final int? height;
  final int? bytes;
  final String? model;
  final String? prompt;

  const ToolImageItem({
    required this.path,
    this.uri,
    this.mime = 'image/png',
    this.width,
    this.height,
    this.bytes,
    this.model,
    this.prompt,
  });

  String get sizeLabel {
    final parts = <String>[];
    if (width != null && height != null && width! > 0 && height! > 0) {
      parts.add('${width}x$height');
    }
    final shortMime = mime.contains('/')
        ? mime.split('/').last.toUpperCase()
        : mime;
    if (shortMime.isNotEmpty) parts.add(shortMime);
    if (bytes != null && bytes! > 0) {
      if (bytes! < 1024) {
        parts.add('$bytes B');
      } else if (bytes! < 1024 * 1024) {
        parts.add('${(bytes! / 1024).toStringAsFixed(1)} KB');
      } else {
        parts.add('${(bytes! / (1024 * 1024)).toStringAsFixed(1)} MB');
      }
    }
    return parts.join(' · ');
  }
}

class ProcessStep {
  ToolPresentation get presentation => kind == ProcessStepKind.tool
      ? ToolPresentation.forName(toolName)
      : ToolPresentation.standard;
  bool get isImageGeneration =>
      presentation == ToolPresentation.imageGeneration;
  bool get isCapture => presentation == ToolPresentation.screenCapture;
  bool get isInFlight =>
      status == ProcessStepStatus.pending ||
      status == ProcessStepStatus.running;
  final ImageGenerationLayout? plannedImageLayout;
  ImageGenerationLayout get imageLayout =>
      plannedImageLayout ?? ImageGenerationLayout.parse(argsJson);

  final String id;
  final ProcessStepKind kind;
  final ProcessStepStatus status;
  final String title;
  final String? toolName;
  final String? detail;
  final int createdAt;
  final String? approvalId;
  final String? approvalSummary;
  final String? approvalCommand;
  final String? riskLevel;
  final bool isRemote;

  /// Structured tool arguments JSON (from tool.requested preview or tool.args_delta).
  final String? argsJson;

  /// Separate collapsible result preview for completed/failed tools.
  final String? resultPreview;

  /// Tool execution duration in milliseconds.
  final int? durationMs;

  /// Optional tool progress [0.0..1.0] and status message (from tool.progress).
  final double? progress;
  final String? progressMessage;

  /// Local PNG path from `screen.capture` or primary generated image.
  final String? imagePath;

  /// All images returned by `image.generate` or `screen.capture`.
  final List<ToolImageItem> images;

  const ProcessStep({
    required this.id,
    required this.kind,
    required this.status,
    required this.title,
    this.toolName,
    this.detail,
    required this.createdAt,
    this.approvalId,
    this.approvalSummary,
    this.approvalCommand,
    this.riskLevel,
    this.isRemote = false,
    this.argsJson,
    this.resultPreview,
    this.durationMs,
    this.progress,
    this.progressMessage,
    this.imagePath,
    this.plannedImageLayout,
    this.images = const [],
  });
}

bool _looksLikeImagePath(String path, String mime) {
  if (mime.startsWith('image/')) return true;
  final lower = path.toLowerCase();
  return lower.endsWith('.png') ||
      lower.endsWith('.jpg') ||
      lower.endsWith('.jpeg') ||
      lower.endsWith('.webp') ||
      lower.endsWith('.gif');
}

/// Pull all image items out of a `screen.capture` or `image.generate` result payload.
List<ToolImageItem> imagesFromToolResult(dynamic result) {
  if (result is! Map) return const [];
  if (result['ok'] == false) return const [];

  final model = result['model']?.toString();
  final prompt = result['prompt']?.toString();
  final rawList = result['images'];
  final out = <ToolImageItem>[];
  if (rawList is List) {
    for (final entry in rawList) {
      if (entry is! Map) continue;
      final path = entry['path']?.toString();
      if (path == null || path.isEmpty) continue;
      final mime = entry['mime']?.toString() ?? 'image/png';
      if (!_looksLikeImagePath(path, mime)) continue;
      out.add(
        ToolImageItem(
          path: path,
          uri: entry['uri']?.toString(),
          mime: mime,
          width: (entry['width'] as num?)?.toInt(),
          height: (entry['height'] as num?)?.toInt(),
          bytes: (entry['bytes'] as num?)?.toInt(),
          model: model,
          prompt: entry['revisedPrompt']?.toString() ?? prompt,
        ),
      );
    }
  }
  if (out.isNotEmpty) return out;

  final path = result['path']?.toString();
  if (path == null || path.isEmpty) return const [];
  final mime = result['mime']?.toString() ?? 'image/png';
  if (!_looksLikeImagePath(path, mime)) return const [];
  return [
    ToolImageItem(
      path: path,
      uri: result['uri']?.toString(),
      mime: mime,
      width: (result['width'] as num?)?.toInt(),
      height: (result['height'] as num?)?.toInt(),
      bytes: (result['bytes'] as num?)?.toInt(),
      model: model,
      prompt: result['revisedPrompt']?.toString() ?? prompt,
    ),
  ];
}

/// Pull a local image path out of a tool result payload.
String? imagePathFromToolResult(dynamic result) {
  final imgs = imagesFromToolResult(result);
  return imgs.isEmpty ? null : imgs.first.path;
}

class TimelineProcess extends TimelineItem {
  final List<ProcessStep> steps;
  final bool isRunning;
  final bool forceExpand;

  /// Stable per-turn id (usually `run.started` createdAt) for enter animation keys.
  final String turnKey;
  const TimelineProcess({
    required this.steps,
    required this.isRunning,
    this.forceExpand = false,
    required this.turnKey,
  });
}

/// Visible reasoning summary from real `reasoning.*` events (not client-synthesized).
class TimelineReasoning extends TimelineItem {
  final String messageId;
  final String text;
  final int createdAt;
  final bool streaming;
  final int? durationMs;
  final bool hasEncrypted;
  const TimelineReasoning({
    required this.messageId,
    required this.text,
    required this.createdAt,
    this.streaming = false,
    this.durationMs,
    this.hasEncrypted = false,
  });
}

/// Projects a detached snapshot from scratch with the streaming renderer's rules.
/// Long-lived consumers should retain a [TimelineProjector] between frames.
List<TimelineItem> buildTimelineItems(
  RunTimelineState state, {
  AppLocalizations? strings,
}) => TimelineProjector().project(state, strings: strings);

/// Message history has no lifecycle events. Run identity delimits each turn.
List<List<ZoraEvent>> _splitTurns(List<ZoraEvent> events) {
  final segments = <List<ZoraEvent>>[];
  var current = <ZoraEvent>[];

  for (final e in events) {
    if (current.isNotEmpty && current.last.runId != e.runId) {
      segments.add(current);
      current = <ZoraEvent>[];
    }
    current.add(e);
  }
  if (current.isNotEmpty) {
    segments.add(current);
  }
  return segments;
}

class _MsgAcc {
  final String id;
  String role;
  String scope;
  final int firstAt;
  bool completed = false;
  List<MessageAttachment> attachments = const [];

  _MsgAcc({
    required this.id,
    required this.role,
    required this.scope,
    required this.firstAt,
  });
}

String _assistantDisplayText(String text, {required bool streaming}) {
  final body = text.trimLeft();
  if (!body.startsWith('<')) return text;

  const marker = '<<<tool_call>>>';
  final prefix = body.length < marker.length
      ? body
      : body.substring(0, marker.length);
  if (!marker.startsWith(prefix.toLowerCase())) return text;
  if (streaming) return '';

  const end = '<<<end>>>';
  final complete = body.trimRight();
  if (!complete.endsWith(end)) return text;
  try {
    final call = jsonDecode(
      complete.substring(marker.length, complete.length - end.length),
    );
    if (call is Map && (call['name'] ?? call['tool']) is String) {
      return '';
    }
  } on FormatException {
    // Malformed examples are ordinary assistant text.
  }
  return text;
}

String? _formatAttachmentSize(dynamic rawSize) {
  if (rawSize is! num) return null;
  final bytes = rawSize.toInt();
  if (bytes < 0) return null;
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}

List<MessageAttachment> _parseMessageAttachments(dynamic raw) {
  if (raw is! List) return const [];
  final result = <MessageAttachment>[];
  for (final item in raw) {
    if (item is! Map) continue;
    final kind = item['kind']?.toString() ?? item['type']?.toString();
    final rawPath = item['path']?.toString();
    final rawUri = item['uri']?.toString();
    final effectivePath = (rawPath != null && rawPath.trim().isNotEmpty)
        ? rawPath.trim()
        : (rawUri != null && rawUri.trim().isNotEmpty ? rawUri.trim() : null);
    final rawName = item['name']?.toString();
    final name = (rawName != null && rawName.trim().isNotEmpty)
        ? rawName.trim()
        : (effectivePath != null
              ? effectivePath.split('/').last
              : (kind == 'image' ? 'image' : 'file'));
    final mime = item['mime']?.toString();
    final lower = name.toLowerCase();
    final isImage =
        kind == 'image' ||
        (mime != null && mime.startsWith('image/')) ||
        lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
    result.add(
      MessageAttachment(
        name: name,
        path: effectivePath,
        sizeLabel: _formatAttachmentSize(item['size']),
        mime: mime,
        size: item['size'] is num ? (item['size'] as num).toInt() : null,
        uri: rawUri,
        isImage: isImage,
      ),
    );
  }
  return List.unmodifiable(result);
}

String? _formatJsonPretty(dynamic value) {
  if (value == null) return null;
  if (value is String) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      return const JsonEncoder.withIndent('  ').convert(decoded);
    } catch (_) {
      return trimmed;
    }
  }
  try {
    return const JsonEncoder.withIndent('  ').convert(value);
  } catch (_) {
    return value.toString();
  }
}

/// One turn's presentation indexes. Text and approval truth stay in the
/// domain snapshot. Only newly appended events update these indexes.
final class _TurnProjection {
  _TurnProjection(this.l10n);

  final AppLocalizations l10n;
  List<ZoraEvent> turnEvents = const [];
  List<TimelineItem> items = const [];
  bool active = false;
  int? startedAt;
  int? completedAt;
  int? durationMs;
  int? cancelledAt;
  int? pausedAt;
  String? failError;
  String? failCode;
  bool failRecoverable = false;
  var hasTerminal = false;
  var directImage = false;
  var privacyMode = 'allow_cloud';
  Map<String, dynamic>? skillSelection;
  var interruptedReply = false;

  final messages = <String, _MsgAcc>{};
  final messageOrder = <String>[];

  final toolTitles = <String, String>{};
  final toolStatus = <String, ProcessStepStatus>{};
  final toolDetail = <String, String>{};
  final toolArgs = <String, String>{};
  final toolResult = <String, String>{};
  final toolDuration = <String, int>{};
  final toolStartedAt = <String, int>{};
  final toolProgress = <String, double>{};
  final toolProgressMsg = <String, String>{};
  final toolRisk = <String, String>{};
  final toolImage = <String, String>{};
  final toolImages = <String, List<ToolImageItem>>{};
  final imageLayouts = <String, ImageGenerationLayout>{};
  final toolOrder = <String>[];
  final toolAt = <String, int>{};
  final skillSteps = <ProcessStep>[];
  final approvalSteps = <ProcessStep>[];
  final stepPills = <TimelineStepPill>[];
  final securityAlerts = <TimelineSecurityAlert>[];
  final stateDeltas = <TimelineStateDelta>[];
  final modelChanges = <TimelineModelChanged>[];
  final genUiCards = <TimelineGenUiCard>[];
  final surfaces = <String, TimelineGenUiCard>{};
  final recoverableErrors = <TimelineMetaFailed>[];

  // Reasoning blocks in this turn, in display order.
  final reasoningIds = <String>[];
  final reasoningFirstAt = <String, int>{};
  final reasoningEndAt = <String, int>{};
  final reasoningEncrypted = <String, bool>{};

  void markPaused(int timestamp) {
    pausedAt = timestamp;
    // A resumed request continues the reply but starts fresh reasoning IDs.
    for (final id in reasoningIds) {
      reasoningEndAt[id] ??= timestamp;
    }
  }

  final steps = <ZoraEvent>[];
  bool hasReasoningDelta = false;

  void _addStep(ZoraEvent e) {
    if (e.payload is Map) {
      final p = e.payload as Map;
      final name = p['step_name']?.toString() ?? 'step';
      final complexity = p['complexity']?.toString();
      final thinking = p['thinking']?.toString();
      final reason = p['reason']?.toString();
      final modelRouted =
          p['source'] == 'model' ||
          p['classifier'] == 'matched' ||
          p['classifier'] == 'clarify';
      // Retry preserves explicit and legacy direct-mode input. A model's
      // previous decision must not become an explicit client command.
      if (name == 'task_route' && reason == 'image_direct' && !modelRouted) {
        directImage = true;
      }
      final parts = <String>[
        ?complexity,
        if (thinking != null)
          switch (thinking) {
            'off' when hasReasoningDelta => l10n.runThinkingStillReceived,
            'off' => l10n.runThinkingOff,
            'on' => l10n.runThinkingOn,
            'auto' => l10n.runThinkingAuto,
            _ => 'thinking: $thinking',
          },
        if (reason != null && reason.isNotEmpty && reason != 'model_route')
          reason,
      ];
      final summary = name != 'task_route'
          ? parts.join(' · ')
          : switch (reason) {
              'image_direct' when modelRouted => l10n.runImageViaModel,
              'image_direct' => l10n.runImageExplicit,
              'self_management' when modelRouted => l10n.runManagementViaModel,
              'self_management' => l10n.runManagementLocal,
              'history_help' when modelRouted => l10n.runHelpViaModel,
              'history_help' => l10n.runHelpLocal,
              'history_clarify' when p['classifier'] == 'failed' =>
                l10n.runRouteFailed,
              'history_clarify' when modelRouted => l10n.runConfirmRange,
              'history_clarify' => l10n.runCheckedLocally,
              'model_skill' => l10n.runModelSkill(
                p['skill_id'] ?? l10n.runAutoMatch,
              ),
              'model_route' => [l10n.runModelRoute, ...parts].join(' · '),
              'skill_unavailable' when modelRouted =>
                l10n.runChosenSkillUnavailable,
              'skill_unavailable' => l10n.runSkillUnavailable,
              'route_clarify' when p['classifier'] == 'failed' =>
                l10n.runRouteFailed,
              'route_clarify' when modelRouted => l10n.runConfirmAction,
              'route_clarify' => l10n.runLocalConfirm,
              'mock_command' => l10n.runMockCommand,
              'mock' => l10n.runMockChat,
              _ when p['classifier'] == 'failed' => l10n.runRouteFallback,
              _ => parts.join(' · '),
            };
      final isDup = stepPills.any(
        (existing) => existing.stepName == name && existing.summary == summary,
      );
      if (!isDup) {
        stepPills.add(
          TimelineStepPill(
            eventId: e.eventId,
            stepName: name,
            summary: summary,
            createdAt: e.createdAt,
          ),
        );
      }
    }
  }

  void append(ZoraEvent e, RunTimelineState state) {
    // A partial replay can start at tool.started or tool.completed. Group
    // these by call id just like a full stream, never by the result's path.
    if (e.type.startsWith('tool.') && e.payload is Map) {
      final p = e.payload as Map;
      final tid = p['tool_call_id']?.toString();
      final name = p['tool_name']?.toString();
      if (tid != null && tid.isNotEmpty && name != null && name.isNotEmpty) {
        if (!toolTitles.containsKey(tid)) toolOrder.add(tid);
        toolTitles[tid] = name;
        toolAt[tid] ??= e.createdAt;
        if (p['image_layout'] is Map) {
          imageLayouts[tid] = ImageGenerationLayout.parse(p['image_layout']);
        }
      }
    }
    switch (e.type) {
      case 'run.started':
        startedAt = e.createdAt;
        pausedAt = null;
        break;
      case 'run.resumed':
        pausedAt = null;
        break;
      case 'run.paused':
        markPaused(e.createdAt);
        break;
      case 'run.status_changed':
        if (e.payload is Map) {
          final st = (e.payload as Map)['status']?.toString();
          if (st == 'paused') {
            markPaused(e.createdAt);
          } else if (st == 'running') {
            pausedAt = null;
          }
        }
        break;
      case 'run.completed':
        if (e.payload case {'duration_ms': final int duration}) {
          durationMs = duration;
        }
        hasTerminal = true;
        pausedAt = null;
        completedAt = e.createdAt;
        break;
      case 'run.cancelled':
        hasTerminal = true;
        if (e.payload case {'interrupted_message_id': String()}) {
          interruptedReply = true;
        }
        pausedAt = null;
        cancelledAt = e.createdAt;
        break;
      case 'run.failed':
        hasTerminal = true;
        pausedAt = null;
        completedAt = e.createdAt;
        if (e.payload is Map) {
          final p = e.payload as Map;
          failError =
              p['error']?.toString() ??
              p['message']?.toString() ??
              l10n.runExecutionFailed;
          failCode = p['code']?.toString();
          failRecoverable = p['recoverable'] == true;
        } else {
          failError = l10n.runExecutionFailed;
        }
        break;
      case 'error':
        if (e.payload is Map) {
          final p = e.payload as Map;
          final msg =
              p['message']?.toString() ??
              p['error']?.toString() ??
              l10n.runRuntimeError;
          final code = p['code']?.toString();
          final rec = p['recoverable'] != false;
          recoverableErrors.add(
            TimelineMetaFailed(
              createdAt: e.createdAt,
              error: msg,
              code: code,
              recoverable: rec,
            ),
          );
        }
        break;
      case 'run.model_changed':
        if (e.payload is Map) {
          final p = e.payload as Map;
          final mid = (p['model_id'] ?? p['model'])?.toString();
          if (mid != null && mid.isNotEmpty) {
            modelChanges.add(
              TimelineModelChanged(
                eventId: e.eventId,
                modelId: mid,
                createdAt: e.createdAt,
              ),
            );
          }
        }
        break;
      case 'step.finished':
        steps.add(e);
        _addStep(e);
        break;
      case 'security.injection_hint':
        if (e.payload is Map) {
          final p = e.payload as Map;
          final matches = p['matches'];
          String ruleId = 'injection_hint';
          String detail = l10n.runInjectionNotice;
          if (matches is List && matches.isNotEmpty && matches.first is Map) {
            final first = matches.first as Map;
            ruleId = first['id']?.toString() ?? ruleId;
            final excerpt = first['excerpt']?.toString();
            if (excerpt != null && excerpt.isNotEmpty) {
              detail = l10n.runInjectionRule(ruleId, excerpt);
            }
          }
          securityAlerts.add(
            TimelineSecurityAlert(
              eventId: e.eventId,
              kind: SecurityAlertKind.injectionHint,
              title: l10n.runInjectionTitle,
              detail: detail,
              ruleTag: ruleId,
              createdAt: e.createdAt,
            ),
          );
        }
        break;
      case 'policy.violation':
        if (e.payload is Map) {
          final p = e.payload as Map;
          final backend = p['backend_name']?.toString() ?? l10n.runCloudModel;
          final mode = p['privacy_mode']?.toString() ?? 'local_only';
          securityAlerts.add(
            TimelineSecurityAlert(
              eventId: e.eventId,
              kind: SecurityAlertKind.policyViolation,
              title: l10n.runPrivacyBlocked(mode),
              detail:
                  p['message']?.toString() ?? l10n.runPrivacyMessage(backend),
              ruleTag: 'policy.violation',
              createdAt: e.createdAt,
            ),
          );
        }
        break;
      case 'state.delta':
      case 'state.snapshot':
        if (e.payload is Map) {
          final p = e.payload as Map;
          final revRaw = p['rev'] ?? p['revision'];
          final rev = revRaw is num ? revRaw.toInt() : null;
          final entries = <StateDeltaEntry>[];
          final changes = p['changes'] ?? p['delta'] ?? p['patch'];
          if (changes is List) {
            for (final item in changes) {
              if (item is Map) {
                final key =
                    (item['key'] ?? item['path'])?.toString() ?? 'state';
                final prev = item['previous']?.toString();
                final curr =
                    (item['current'] ?? item['value'])?.toString() ?? '';
                entries.add(
                  StateDeltaEntry(key: key, previous: prev, current: curr),
                );
              }
            }
          } else if (changes is Map) {
            for (final entry in changes.entries) {
              entries.add(
                StateDeltaEntry(
                  key: entry.key.toString(),
                  current: entry.value.toString(),
                ),
              );
            }
          }
          if (entries.isNotEmpty) {
            stateDeltas.add(
              TimelineStateDelta(
                eventId: e.eventId,
                rev: rev,
                entries: List.unmodifiable(entries),
                createdAt: e.createdAt,
              ),
            );
          }
        }
        break;
      case 'activity.snapshot':
      case 'activity.delta':
        final payload = e.payload as Map;
        final id = payload['message_id'] as String;
        final previous = surfaces[id];
        try {
          surfaces[id] = TimelineGenUiCard(
            eventId: id,
            component: 'ToolSurface',
            schema: 'a2ui-surface',
            props: freezeRow(toolActivity(id, payload, previous?.props)),
            createdAt: previous?.createdAt ?? e.createdAt,
          );
        } catch (_) {
          surfaces[id] ??= TimelineGenUiCard(
            eventId: id,
            component: 'ToolSurface',
            schema: 'a2ui-surface',
            validationFailed: true,
            createdAt: e.createdAt,
          );
        }
        break;
      case 'ui.render_requested':
        if (e.payload is Map) {
          final p = Map<String, dynamic>.from(e.payload as Map);
          final component = p['component']?.toString() ?? 'CustomCard';
          final schema = p['schema']?.toString() ?? 'zora.ui.a2ui.v1';
          final props = p['props'] is Map
              ? Map<String, dynamic>.from(p['props'] as Map)
              : const <String, dynamic>{};
          genUiCards.add(
            TimelineGenUiCard(
              eventId: e.eventId,
              component: component,
              schema: schema,
              props: freezeRow(props),
              createdAt: e.createdAt,
            ),
          );
        }
        break;
      case 'ui.validation_failed':
        if (e.payload is Map) {
          final p = e.payload as Map;
          genUiCards.add(
            TimelineGenUiCard(
              eventId: e.eventId,
              component: p['component']?.toString() ?? 'UnknownComponent',
              schema: p['schema']?.toString() ?? 'zora.ui.a2ui.v1',
              validationFailed: true,
              errorMessage:
                  p['message']?.toString() ??
                  p['code']?.toString() ??
                  'UI_COMPONENT_NOT_ALLOWED',
              createdAt: e.createdAt,
            ),
          );
        }
        break;
      case 'message.started':
      case 'message.delta':
      case 'message.completed':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final id = p['message_id']?.toString();
        if (id == null) break;
        final role = p['role']?.toString() ?? 'assistant';
        if (!messages.containsKey(id)) {
          messages[id] = _MsgAcc(
            id: id,
            role: role,
            scope: e.scope,
            firstAt: e.createdAt,
          );
          messageOrder.add(id);
        } else {
          if (p['role'] != null) messages[id]!.role = role;
        }
        if (messages[id]!.role == 'user') {
          if (p['direct_image'] == true) directImage = true;
          if (p['privacy_mode'] case final String mode) privacyMode = mode;
          if (p['remote'] == true) messages[id]!.scope = 'remote';
          if (p['skill_selection'] case final Map selection) {
            skillSelection = freezeRow(selection);
          }
        }
        final parsedAtts = _parseMessageAttachments(p['attachments']);
        if (parsedAtts.isNotEmpty) {
          messages[id]!.attachments = parsedAtts;
        }
        if (e.type == 'message.completed') {
          messages[id]!.completed = true;
        }
        break;
      case 'reasoning.started':
      case 'reasoning.message.started':
      case 'reasoning.message.delta':
      case 'reasoning.message.completed':
      case 'reasoning.completed':
      case 'reasoning.encrypted':
        // A later reasoning delta changes the wording of earlier route pills.
        if (e.type == 'reasoning.message.delta' && !hasReasoningDelta) {
          hasReasoningDelta = true;
          stepPills.clear();
          steps.forEach(_addStep);
        }
        if (e.payload is! Map) break;
        final rid =
            (e.payload as Map)['message_id']?.toString() ??
            (reasoningIds.isNotEmpty
                ? reasoningIds.last
                : 'reason_${e.eventId}');
        if (rid.isEmpty) break;
        if (!reasoningFirstAt.containsKey(rid)) {
          reasoningIds.add(rid);
          reasoningFirstAt[rid] = e.createdAt;
        }
        if (e.type == 'reasoning.encrypted') {
          reasoningEncrypted[rid] = true;
        }
        if (e.type == 'reasoning.message.completed' ||
            e.type == 'reasoning.completed') {
          reasoningEndAt[rid] = e.createdAt;
        }
        break;
      case 'skill.matched':
        if (e.payload is Map && e.payload['candidates'] is List) {
          skillSteps.add(
            ProcessStep(
              id: 'skill_${e.eventId}',
              kind: ProcessStepKind.skill,
              status: ProcessStepStatus.done,
              title: l10n.runMultipleSkills,
              detail: (e.payload['candidates'] as List).join(' · '),
              createdAt: e.createdAt,
            ),
          );
        }
        break;
      case 'skill.activated':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        if (p['selection'] == 'explicit' && p['skill_id'] is String) {
          skillSelection ??= freezeRow({
            'mode': 'explicit',
            'id': p['skill_id'],
          });
        }
        final name = p['skill_name']?.toString() ?? l10n.runSkill;
        final ver = p['version']?.toString() ?? '';
        final score = p['match_score'];
        skillSteps.add(
          ProcessStep(
            id: 'skill_${e.eventId}',
            kind: ProcessStepKind.skill,
            status: ProcessStepStatus.done,
            title: l10n.runSkillActivated(
              ver.isNotEmpty ? '$name v$ver' : name,
            ),
            detail:
                p['reason']?.toString() ??
                (score != null ? l10n.runSkillScore(score) : null),
            createdAt: e.createdAt,
          ),
        );
        break;
      case 'tool.requested':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid = p['tool_call_id']?.toString() ?? e.eventId;
        final name = p['tool_name']?.toString() ?? toolTitles[tid] ?? 'tool';
        if (!toolTitles.containsKey(tid)) toolOrder.add(tid);
        toolTitles[tid] = name;
        toolStatus[tid] = ProcessStepStatus.pending;
        toolAt[tid] = e.createdAt;
        final risk = (p['risk'] ?? p['risk_level'])?.toString();
        if (risk != null) toolRisk[tid] = risk;
        final preview = p['preview'];
        if (preview != null) {
          toolDetail[tid] = preview is Map
              ? (preview['command'] ?? preview['path'] ?? preview).toString()
              : preview.toString();
          final pretty = _formatJsonPretty(preview);
          if (pretty != null) toolArgs[tid] = pretty;
        }
        break;
      case 'tool.args_delta':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid = p['tool_call_id']?.toString();
        if (tid == null || tid.isEmpty) break;
        if (!toolTitles.containsKey(tid)) {
          toolOrder.add(tid);
          toolTitles[tid] = p['tool_name']?.toString() ?? 'tool';
          toolStatus[tid] = ProcessStepStatus.pending;
          toolAt[tid] = e.createdAt;
        }
        final accumulated = state.toolArgs[tid];
        if (accumulated != null && accumulated.isNotEmpty) {
          toolArgs[tid] = accumulated;
        }
        break;
      case 'tool.started':
        if (e.payload is! Map) break;
        final tid =
            (e.payload as Map)['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid != null) {
          toolStatus[tid] = ProcessStepStatus.running;
          toolStartedAt[tid] = e.createdAt;
        }
        break;
      case 'tool.progress':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid =
            p['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid == null) break;
        toolStatus[tid] = ProcessStepStatus.running;
        final pct = p['progress'];
        if (pct is num) {
          toolProgress[tid] = pct.toDouble().clamp(0.0, 1.0);
        }
        final msg = p['message']?.toString() ?? p['stdout']?.toString();
        if (msg != null && msg.isNotEmpty) {
          toolProgressMsg[tid] = msg;
        }
        break;
      case 'tool.completed':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid =
            p['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid == null) break;
        toolStatus[tid] = ProcessStepStatus.done;
        final explicitDur = p['duration_ms'];
        if (explicitDur is num) {
          toolDuration[tid] = explicitDur.toInt();
        } else if (toolStartedAt[tid] != null) {
          toolDuration[tid] = e.createdAt - toolStartedAt[tid]!;
        }
        final result = p['result'];
        final presentation = ToolPresentation.forName(toolTitles[tid]);
        final imgs = presentation == ToolPresentation.standard
            ? const <ToolImageItem>[]
            : imagesFromToolResult(result);
        if (imgs.isNotEmpty) {
          toolImages[tid] = List.unmodifiable(imgs);
          toolImage[tid] = imgs.first.path;
          if (presentation == ToolPresentation.screenCapture) {
            toolDetail[tid] = result is Map && result['bytes'] != null
                ? 'PNG · ${result['bytes']} bytes'
                : 'PNG';
          } else {
            final primaryMeta = imgs.first.sizeLabel;
            toolDetail[tid] = imgs.length > 1
                ? l10n.runImagesCreated(
                    imgs.length,
                    primaryMeta.isNotEmpty ? ' · $primaryMeta' : '',
                  )
                : (primaryMeta.isNotEmpty ? primaryMeta : 'PNG');
          }
          toolResult[tid] = toolDetail[tid]!;
        } else if (presentation == ToolPresentation.imageGeneration) {
          toolStatus[tid] = ProcessStepStatus.failed;
          toolDetail[tid] = result is Map && result['error'] != null
              ? result['error'].toString()
              : l10n.runNoImagePreview;
          toolResult[tid] = toolDetail[tid]!;
        } else if (result is Map && result['unsupported'] == true) {
          toolDetail[tid] = result['error']?.toString() ?? l10n.runUnsupported;
          toolResult[tid] = toolDetail[tid]!;
        } else if (result != null) {
          final s = result.toString();
          toolDetail[tid] = s.length > 200 ? '${s.substring(0, 200)}…' : s;
          toolResult[tid] = _formatJsonPretty(result) ?? toolDetail[tid]!;
        }
        break;
      case 'tool.failed':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid =
            p['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid == null) break;
        toolStatus[tid] = ProcessStepStatus.failed;
        if (toolStartedAt[tid] != null) {
          toolDuration[tid] = e.createdAt - toolStartedAt[tid]!;
        }
        toolDetail[tid] =
            p['result']?.toString() ??
            p['error']?.toString() ??
            l10n.runExecutionFailed;
        toolResult[tid] = toolDetail[tid]!;
        break;
      case 'tool.denied':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final tid =
            p['tool_call_id']?.toString() ??
            (toolOrder.isEmpty ? null : toolOrder.last);
        if (tid == null) break;
        toolStatus[tid] = ProcessStepStatus.denied;
        toolDetail[tid] = p['reason']?.toString() ?? l10n.runDenied;
        toolResult[tid] = toolDetail[tid]!;
        break;
      case 'approval.requested':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final approvalId = p['approval_id']?.toString();
        if (approvalId == null) break;
        final details = p['details'];
        final cmd = details is Map
            ? (details['command'] ?? details['path'] ?? '').toString()
            : '';
        approvalSteps.removeWhere((s) => s.approvalId == approvalId);
        approvalSteps.add(
          ProcessStep(
            id: 'appr_$approvalId',
            kind: ProcessStepKind.approval,
            status: ProcessStepStatus.waiting,
            title: l10n.runWaitingApproval,
            detail: p['summary']?.toString(),
            createdAt: e.createdAt,
            approvalId: approvalId,
            approvalSummary: p['summary']?.toString(),
            approvalCommand: cmd,
            riskLevel: p['risk']?.toString(),
            isRemote: e.scope == 'remote',
          ),
        );
        break;
      case 'approval.resolved':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final decision = p['decision']?.toString() ?? 'approved';
        final approvalId = p['approval_id']?.toString() ?? '';
        var found = false;
        for (var i = 0; i < approvalSteps.length; i++) {
          if (approvalSteps[i].approvalId == approvalId) {
            found = true;
            approvalSteps[i] = ProcessStep(
              id: approvalSteps[i].id,
              kind: ProcessStepKind.approval,
              status: decision == 'approved'
                  ? ProcessStepStatus.done
                  : ProcessStepStatus.denied,
              title: decision == 'approved' ? l10n.runApproved : l10n.runDenied,
              detail: approvalSteps[i].detail,
              createdAt: e.createdAt,
              approvalId: approvalId,
              approvalSummary: approvalSteps[i].approvalSummary,
              approvalCommand: approvalSteps[i].approvalCommand,
              riskLevel: approvalSteps[i].riskLevel,
              isRemote: approvalSteps[i].isRemote,
            );
          }
        }
        if (!found) {
          approvalSteps.add(
            ProcessStep(
              id: 'appr_res_$approvalId',
              kind: ProcessStepKind.approval,
              status: decision == 'approved'
                  ? ProcessStepStatus.done
                  : ProcessStepStatus.denied,
              title: decision == 'approved' ? l10n.runApproved : l10n.runDenied,
              createdAt: e.createdAt,
              approvalId: approvalId,
            ),
          );
        }
        break;
      case 'approval.expired':
        if (e.payload is! Map) break;
        final p = e.payload as Map;
        final approvalId = p['approval_id']?.toString() ?? '';
        var found = false;
        for (var i = 0; i < approvalSteps.length; i++) {
          if (approvalSteps[i].approvalId == approvalId) {
            found = true;
            approvalSteps[i] = ProcessStep(
              id: approvalSteps[i].id,
              kind: ProcessStepKind.approval,
              status: ProcessStepStatus.expired,
              title: l10n.runExpired,
              detail: approvalSteps[i].detail,
              createdAt: e.createdAt,
              approvalId: approvalId,
              approvalSummary: approvalSteps[i].approvalSummary,
              approvalCommand: approvalSteps[i].approvalCommand,
              riskLevel: approvalSteps[i].riskLevel,
            );
          }
        }
        if (!found) {
          approvalSteps.add(
            ProcessStep(
              id: 'appr_exp_$approvalId',
              kind: ProcessStepKind.approval,
              status: ProcessStepStatus.expired,
              title: l10n.runExpired,
              createdAt: e.createdAt,
              approvalId: approvalId,
            ),
          );
        }
        break;
    }
  }

  List<TimelineItem> render(RunTimelineState state) {
    final isActive = active;
    final startedAt = this.startedAt;
    final cancelledAt = this.cancelledAt;
    final failError = this.failError;
    final completedAt = this.completedAt;
    final isPausedNow =
        isActive &&
        !hasTerminal &&
        (state.runStatus == null
            ? pausedAt != null
            : state.runStatus == 'paused');
    final isRunning =
        isActive && !hasTerminal && !state.isTerminal && !isPausedNow;
    final hasPendingApproval = isActive && state.pendingApprovals.isNotEmpty;

    // The timeline already orders messages by the server's page and event order.
    final turnMsgs = messageOrder.map((id) => messages[id]!);

    final users = turnMsgs.where((m) => m.role == 'user').toList();
    final assistants = turnMsgs.where((m) => m.role == 'assistant').toList();

    final processSteps = <ProcessStep>[
      ...skillSteps,
      for (final tid in toolOrder)
        ProcessStep(
          id: tid,
          kind: ProcessStepKind.tool,
          status: toolStatus[tid] ?? ProcessStepStatus.pending,
          title: '${l10n.runTool} · ${toolTitles[tid] ?? tid}',
          toolName: toolTitles[tid],
          detail: toolDetail[tid],
          createdAt: toolAt[tid] ?? 0,
          riskLevel: toolRisk[tid],
          argsJson: toolArgs[tid],
          resultPreview: toolResult[tid],
          durationMs: toolDuration[tid],
          progress: toolProgress[tid],
          progressMessage: toolProgressMsg[tid],
          plannedImageLayout: imageLayouts[tid],
          imagePath: toolImage[tid],
          images: toolImages[tid] ?? const [],
        ),
      // A thread-list update can move the controls before an earlier
      // approval's resolution arrives. Never freeze the old pending state.
      for (final step in approvalSteps)
        if (step.status == ProcessStepStatus.waiting &&
            !state.pendingApprovals.containsKey(step.approvalId))
          ProcessStep(
            id: step.id,
            kind: step.kind,
            status: ProcessStepStatus.done,
            title: l10n.runApprovalHandled,
            detail: step.detail,
            createdAt: step.createdAt,
            approvalId: step.approvalId,
            approvalSummary: step.approvalSummary,
            approvalCommand: step.approvalCommand,
            riskLevel: step.riskLevel,
            isRemote: step.isRemote,
          )
        else
          step,
    ];

    // Resolve message text: prefer reducer map, fall back to scanning this turn's events.
    String textFor(String id) {
      final fromState = state.messages[id];
      if (fromState != null) return fromState;
      if (turnEvents is RunEventPrefix) return '';
      final buf = StringBuffer();
      for (final e in turnEvents) {
        if (e.type != 'message.delta' && e.type != 'message.started') continue;
        if (e.payload is! Map) continue;
        final p = Map<String, dynamic>.from(e.payload as Map);
        if (p['message_id']?.toString() != id) continue;
        final d = p['delta']?.toString() ?? '';
        if (d.isNotEmpty) buf.write(d);
      }
      return buf.toString();
    }

    final items = <TimelineItem>[];

    // 1) Users
    TimelineUserMessage? retryMessage;
    for (final m in users) {
      final rawText = textFor(m.id);
      if (rawText.trimLeft().isEmpty && m.attachments.isEmpty) continue;
      final message = TimelineUserMessage(
        messageId: m.id,
        runId: m == users.first ? turnEvents.first.runId : null,
        text: rawText,
        createdAt: m.firstAt,
        scope: m.scope,
        attachments: m.attachments,
        directImage: directImage,
        privacyMode: privacyMode,
        skillSelection: skillSelection,
      );
      items.add(message);
      retryMessage = message;
    }

    // 2) Started — copy「已开始」; [live] only drives icon pulse while turn runs.
    if (startedAt != null) {
      items.add(TimelineMetaStarted(createdAt: startedAt, live: isRunning));
    }

    // 2.5) Security / Policy alerts & lightweight Step pills
    items.addAll(securityAlerts);
    items.addAll(stepPills);

    // 3) Process — only real skill / tool / approval steps from events
    if (processSteps.isNotEmpty) {
      final turnKey = turnEvents.first.runId ?? turnEvents.first.eventId;
      items.add(
        TimelineProcess(
          steps: List.unmodifiable(processSteps),
          isRunning: isRunning || hasPendingApproval,
          forceExpand: hasPendingApproval || isRunning,
          turnKey: turnKey,
        ),
      );
    }

    // 4) Reasoning — only from real reasoning.* events
    String reasoningTextFor(String id) {
      final fromState = state.reasoning[id];
      if (turnEvents is RunEventPrefix) return fromState ?? '';
      if (fromState != null && fromState.trimLeft().isNotEmpty) {
        return fromState;
      }
      final buf = StringBuffer();
      for (final e in turnEvents) {
        if (e.type != 'reasoning.message.delta' || e.payload is! Map) continue;
        final p = Map<String, dynamic>.from(e.payload as Map);
        if (p['message_id']?.toString() != id) continue;
        final d = p['delta']?.toString() ?? '';
        if (d.isNotEmpty) buf.write(d);
      }
      return buf.toString();
    }

    for (final rid in reasoningIds) {
      final text = reasoningTextFor(rid);
      final rEnd = reasoningEndAt[rid];
      final done = rEnd != null;
      final encrypted = reasoningEncrypted[rid] == true;
      // Show while streaming even if first chunks are empty after started.
      if (text.trimLeft().isEmpty && done && !encrypted) continue;
      if (text.trimLeft().isEmpty && !isRunning && !encrypted) continue;
      final rStart = reasoningFirstAt[rid];
      final rDur = (rStart != null && rEnd != null && rEnd >= rStart)
          ? rEnd - rStart
          : null;
      items.add(
        TimelineReasoning(
          messageId: rid,
          text: text.isEmpty ? (encrypted ? '' : '…') : text,
          createdAt: rStart ?? startedAt ?? 0,
          streaming: !done && isRunning,
          durationMs: rDur,
          hasEncrypted: encrypted,
        ),
      );
    }

    // 5) Assistants — skip empty shells (no content yet)
    for (final m in assistants) {
      final streaming = !m.completed && isRunning;
      final text = _assistantDisplayText(textFor(m.id), streaming: streaming);
      if (text.trimLeft().isEmpty) continue;
      items.add(
        TimelineAssistantMessage(
          messageId: m.id,
          text: text,
          createdAt: m.firstAt,
          streaming: streaming,
        ),
      );
    }

    // 5.5) Controlled A2UI surfaces, State Deltas, Recoverable Errors & Model Changes
    items.addAll(genUiCards);
    items.addAll(surfaces.values);
    items.addAll(stateDeltas);
    items.addAll(recoverableErrors);
    items.addAll(modelChanges);

    // 6) Paused / Terminal for THIS turn only
    if (isPausedNow) {
      items.add(TimelineRunPaused(createdAt: pausedAt ?? startedAt ?? 0));
    } else if (cancelledAt != null) {
      items.add(
        TimelineMetaCancelled(
          createdAt: cancelledAt,
          retryMessage: retryMessage,
          interruptedReply: interruptedReply,
        ),
      );
    } else if (failError != null && completedAt != null) {
      items.add(
        TimelineMetaFailed(
          retryMessage: retryMessage,
          createdAt: completedAt,
          error: failError,
          code: failCode,
          recoverable: failRecoverable,
        ),
      );
    } else if (hasTerminal && completedAt != null && failError == null) {
      final dur =
          durationMs ?? (startedAt != null ? completedAt - startedAt : null);
      items.add(
        TimelineMetaCompleted(
          retryMessage: retryMessage,
          createdAt: completedAt,
          durationMs: dur,
          toolCount: toolOrder.length,
        ),
      );
    }

    return List.unmodifiable(items);
  }
}
