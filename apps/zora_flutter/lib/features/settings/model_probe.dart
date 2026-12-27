part of 'settings_providers.dart';

/// Probe and parameter metadata belong to the current form, never the catalog.
/// API keys only pass through the dispatch call.
final class ModelProbeState {
  const ModelProbeState({
    this.isTesting = false,
    this.probeId,
    this.capability,
    this.parameters = const ModelParameters.empty(),
    this.parameterNotice,
    this.testMessage,
    this.saveError,
    this.saving = false,
    this.saved = false,
  });

  final bool isTesting;
  final bool saving;
  final bool saved;
  final String? probeId;
  final Map<String, dynamic>? capability;
  final ModelParameters parameters;
  final String? parameterNotice;
  final String? testMessage;
  final String? saveError;

  bool get testPassed => probeId != null;
  bool get canSaveModel =>
      testPassed && !isTesting && !saving && parameters.isValid;

  ModelProbeState _with({
    ModelParameters? parameters,
    bool? saving,
    String? saveError,
  }) => ModelProbeState(
    isTesting: isTesting,
    saving: saving ?? this.saving,
    probeId: probeId,
    capability: capability,
    parameters: parameters ?? this.parameters,
    parameterNotice: parameterNotice,
    testMessage: testMessage,
    saveError: saveError,
  );
}

/// A probe is valid only for the form revision and socket that requested it.
/// Closing the form retires its IDs. The Runtime validates the probe on save.
@riverpod
class ModelProbe extends _$ModelProbe {
  static const _uuid = Uuid();
  String? _testId;
  String? _saveId;
  Timer? _timeout;

  @override
  ModelProbeState build() {
    _listen(
      ref,
      onEvent: _receive,
      onConnection: (_, _) {
        _cancel();
        state = const ModelProbeState();
      },
    );
    ref.onDispose(_cancel);
    return const ModelProbeState();
  }

  void _cancel() {
    _timeout?.cancel();
    _testId = null;
    _saveId = null;
  }

  void _startTimeout() {
    _timeout?.cancel();
    _timeout = Timer(const Duration(minutes: 2), () {
      _cancel();
      state = ModelProbeState(
        parameters: state.parameters,
        testMessage: ref.read(appStringsProvider).settingsModelTimeout,
      );
    });
  }

  void _receive(ZoraEvent event, Map payload) {
    final id = payload['command_id'];
    if (id == null) return;
    if (id == _saveId) {
      if (event.type == 'model.list_response') {
        _cancel();
        state = const ModelProbeState(saved: true);
      } else if (event.type == 'model.add_response' || event.type == 'error') {
        _cancel();
        final error = payload['error'];
        final code = error is Map ? error['code'] : null;
        if (const {
          'PROBE_REQUIRED',
          'PROBE_EXPIRED',
          'PROBE_MISMATCH',
          'PROBE_FAILED',
        }.contains(code)) {
          state = ModelProbeState(
            parameters: state.parameters,
            testMessage: ref.read(appStringsProvider).settingsProbeExpired,
          );
        } else {
          state = state._with(
            saving: false,
            saveError: _errorMessage(
              payload,
              ref.read(appStringsProvider).settingsModelSaveFailed,
            ),
          );
        }
      }
      return;
    }
    if (id != _testId ||
        (event.type != 'model.test_response' && event.type != 'error')) {
      return;
    }
    _cancel();
    final probe = payload['probe_id'];
    if (payload['ok'] != true || probe is! String || probe.isEmpty) {
      state = ModelProbeState(
        parameters: state.parameters,
        testMessage: _errorMessage(
          payload,
          ref.read(appStringsProvider).settingsProbeFailed,
        ),
      );
      return;
    }
    final cap = payload['capability'];
    final capability = cap is Map ? freezeRow(cap) : null;
    final parameters = ModelParameters.fromMetadata(
      capability ?? const {},
      draft: state.parameters.values,
    );
    final checks = payload['checks'];
    final disable = checks is Map ? checks['disable_thinking'] : null;
    final notice = disable is Map
        ? switch (disable['detail']) {
            'reasoning_still_observed' =>
              ref.read(appStringsProvider).settingsProbeThinkingIgnored,
            'inconclusive_baseline' =>
              ref.read(appStringsProvider).settingsProbeNoReasoning,
            'verified' =>
              ref.read(appStringsProvider).settingsProbeThinkingVerified,
            _ =>
              parameters.fields.containsKey('thinking')
                  ? ref.read(appStringsProvider).settingsProbeThinkingUnknown
                  : null,
          }
        : null;
    final ms = payload['latency_ms'];
    state = ModelProbeState(
      probeId: probe,
      capability: capability,
      parameters: parameters,
      parameterNotice: notice,
      testMessage:
          '${ref.read(appStringsProvider).settingsProbePassed}${ms != null ? ' · ${ms}ms' : ''}',
    );
  }

