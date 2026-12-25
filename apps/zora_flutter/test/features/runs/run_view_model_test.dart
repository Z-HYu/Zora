import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_client.dart';
import 'package:zora_flutter/features/runs/run_repository.dart';
import 'package:zora_flutter/features/runs/run_view_model.dart';

class _Repository extends RunRepository {
  _Repository() : super(client: AgentClient());

  final controller = StreamController<ZoraEvent>.broadcast(sync: true);
  @override
  Stream<ZoraEvent> get events => controller.stream;
  @override
  void replayRun(String runId) {}
}

void main() {
  test(
    'history cleanup evicts only committed conversations and ignores replay',
    () async {
      final repo = _Repository();
      final vm = RunViewModel(repository: repo)..start();
      addTearDown(() async {
        vm.dispose();
        await repo.controller.close();
      });
      void emit(
        String type,
        Map<String, dynamic> payload, {
        String? id,
        bool replay = false,
      }) {
        repo.controller.add(
          ZoraEvent(
            eventId: 'evt_$type',
            type: type,
            runId: id,
            seq: 0,
            createdAt: 0,
            source: 'system',
            scope: 'local',
            payload: payload,
            isReplay: replay,
          ),
        );
      }

      emit('run.list_response', {
        'runs': [
          {'id': 'old'},
          {'id': 'keep'},
        ],
      });
      emit('message.delta', {
        'message_id': 'm',
        'role': 'user',
        'delta': 'old content',
      }, id: 'old');
      vm.selectRun('old');
      emit('run.history_removed', {
        'ids': ['old'],
      }, replay: true);
      expect(vm.selectedRunId, 'old');
      expect(vm.timelineFor('old').messages['m'], 'old content');
      emit('run.history_removed', {
        'ids': ['old'],
      });
      expect(vm.selectedRunId, isNull);
      expect(vm.timelineFor('old').events, isEmpty);
      expect(vm.runs.single['id'], 'keep');
    },
  );
}
