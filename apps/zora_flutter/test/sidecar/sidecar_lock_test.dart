import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/sidecar/sidecar_lock.dart';

void main() {
  group('AgentLock', () {
    test('parses a valid lock document', () {
      const raw = '''
{
  "pid": 4242,
  "port": 8080,
  "hostname": "127.0.0.1",
  "url": "ws://127.0.0.1:8080",
  "startedAt": 1
}
''';
      final lock = AgentLock.parse(raw);
      expect(lock, isNotNull);
      expect(lock!.pid, 4242);
      expect(lock.port, 8080);
      expect(lock.url, 'ws://127.0.0.1:8080');
    });

    test('rejects incomplete json', () {
      expect(AgentLock.parse('{"pid": 1}'), isNull);
      expect(AgentLock.parse('not-json'), isNull);
    });
  });
}