  /// Editing connection details invalidates even an in-flight result.
  void invalidateProbe({Map? editing, bool keepParameters = false}) {
    _cancel();
    state = ModelProbeState(
      parameters: keepParameters
          ? state.parameters
          : ModelParameters.fromMetadata(editing ?? const {}),
      parameterNotice: keepParameters ? state.parameterNotice : null,
    );
  }

  void setModelParameter(String key, Object value) {
    state = state._with(parameters: state.parameters.change(key, value));
  }

  /// Starts one fresh probe. The response must carry this request's ID.
  void testModel({
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String purpose = 'chat',
    bool generateSample = false,
    String? existingId,
  }) {
    if (state.isTesting || state.saving) return;
    final repository = ref.read(settingsRepositoryProvider);
    if (!repository.isConnected) {
      state = ModelProbeState(
        parameters: state.parameters,
        testMessage: ref.read(appStringsProvider).settingsConnectNode,
      );
      return;
    }
    _testId = _uuid.v4();
    _startTimeout();
    state = ModelProbeState(
      isTesting: true,
      parameters: state.parameters,
      testMessage: ref.read(appStringsProvider).settingsProbeRunning,
    );
    repository.testModel(
      commandId: _testId,
      name: name,
      endpoint: endpoint,
      apiKey: apiKey,
      modelId: modelId,
      provider: provider,
      purpose: purpose,
      generateSample: generateSample,
      existingId: existingId,
    );
  }

  /// Sends one validated add or update. A list receipt confirms persistence.
  bool saveModel({
    String? id,
    required String name,
    required String endpoint,
    required String apiKey,
    required String modelId,
    String? provider,
    String purpose = 'chat',
  }) {
    final probe = state.probeId;
    if (probe == null || !state.canSaveModel) return false;
    final repository = ref.read(settingsRepositoryProvider);
    if (!repository.isConnected) {
      state = ModelProbeState(
        parameters: state.parameters,
        testMessage: ref.read(appStringsProvider).settingsConnectNode,
      );
      return false;
    }
    final capability = state.capability == null
        ? null
        : ({
            ...?state.capability,
            if (state.parameters.fields.isNotEmpty)
              'parameters': state.parameters.values,
          }..remove('parameter_schema'));
    _saveId = _uuid.v4();
    _startTimeout();
    state = state._with(saving: true);
    if (id == null) {
      repository.addModel(
        commandId: _saveId,
        name: name,
        endpoint: endpoint,
        apiKey: apiKey,
        modelId: modelId,
        probeId: probe,
        provider: provider,
        purpose: purpose,
        capability: capability,
      );
    } else {
      repository.updateModel(
        commandId: _saveId,
        id: id,
        name: name,
        endpoint: endpoint,
        apiKey: apiKey,
        modelId: modelId,
        probeId: probe,
        provider: provider,
        purpose: purpose,
        capability: capability,
      );
    }
    return true;
  }
}
