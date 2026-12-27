/// Client-side transport boundary for the Agent Runtime.
library;

import 'models.dart';

/// WebSocket lifecycle only. An open socket does not imply authorization
/// or replay completion.
enum ConnectionPhase {
  /// No socket is open. The next connection requires an explicit request.
  disconnected,

  /// A new endpoint or explicit connection attempt is awaiting a handshake.
  connecting,

  /// The current endpoint completed the WebSocket handshake.
  connected,
}

/// Atomic snapshot of the selected Runtime URL and its WebSocket phase.
typedef AgentConnection = ({String url, ConnectionPhase phase});

/// Authentication capabilities borrowed from the application transport.
///
/// The device repository owns persistence. Tokens and key material must never
/// enter published UI state. All sends require a live socket and can fail or
/// be rejected. Never repeat a pairing or revocation on reconnection.
abstract interface class DeviceTransport {
  /// True while credentials are installed, including across disconnects.
  bool get isPaired;

  /// Opaque socket generation and identity for discarding stale async work.
  Object get connectionOrigin;

  /// Selects [clientId] locally and retires credentials of a different actor.
  void setActor(String clientId);

  /// Restores credentials or applies a confirmation from [pairedOn].
  /// Returns false for a stale origin. Replacing an authenticated identity
  /// retires the old socket except when that socket just confirmed the change.
  bool setPairing({
    required String clientId,
    required String token,
    required String deviceId,
    Object? pairedOn,
    List<int>? signingSeed,
    List<int>? ecdhSeed,
    List<int>? nodeEcdhPublicKey,
  });

  /// Forgets this identity and closes its authenticated socket.
  void clearPairing({String? clientId});

  /// Requests the current node and clients through `device.list_response`.
  void fetchDevices();

  /// Requests a local-admin pairing offer through `device.pairing_started`.
  void startPairing();

  /// Submits a single code with public keys. True indicates dispatch only.
  /// Confirm via `device.paired` on the same originating socket.
  bool pairDevice({
    required String code,
    required String clientId,
    required String clientName,
    String? clientPublicKey,
    String? clientEcdhPublicKey,
  });

  /// Identifies this socket with installed credentials, if any.
  /// The Runtime confirms the outcome with `device.hello_ok`.
  void helloDevice();

  /// Asks the local Runtime to revoke [clientId], confirmed by `device.revoked`.
  void revokeDevice(String clientId);
}

/// Communication contract between Flutter and the Agent Runtime.
///
/// The production implementation uses WebSocket; tests may supply an
/// independent in-memory transport. This interface manages connections,
/// publishes decoded [ZoraEvent] envelopes, and dispatches requests.
///
/// ## Boundaries and lifecycle
///
/// Repositories adapt commands; the application reducer owns ordering,
/// deduplication, reconciliation, and presentation state. Model/tool execution,
/// approval enforcement, and authorization remain Runtime responsibilities.
/// The composition root restores identity, establishes one event consumer
/// before [connect], and calls [dispose] on application teardown. Widgets and
/// repositories borrow this transport and never dispose it. Explicit endpoint
/// changes replace the connection through the same transport.
///
/// ## Command semantics
///
/// Dispatch is distinct from Runtime acceptance, persistence, and completion.
/// Void command methods provide no receipt; a disconnected production client
/// can discard a request, and some failures are only logged. Observe [events]
/// and reconcile unknown outcomes. Never blindly retry side-effectful commands.
///
/// Run and thread mutations return a `Future<bool>` for local dispatch. True
/// means a write was submitted to the socket, false means it was not submitted.
/// Encoding or write errors can fail the future. Supply a fresh `commandId` for
/// each operation to match `command.ack`, `error`, or paired-device rejection
/// payloads on [events]. Omission lets the transport generate an ID. An ack
/// reports acceptance only. A missing ack or `COMMAND_OUTCOME_UNKNOWN` requires
/// reconciliation with Runtime state before another side effect.
abstract interface class AgentTransport implements DeviceTransport {
  /// Sets the display language (`zh` or `en`) on subsequent commands.
  /// This synchronous local update neither reconnects nor changes existing runs.
  void setLocale(String languageCode);

  /// Dispatches one local plugin gateway request with a caller-owned reply ID.
  /// Only open, start and cancel are supported on an unpaired loopback socket.
  /// True reports local submission only. Only a matching `plugin.reply` can
  /// confirm the operation. Never automatically retry an uncertain start.
  bool sendPluginCommand({
    required String commandId,
    required String type,
    required Map<String, dynamic> payload,
  });

  /// Broadcast stream of decoded Runtime events: lifecycle, messages, tools,
  /// approvals, replay, and management responses.
  ///
  /// Supports multiple listeners; it does not buffer pre-subscription events.
  /// Subscribe before [connect]. Live and historical events may interleave;
  /// [ZoraEvent.isReplay] marks replay, not completion. Arrival order is not a
  /// completeness guarantee, and duplicates are possible. A single application
  /// reducer must reconcile them. The stream persists through disconnects and
  /// closes on disposal. A command error is not a lifecycle event.
  Stream<ZoraEvent> get events;

