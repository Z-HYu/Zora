/// Typed read views over frozen workspace rows. They share the existing
/// storage with the compatibility bridge and cannot mutate it.
library;

import '../../../agent_client/run_operation.dart';

String? _id(Object? value) =>
    value is String && value.isNotEmpty ? value : null;
int? _sequence(Object? value) => value is int && value >= 0 ? value : null;

/// Current execution and durable revision of one conversation. Display labels
/// may also describe a local draft, which never owns execution controls.
extension type const RunSummary(Map<String, dynamic>? _row) {
  String? get title => _row?['title']?.toString();
  String? get activeRunId => _id(_row?['active_run_id']);
  String? get latestRunId => _id(_row?['latest_run_id']);
  int? get runSeq => _sequence(_row?['latest_run_seq']);
  int? get eventSeq => _sequence(_row?['latest_event_seq']);
  String? get modelId => _id(_row?['model_id']);
  String? get label => _id(_row?['status']);
  RunStatus get status => RunStatus.parse(label);

  /// Compare only revisions that both sides can establish.
  bool isNewerThan(RunSummary other) {
    final previous = runSeq;
    final next = other.runSeq;
    if (previous == null || next == null) return false;
    if (previous != next) return previous > next;
    final sequence = eventSeq;
    final incoming = other.eventSeq;
    return sequence != null && incoming != null && sequence > incoming;
  }
}

/// The original target of an approval, independent of the selected thread.
extension type const ApprovalSummary(Map<String, dynamic>? _row) {
  String? get id => _id(_row?['id']);
  String? get threadId => _id(_row?['thread_id']);
  String? get runId => _id(_row?['run_id']);
  String? get toolCallId => _id(_row?['tool_call_id']);
  String? get summary => _row?['summary']?.toString();
  Object? get details => _row?['details'];
}

/// Model identifiers and flags shared by draft selection and the picker.
/// SQLite-backed catalogs use 0/1 while JSON endpoints can return a boolean.
extension type const ModelConfig(Map<String, dynamic> _row) {
  String? get id => _id(_row['id']);
  String get purpose => _row['purpose']?.toString() ?? 'chat';
  bool get isActive => _row['isActive'] == 1 || _row['isActive'] == true;
  String? get label {
    for (final key in const ['modelId', 'model_id', 'name']) {
      final text = _row[key]?.toString().trim();
      if (text != null && text.isNotEmpty) return text;
    }
    return null;
  }
}
