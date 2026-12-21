import 'dart:async';

import 'package:flutter/foundation.dart';

import 'web_host_repository.dart';

enum WebViewStatus { loading, active, suspended, evicted, failed }

class _Entry {
  _Entry(this.workspace);
  final WebWorkspace workspace;
  WebHostInstance? instance;
  int revision = 0;
  bool loaded = false;
  bool dirty = false;
  String checkpoint = '';
  Timer? idle;
  Object? error;
  Duration? loadTime;
  Future<bool>? saving;

  void release() {
    revision++;
    idle?.cancel();
    final old = instance;
    instance = null;
    old?.dispose();
    loaded = false;
    saving = null;
  }
}

/// One per window. The insertion order of [_entries] is the LRU order.
/// Selection changes synchronously, independent of pending native loads.
class WebViewManager extends ChangeNotifier {
  WebViewManager({
    this.repository = const WebHostRepository(),
    this.bridgeFactory,
    int? maxResident,
    Duration? idleTimeout,
    this.loadTimeout = const Duration(seconds: 15),
    this.saveTimeout = const Duration(seconds: 2),
  }) : maxResident = maxResident ?? (_mobile ? 2 : 3),
       idleTimeout = idleTimeout ?? Duration(minutes: _mobile ? 2 : 10) {
    if (this.maxResident < 1) throw ArgumentError.value(this.maxResident);
  }

  static bool get _mobile =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.android;

  final WebHostRepository repository;
  final WebBridgeFactory? bridgeFactory;
  final int maxResident;
  final Duration idleTimeout;
  final Duration loadTimeout;
  final Duration saveTimeout;
  final _entries = <String, _Entry>{};
  String? _selected;
  bool _disposed = false;
  bool _foreground = true;
  WebHostInstance? _spare;
  bool _warm = false;

  String? get selectedId => _selected;
  Timer? _spareExpiry;
  Object? _prewarmError;
  Object? get prewarmError => _prewarmError;
  bool get hasSpare => _warm;
  Iterable<String> get residentIds =>
      _entries.keys.where((id) => _entries[id]!.instance != null);
  WebHostInstance? instanceFor(String id) => _entries[id]?.instance;
  Duration? loadTimeFor(String id) => _entries[id]?.loadTime;
  Object? errorFor(String id) => _entries[id]?.error;

  WebViewStatus? statusOf(String id) {
    final entry = _entries[id];
    if (entry == null) return null;
    if (entry.error != null) return WebViewStatus.failed;
    if (entry.instance == null) return WebViewStatus.evicted;
    if (!entry.loaded) return WebViewStatus.loading;
    return _visible(entry) ? WebViewStatus.active : WebViewStatus.suspended;
  }

  bool _visible(_Entry e) =>
      _foreground && _selected == e.workspace.workspaceId;

  /// Opt in after the first frame, only when a web workspace is likely.
  /// A spare has never held workspace content. Never wait for it on open.
  Future<bool> prewarm() async {
    if (_disposed || !_foreground || _spare != null || residentIds.isNotEmpty) {
      return false;
    }
    WebHostInstance? spare;
    _prewarmError = null;
    try {
      spare = _spare = repository.create();
      await spare.load('', '').timeout(loadTimeout);
      if (_spare != spare) return false;
      spare.onTerminated = _dropSpare;
      _spareExpiry = Timer(idleTimeout, _dropSpare);
      return _warm = true;
    } catch (error) {
      if (_spare == spare) {
        _prewarmError = error;
        _dropSpare();
      }
      return false;
    }
  }

  void _dropSpare() {
    _spareExpiry?.cancel();
    _spare?.dispose();
    _spare = null;
    _warm = false;
  }

  void open(WebWorkspace workspace) {
    _checkAlive();
    final id = workspace.workspaceId;
    if (id.isEmpty) throw ArgumentError('Empty workspace ID');
    final entry = _entries.putIfAbsent(id, () => _Entry(workspace));
    if (entry.workspace != workspace) {
      throw StateError('Close the old workspace before rebinding its ID');
    }
    activate(id);
  }

  void activate(String id) {
    _checkAlive();
    final entry = _entries[id];
    if (entry == null) throw StateError('Unknown workspace: $id');
    if (id == _selected && entry.instance != null) return;
    final previous = _entries[_selected];
    _selected = id;
    if (previous != null && previous != entry) _hide(previous);
    _entries.remove(id);
    _entries[id] = entry;
    entry.idle?.cancel();
    entry.revision++;
    if (entry.instance == null) {
      // During a burst of opens, cancel obsolete loads before allocating
      // another platform view. A loading page is not yet interactive.
      if (residentIds.length >= maxResident) {
        for (final old in _entries.values) {
          if (old.instance != null && !old.loaded && !old.dirty) {
            old.release();
            break;
          }
        }
      }
      unawaited(_load(entry));
    } else {
      _signal(entry);
    }
    if (!_foreground) _scheduleIdle(entry);
    notifyListeners();
    unawaited(_enforceLimit());
  }

  void suspend() {
    _checkAlive();
    final entry = _entries[_selected];
    if (entry == null) return;
    _selected = null;
    _hide(entry);
    notifyListeners();
  }