  /// Current endpoint and phase, also available before the first handshake.
  AgentConnection get connection;

  /// Broadcast snapshots for endpoint changes, attempts, failures and opens.
  /// Subscribe once and read [connection] for initial state. The stream spans
  /// reconnects, closes on disposal and never initiates a connection.
  Stream<AgentConnection> get connectionChanges;

  /// Broadcast connection transitions: true when opened and false on failure,
  /// disconnect, or replacement. A new listener is not guaranteed an initial
  /// value; read [isConnected] for a snapshot. It survives reconnects and closes
  /// on disposal. A pairing change can repeat the current status so consumers
  /// can re-read [runScope]. Connected does not mean authenticated or replay
  /// complete.
  Stream<bool> get connectionStatus;

  /// Opaque, process-local identity of the current conversation dataset.
  ///
  /// Equality survives reconnects to the same endpoint with the same pairing.
  /// A change of endpoint, actor, or pairing invalidates cached run state.
  /// Observe [connectionStatus] and re-read this value on transitions. Never
  /// persist it or infer authorization from it.
  Object get runScope;

  /// Snapshot of whether the underlying communication channel is open.
  ///
  /// It does not guarantee the next write, identity acceptance or history sync.
  bool get isConnected;

  /// Presentation capability for local Skill management.
  ///
  /// Production enables this for unpaired desktop clients (macOS/Linux/Windows).
  /// This is not authorization; the Runtime enforces policy.
  bool get supportsSkillManagement;

  /// Sends one Skill request under [commandId] with a `skill.*` [type].
  /// Returns local dispatch status only. The Runtime checks permissions and
  /// answers on [events]. Never retry an unconfirmed mutation automatically.
  bool sendSkillCommand({
    required String commandId,
    required String type,
    required Map<String, dynamic> payload,
  });

  /// Selected Runtime endpoint including scheme and port, independent of
  /// whether a connection to that endpoint succeeded.
  String get serverUrl;

  /// Starts one connection attempt. Supplying [url] selects a normalized
  /// endpoint. Omitting it reuses [serverUrl]. An explicit call replaces any
  /// existing socket or pending handshake and invalidates its callbacks.
  ///
  /// Observe [connectionChanges] for the asynchronous outcome. A failed
  /// handshake or closed socket leaves the transport disconnected until the
  /// next call. No commands are resent. Calling after [dispose] throws
  /// [StateError] in the production implementation.
  void connect({String? url});

  /// Permanently invalidates callbacks, closes the socket and starts stream
  /// closure.
  ///
  /// The root owner calls this after disposing consumers. Repeated production
  /// disposal is safe; use after disposal is invalid. This void method does
  /// not await asynchronous closure.
  void dispose();

  /// Requests conversation summaries. The Runtime echoes [commandId] in
  /// `thread.list_response` so callers can reject outdated snapshots.
  void fetchThreads({String? commandId});

  /// Requests an empty [threadId] with an optional [title]. Match [commandId]
  /// to the reply and observe `thread.created` to confirm creation.
  Future<bool> createThread(
    String threadId, {
    String? title,
    String? commandId,
  });

  /// Requests [title] for [threadId]. Observe `thread.renamed` for the
  /// confirmed change and use [commandId] for operation correlation.
  Future<bool> renameThread(String threadId, String title, {String? commandId});

  /// Requests deletion of [threadId] and its runs under [commandId]. Wait for
  /// `thread.deleted` before treating the conversation as deleted.
  Future<bool> deleteThread(String threadId, {String? commandId});

  /// Requests the newest or preceding page in chronological order.
  /// [beforeId] is an exclusive cursor within [threadId]. Use a fresh
  /// [commandId] per page to match the response or error payload, including
  /// after a retry. Omit it to let the transport assign an identifier.
  void fetchThreadMessages(
    String threadId, {
    String? beforeId,
    String? commandId,
  });

  /// Requests execution summaries for a single thread.
  void fetchRuns(String threadId);

  /// Requests pending approvals; results arrive as `approval.list_response`.
  /// Missing response is not an empty list. Does not resolve any approval.
  /// Match [commandId] to the echoed payload to reject obsolete snapshots.
  void fetchPendingApprovals({String? commandId});

  /// Requests one inclusive V2 page. Live events may overlap replay.
  /// Correlate the final `events.replay_response` by [commandId] and
  /// preserve [throughSeq] across pages. Replay never executes tools.
  void replayRun(
    String runId, {
    required String commandId,
    required int fromSeq,
    int? throughSeq,
  });

  /// Requests cancellation of [runId] under [commandId]. Wait for a terminal
  /// lifecycle event before releasing the active execution slot.
  Future<bool> cancelRun(String runId, {String? commandId});

  /// Requests configured model metadata; results arrive as
  /// `model.list_response`. Does not activate or select a model. Missing
  /// response does not invalidate the last confirmed catalogue.
  void fetchModels();

  /// Refreshes security state after reconnect when its panel is visible.
  /// Await a `security.status_response` event before displaying a new policy.
  void fetchSecurityStatus();

