import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/agent_endpoint.dart';

void main() {
  group('AgentEndpoint', () {
    test('normalize fills ws scheme and default port', () {
      expect(AgentEndpoint.normalize('127.0.0.1'), 'ws://127.0.0.1:8080');
      expect(
        AgentEndpoint.normalize('ws://10.0.2.2:8080'),
        'ws://10.0.2.2:8080',
      );
      expect(
        AgentEndpoint.normalize('  10.0.0.5:9000  '),
        'ws://10.0.0.5:9000',
      );
    });

    test('normalize falls back to default on empty or garbage', () {
      expect(AgentEndpoint.normalize(''), AgentEndpoint.defaultUrl());
      expect(AgentEndpoint.normalize(':::'), AgentEndpoint.defaultUrl());
    });

    test('displayHost strips scheme and port', () {
      expect(AgentEndpoint.displayHost('ws://127.0.0.1:8080'), '127.0.0.1');
      expect(AgentEndpoint.displayHost('ws://10.0.2.2:8080'), '10.0.2.2');
    });

    test('desktop default is loopback', () {
      expect(AgentEndpoint.defaultUrl(), 'ws://127.0.0.1:8080');
    });
  });
}
