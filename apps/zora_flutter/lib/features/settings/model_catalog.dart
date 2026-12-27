part of 'settings_providers.dart';

/// One immutable snapshot for the composer, timeline and model settings.
/// A missing purpose denotes a chat endpoint on older Runtimes.
final class ModelCatalogState {
  ModelCatalogState({
    required this.scope,
    this.rows = const [],
    this.isLoading = false,
    this.error,
  }) : chatModels = List.unmodifiable(
         rows.where((row) => ModelConfig(row).purpose == 'chat'),
       ),
       imageModels = List.unmodifiable(
         rows.where((row) => ModelConfig(row).purpose == 'image_generation'),
       );

  final Object scope;
  final List<Map<String, dynamic>> rows;
  final List<Map<String, dynamic>> chatModels;
  final List<Map<String, dynamic>> imageModels;
  final bool isLoading;
  final String? error;

  /// A removed endpoint or an image endpoint cannot own a chat turn.
  String? resolveChat({String? draft, String? pinned}) {
    for (final id in [draft, pinned]) {
      if (id != null && chatModels.any((row) => ModelConfig(row).id == id)) {
        return id;
      }
    }
    for (final row in chatModels) {
      final model = ModelConfig(row);
      if (model.isActive && model.id != null) return model.id;
    }
    return null;
  }
}

/// Reduces the Runtime's complete model lists. Install before connecting.
/// The workspace coordinator alone requests a list on each connection.
@Riverpod(keepAlive: true)
class ModelCatalog extends _$ModelCatalog {
  bool _localeRefreshPending = false;

  @override
  ModelCatalogState build() {
    final transport = ref.watch(agentTransportProvider);
    _localeRefreshPending = false;
    ref.listen(appStringsProvider, (before, after) {
      if (before?.localeName == after.localeName) return;
      if (state.isLoading) {
        _localeRefreshPending = true;
      } else {
        refresh();
      }
    });
    _listen(
      ref,
      onEvent: _receive,
      onConnection: (connected, scope) {
        if (!connected || scope != state.scope) _localeRefreshPending = false;
        if (scope != state.scope || state.isLoading != connected) {
          state = ModelCatalogState(
            scope: scope,
            rows: scope == state.scope ? state.rows : const [],
            isLoading: connected,
          );
        }
      },
    );
    return ModelCatalogState(
      scope: transport.runScope,
      isLoading: transport.isConnected,
    );
  }

  void _receive(ZoraEvent event, Map payload) {
    // A list requested under the old locale can arrive after a switch. Reuse
    // the loading state and ask once for the latest language before rendering.
    if (_localeRefreshPending &&
        (event.type == 'model.list_response' ||
            (event.type == 'error' &&
                payload['command_type'] == 'model.list'))) {
      _localeRefreshPending = false;
      ref.read(settingsRepositoryProvider).fetchModels();
      return;
    }
    if (event.type == 'model.list_response') {
      final rows = payload['models'];
      if (rows is! List ||
          rows.any((row) => row is! Map || row['id'] is! String)) {
        _fail(ref.read(appStringsProvider).settingsModelCatalogError);
        return;
      }
      state = ModelCatalogState(
        scope: state.scope,
        rows: List.unmodifiable(
          rows.cast<Map>().map((raw) {
            // Never retain credentials, even if a faulty endpoint returns one.
            final row = Map<String, dynamic>.from(raw)
              ..remove('apiKey')
              ..remove('api_key');
            return freezeRow(row);
          }),
        ),
      );
    } else if (event.type == 'error' &&
        const {
          'model.list',
          'model.activate',
          'model.delete',
        }.contains(payload['command_type'])) {
      _fail(
        _errorMessage(
          payload,
          ref.read(appStringsProvider).settingsModelUpdateError,
        ),
      );
    }
  }

  void _fail(String message) {
    state = ModelCatalogState(
      scope: state.scope,
      rows: state.rows,
      error: message,
    );
  }

  /// Revalidates the catalog when the user opens model settings. A different
  /// device's edits are visible only on the next list request. Reuse any
  /// outstanding connection refresh and keep the last valid rows on screen.
  void refresh() {
    if (state.isLoading) return;
    final repository = ref.read(settingsRepositoryProvider);
    if (!repository.isConnected) return;
    state = ModelCatalogState(
      scope: state.scope,
      rows: state.rows,
      isLoading: true,
    );
    repository.fetchModels();
  }

  /// Activation is visible only after a Runtime snapshot confirms it.
  void activateModel(String id) => _mutate(id, true);

  /// A lost response must never cause an automatic second deletion.
  void deleteModel(String id) => _mutate(id, false);

  void _mutate(String id, bool activate) {
    final repository = ref.read(settingsRepositoryProvider);
    if (!repository.isConnected) {
      return _fail(ref.read(appStringsProvider).settingsConnectNode);
    }
    if (activate) {
      repository.activateModel(id);
    } else {
      repository.deleteModel(id);
    }
  }
}