  /// Requests a pause for the running [runId] under [commandId]. Wait for
  /// `run.paused` to confirm that inference or tool execution has stopped.
  Future<bool> pauseRun(String runId, {String? commandId});

  /// Requests resume of a paused [runId] under [commandId], potentially
  /// continuing inference and tool execution. Confirm via lifecycle events.
  Future<bool> resumeRun(String runId, {String? commandId});

  /// Requests configured endpoint [modelId] for [runId] under [commandId].
  /// Runtime validates it and emits `run.model_changed` on success.
  Future<bool> setRunModel(String runId, String modelId, {String? commandId});

  /// Submits a new execution in an existing or new thread.
  ///
  /// [prompt] supplies fallback text when [input] is omitted. [input] is an
  /// ordered list of protocol content parts and takes precedence when supplied.
  /// [runId] is a fresh UUID for this turn in [threadId]. [modelId]
  /// optionally selects a configured model endpoint. [commandId] identifies
  /// this operation in both the outer request and any signed remote envelope.
  ///
  /// [skillSelection] is local structured Skill metadata. Current paired-device
  /// dispatch does not forward it; remote selection cannot be assumed.
  /// [privacyMode] requests `local_only`, `allow_lan`, or `allow_cloud` (default)
  /// and does not bypass Runtime policy.
  ///
  /// True means local submission succeeded, false indicates submission was not
  /// possible (e.g. disconnected/missing pairing). Encoding, signing, or
  /// transport failures may throw or complete the Future with an error.
  /// Neither true nor Future completion confirms Runtime acceptance, creation,
  /// inference start, or task completion. Observe [events] for actual outcomes.
  /// An uncertain retry may execute tools twice; do not automatically resend.
  Future<bool> createRun(
    String prompt, {
    required String runId,
    required String threadId,
    String? commandId,
    List<Map<String, dynamic>>? input,
    String? modelId,
    Map<String, dynamic>? skillSelection,
    String privacyMode = 'allow_cloud',
  });

  /// Submits explicit [decision] (`approved` or `denied`) for [approvalId].
  /// The Runtime validates authorization and may continue tool execution.
  /// [runId] and [toolCallId] identify the pending request. [commandId]
  /// identifies this decision. Confirm via `approval.resolved` and lifecycle
  /// events. Do not reuse or blindly retransmit a decision.
  Future<bool> resolveApproval(
    String approvalId,
    String decision, {
    required String runId,
    required String toolCallId,
    String? commandId,
  });

  /// Requests that the Runtime host reveal its managed artifact at [path].
  /// The Runtime validates the path and may reject it. This visible host-side
  /// effect has no completion receipt; return does not prove a window opened.
  /// It is not a file read or transfer.
  void revealArtifact(String path);

  /// Dispatches `security.kill` when [engaged] is true, or `security.resume`
  /// when false. Optional [reason] is forwarded only when engaging the switch.
  ///
  /// The Runtime enforces local-admin authorization and emits
  /// `security.kill_changed` or `security.error`. Void return does not confirm
  /// enforcement; do not blindly retry an uncertain state change.
  void setKillSwitch(bool engaged, {String? reason});

  /// Dispatches `audit.export` with optional epoch-millisecond [since]/[until]
  /// bounds and entry [limit].
  ///
  /// The Runtime enforces local-admin authorization and emits
  /// `audit.export_response` or `security.error`. Void return does not confirm
  /// delivery.
  void exportAudit({int? since, int? until, int? limit});

  /// Dispatches `model.test` to probe a candidate endpoint or re-probe
  /// [existingId]. Supply a fresh [commandId] to match this form revision.
  ///
  /// Results arrive on `model.test_response` (`ok: true` with `probe_id` and
  /// capability metadata, or `ok: false` with error details). Void return does
  /// not confirm acceptance or completion; never log [apiKey].
  void testModel({
    String? commandId,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String purpose = 'chat',
    bool generateSample = false,
    String? existingId,
  });

  /// Dispatches `model.add` under [commandId], gated by [probeId].
  ///
  /// On success the Runtime emits `model.list_response` with `added_id`; on
  /// rejection it emits `model.add_response` with `ok: false`. Void return does
  /// not confirm persistence; never log [apiKey].
  void addModel({
    String? commandId,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    String purpose = 'chat',
    Map<String, dynamic>? capability,
  });

  /// Dispatches `model.update` under [commandId] for [id], gated by [probeId].
  ///
  /// On success the Runtime emits `model.list_response` with `updated_id`; on
  /// validation or probe failure it emits `model.add_response` with
  /// `ok: false`. Void return does not confirm persistence; never log [apiKey].
  void updateModel({
    String? commandId,
    required String id,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    required String probeId,
    String? provider,
    String purpose = 'chat',
    Map<String, dynamic>? capability,
  });

  /// Dispatches `model.activate` for endpoint [id].
  ///
  /// Observe `model.list_response` for confirmed active flags. Void return does
  /// not update confirmed state.
  void activateModel(String id);

  /// Dispatches `model.delete` for endpoint [id].
  ///
  /// Observe `model.list_response` for confirmed removal. Do not blindly repeat
  /// an uncertain destructive request.
  void deleteModel(String id);
}
