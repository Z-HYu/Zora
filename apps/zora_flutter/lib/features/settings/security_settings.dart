part of 'settings_providers.dart';

/// Confirmed security policy plus independent status/write and export flags.
/// Exported audit contents are never part of a provider snapshot.
final class SecurityState {
  const SecurityState({
    this.killEngaged = false,
    this.denylist = const [],
    this.allowlist,
    this.loading = false,
    this.exporting = false,
    this.error,
  });
  final bool killEngaged;
  final List<String> denylist;
  final List<String>? allowlist;
  final bool loading;
  final bool exporting;
  final String? error;

  SecurityState _pending({bool? loading, bool? exporting, String? error}) =>
      SecurityState(
        killEngaged: killEngaged,
        denylist: denylist,
        allowlist: allowlist,
        loading: loading ?? this.loading,
        exporting: exporting ?? this.exporting,
        error: error,
      );
}

/// Tracks confirmed security state across routes. Writes and audit exports
/// always require a user action and are never resent after disconnection.
@Riverpod(keepAlive: true)
class SecuritySettings extends _$SecuritySettings {
  Completer<Map<String, dynamic>?>? _audit;
  String? _lastEvent;
  String? _lastExport;
  Timer? _statusTimeout;
  Timer? _exportTimeout;

  @override
  SecurityState build() {
    var previous = ref.watch(agentTransportProvider).runScope;
    _listen(
      ref,
      onEvent: _receive,
      onConnection: (connected, scope) {
        final changed = previous != scope;
        previous = scope;
        if (changed || !connected) {
          _finish();
          state = changed
              ? const SecurityState()
              : state._pending(
                  loading: false,
                  exporting: false,
                  error: (state.loading || state.exporting)
                      ? ref.read(appStringsProvider).securityDisconnect
                      : null,
                );
        }
      },
    );
    ref.onDispose(_finish);
    return const SecurityState();
  }

  void _finish() {
    _statusTimeout?.cancel();
    _exportTimeout?.cancel();
    _lastEvent = null;
    _lastExport = null;
    _audit?.complete(null);
    _audit = null;
  }

  void _receive(ZoraEvent event, Map payload) {
    final type = event.type;
    if (type == 'error') {
      final command = payload['command_type'];
      if (command == 'audit.export' && state.exporting) {
        _endExport(
          null,
          _errorMessage(
            payload,
            ref.read(appStringsProvider).securityExportError,
          ),
        );
      } else if (state.loading &&
          const {
            'security.status',
            'security.kill',
            'security.resume',
          }.contains(command)) {
        _statusTimeout?.cancel();
        state = state._pending(
          loading: false,
          error: _errorMessage(
            payload,
            ref.read(appStringsProvider).securityOperationError,
          ),
        );
      }
      return;
    }
    if (type == 'audit.export_response') {
      if (_audit != null && event.eventId != _lastExport) {
        _lastExport = event.eventId;
        _endExport(freezeRow(payload), null);
      }
      return;
    }
    if (type == 'security.error') {
      _finish();
      state = state._pending(
        loading: false,
        exporting: false,
        error: _errorMessage(
          payload,
          ref.read(appStringsProvider).securityOperationError,
        ),
      );
      return;
    }
    if (!const {
          'security.status_response',
          'security.kill_changed',
          'security.policy_response',
        }.contains(type) ||
        _lastEvent == event.eventId) {
      return;
    }
    _lastEvent = event.eventId;
    _statusTimeout?.cancel();
    final kill = payload['kill'];
    final engaged = kill is Map ? kill['engaged'] : payload['engaged'];
    final policy = payload['policy'] is Map
        ? payload['policy'] as Map
        : payload;
    List<String>? strings(Object? value) => value is List
        ? List.unmodifiable(value.map((e) => e.toString()))
        : null;
    state = SecurityState(
      killEngaged: engaged is bool ? engaged : state.killEngaged,
      denylist: strings(policy['denylist']) ?? state.denylist,
      allowlist: policy.containsKey('allowlist')
          ? strings(policy['allowlist'])
          : state.allowlist,
      exporting: state.exporting,
    );
  }

  /// Read current policy on opening the panel or explicitly reconnecting.
  void fetchSecurityStatus() => _request(null);

  /// The switch changes only after the Runtime reports its new value.
  void setKillSwitch(bool engaged) => _request(engaged);

  void _request(bool? engaged) {
    if (state.loading) return;
    final repository = ref.read(settingsRepositoryProvider);
    if (!repository.isConnected) {
      state = state._pending(
        error: ref.read(appStringsProvider).settingsConnectNode,
      );
      return;
    }
    _statusTimeout = Timer(const Duration(seconds: 30), () {
      state = state._pending(
        loading: false,
        error: ref.read(appStringsProvider).securityStatusMissing,
      );
    });
    state = state._pending(loading: true);
    if (engaged == null) {
      repository.fetchSecurityStatus();
    } else {
      repository.setKillSwitch(engaged);
    }
  }

  /// Only the initiating page receives the result. A second request, server
  /// denial, timeout, disposal or disconnect completes with null.
  Future<Map<String, dynamic>?> requestAuditExport() async {
    if (_audit != null) return null;
    final repository = ref.read(settingsRepositoryProvider);
    if (!repository.isConnected) {
      state = state._pending(
        error: ref.read(appStringsProvider).settingsConnectNode,
      );
      return null;
    }
    final result = _audit = Completer<Map<String, dynamic>?>();
    _exportTimeout = Timer(
      const Duration(seconds: 30),
      () =>
          _endExport(null, ref.read(appStringsProvider).securityExportTimeout),
    );
    state = state._pending(exporting: true);
    repository.exportAudit();
    return result.future;
  }

  void _endExport(Map<String, dynamic>? payload, String? message) {
    _exportTimeout?.cancel();
    _audit?.complete(payload);
    _audit = null;
    state = state._pending(exporting: false, error: message);
  }
}
