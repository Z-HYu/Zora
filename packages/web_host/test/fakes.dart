import 'dart:async';

import 'package:zora_web_host/zora_web_host.dart';

WebWorkspace page(String id) =>
    (workspaceId: id, pluginId: 'translation', documentId: id, html: '<p>$id');

class FakeRepository extends WebHostRepository {
  final created = <FakeInstance>[];
  bool hold = false;

  @override
  FakeInstance create() {
    final instance = FakeInstance();
    if (hold) instance.loading = Completer();
    created.add(instance);
    return instance;
  }
}

class FakeInstance implements WebHostInstance {
  final loads = <String>[];
  final visibility = <bool>[];
  Completer<void>? loading;
  Completer<String?>? saving;
  String? snapshot = 'scroll=50';
  String? restored;
  int disposals = 0;
  @override
  void Function()? onTerminated;

  @override
  Future<void> load(String html, String checkpoint) async {
    loads.add(html);
    restored = checkpoint;
    await loading?.future;
  }

  @override
  Future<void> setVisible(bool visible) async => visibility.add(visible);

  @override
  Future<String?> checkpoint() async =>
      saving == null ? snapshot : await saving!.future;

  @override
  void dispose() => disposals++;
}