  void setForeground(bool value) {
    if (_disposed || _foreground == value) return;
    _foreground = value;
    if (!value) _dropSpare();
    final entry = _entries[_selected];
    if (entry == null) return;
    if (!value) {
      _hide(entry);
    } else {
      entry.revision++;
      entry.idle?.cancel();
      if (entry.instance == null && entry.error == null) {
        unawaited(_load(entry));
      } else {
        _signal(entry);
      }
    }
    notifyListeners();
  }

  void _hide(_Entry entry) {
    entry.revision++;
    _signal(entry);
    _scheduleIdle(entry);
  }

  void _scheduleIdle(_Entry entry) {
    entry.idle?.cancel();
    if (entry.instance == null) return;
    entry.idle = Timer(
      idleTimeout,
      () => unawaited(evict(entry.workspace.workspaceId)),
    );
  }

  void _signal(_Entry entry) {
    if (!entry.loaded) return;
    // Visibility is advisory. Failure must not discard the live editor.
    unawaited(
      entry.instance!.setVisible(_visible(entry)).catchError((Object _) {}),
    );
  }

  Future<void> _load(_Entry entry) async {
    final timer = Stopwatch()..start();
    entry.error = null;
    entry.loadTime = null;
    WebHostInstance? instance;
    try {
      if (!_warm) _dropSpare();
      instance = entry.instance = _spare ?? repository.create();
      _spareExpiry?.cancel();
      _spare = null;
      _warm = false;
      instance.onTerminated = () {
        if (_disposed || entry.instance != instance) return;
        entry.release();
        entry.error = StateError('Web content process terminated');
        notifyListeners();
      };
      final factory = bridgeFactory;
      if (factory != null) {
        if (instance is! LocalWebView) throw UnsupportedError('No JS bridge');
        instance.bind(entry.workspace, factory);
      }
      await instance
          .load(entry.workspace.html, entry.checkpoint)
          .timeout(loadTimeout);
      if (entry.instance != instance) return;
      entry.loaded = true;
      entry.loadTime = timer.elapsed;
      _signal(entry);
    } catch (error) {
      if (entry.instance != instance) return;
      entry.release();
      entry.error = error;
    }
    if (!_disposed) notifyListeners();
  }

  /// Set before editing, clear only after a durable save or recovery copy.
  void setDirty(String id, bool dirty) {
    final entry = _entries[id];
    if (entry == null || entry.dirty == dirty) return;
    entry.dirty = dirty;
    entry.revision++;
    if (!dirty && !_visible(entry)) {
      _scheduleIdle(entry);
      unawaited(_enforceLimit());
    }
  }

  Future<bool> _checkpoint(_Entry entry) {
    if (entry.dirty) return Future.value(false);
    if (!entry.loaded) return Future.value(true);
    final current = entry.saving;
    if (current != null) return current;
    final revision = entry.revision;
    final instance = entry.instance!;
    Future<bool> save() async {
      try {
        final data = await instance.checkpoint().timeout(saveTimeout);
        if (data == null || revision != entry.revision) return false;
        entry.checkpoint = data;
        return true;
      } catch (_) {
        return false;
      } finally {
        if (entry.instance == instance) entry.saving = null;
      }
    }

    return entry.saving = save();
  }

  Future<bool> _release(_Entry entry, {void Function()? afterRelease}) async {
    final revision = entry.revision;
    if (!await _checkpoint(entry) || revision != entry.revision) return false;
    entry.release();
    afterRelease?.call();
    if (!_disposed) notifyListeners();
    return true;
  }

  Future<bool> evict(String id) async {
    final entry = _entries[id];
    if (entry == null || _visible(entry) || entry.instance == null) {
      return false;
    }
    return _release(entry);
  }

  bool _trimming = false;
  bool _trimAgain = false;

  Future<void> _enforceLimit() async {
    if (_trimming) {
      _trimAgain = true;
      return;
    }
    _trimming = true;
    try {
      do {
        _trimAgain = false;
        for (final id in residentIds.toList()) {
          if (_disposed || residentIds.length <= maxResident || _trimAgain) {
            break;
          }
          final entry = _entries[id];
          if (entry == null || entry.instance == null) continue;
          if (entry.dirty || _visible(entry)) continue;
          // When the oldest page vetoes release, try the next one.
          await evict(id);
        }
      } while (_trimAgain && !_disposed);
    } finally {
      _trimming = false;
    }
  }

  Future<void> trimMemory() async {
    _dropSpare();
    await Future.wait(residentIds.toList().map(evict));
  }

  Future<bool> reload(String id) async {
    final entry = _entries[id];
    if (entry == null || _selected != id) return false;
    return _release(entry, afterRelease: () => unawaited(_load(entry)));
  }

  Future<bool> close(String id) async {
    final entry = _entries[id];
    if (entry == null) return true;
    return _release(
      entry,
      afterRelease: () {
        if (_selected == id) _selected = null;
        _entries.remove(id);
      },
    );
  }

  void _checkAlive() {
    if (_disposed) throw StateError('WebViewManager disposed');
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _dropSpare();
    for (final entry in _entries.values) {
      entry.release();
    }
    _entries.clear();
    _selected = null;
    super.dispose();
  }
}
