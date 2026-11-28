import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:zora_flutter/agent_client/command_envelope.dart';

void main() {
  test('canonicalize matches Agent Runtime newline join', () {
    final canonical = CommandEnvelope.canonicalize(
      commandId: 'cmd_1',
      actorId: 'phone_1',
      targetDeviceId: 'node_abc',
      intent: 'run.create',
      expiresAt: 1700000000000,
      requestedPrivacy: 'local_only',
      content: [
        {'type': 'text', 'text': '截图'},
      ],
    );
    expect(
      canonical,
      'cmd_1\nphone_1\nnode_abc\nrun.create\n1700000000000\nlocal_only\n\n\n[{"type":"text","text":"截图"}]',
    );
  });

  test('HMAC-SHA256 hex matches Agent Runtime golden', () {
    final env = CommandEnvelope.sign(
      commandId: 'cmd_1',
      actorId: 'phone_1',
      targetDeviceId: 'node_abc',
      intent: 'run.create',
      content: [
        {'type': 'text', 'text': '截图'},
      ],
      requestedPrivacy: 'local_only',
      expiresAt: 1700000000000,
      secret: 'test-secret',
    );
    expect(
      env.signature,
      'd9b07a378598364de19e9bc8ad0d04a714de069bfaccdd8470e05079cac3a40c',
    );
    expect(env.toJson()['commandId'], 'cmd_1');
  });

  test('HMAC includes signed modelId and runId', () {
    final env = CommandEnvelope.sign(
      commandId: 'cmd_1',
      actorId: 'phone_1',
      targetDeviceId: 'node_abc',
      intent: 'run.create',
      content: [
        {'type': 'text', 'text': '截图'},
      ],
      requestedPrivacy: 'allow_cloud',
      expiresAt: 1700000000000,
      secret: 'test-secret',
      modelId: 'model_gpt',
      runId: 'run_9',
    );
    expect(
      env.signature,
      '1098a76c17deacfec48f2ecbdccf9eedfba2e0d4bd6e6057ab7928602d3047dc',
    );
    expect(env.toJson()['modelId'], 'model_gpt');
    expect(env.toJson()['runId'], 'run_9');
  });

  test('HKDF envelope key matches Agent Runtime golden', () {
    expect(
      bytesToHex(CommandEnvelope.deriveEnvelopeKey('test-secret')),
      '70413eebfbcdabb6c8a241e7b10f67ac3fbfd27d3827014444d9cd0cd9b8e234',
    );
  });

  test('v2 canonicalize matches Agent Runtime newline join', () {
    final canonical = CommandEnvelope.canonicalizeV2(
      commandId: 'cmd_1',
      actorId: 'phone_1',
      targetDeviceId: 'node_abc',
      intent: 'run.create',
      expiresAt: 1700000000000,
      requestedPrivacy: 'local_only',
      nonce: 'aa',
      ciphertext: 'bb',
    );
    expect(
      canonical,
      '2\ncmd_1\nphone_1\nnode_abc\nrun.create\n1700000000000\nlocal_only\n\n\naa\nbb',
    );
  });

  test('v2 seal matches Agent Runtime ECDH golden', () async {
    final nodePub = hexToBytes(
      'ac01b2209e86354fb853237b5de0f4fab13c7fcbf433a61c019369617fecf10b',
    );
    final env = await CommandEnvelope.seal(
      commandId: 'cmd_1',
      actorId: 'phone_1',
      targetDeviceId: 'node_abc',
      intent: 'run.create',
      content: [
        {'type': 'text', 'text': 'hello'},
      ],
      requestedPrivacy: 'local_only',
      expiresAt: 1700000000000,
      privateKeySeed: List<int>.filled(32, 1),
      ecdhPrivateSeed: List<int>.filled(32, 3),
      peerEcdhPublicKey: nodePub,
      nonceBytes: List<int>.filled(12, 2),
    );
    expect(env.nonce, '020202020202020202020202');
    expect(
      env.ciphertext,
      '8c12ff41142e2ba3ff747efeab56b8e55d7902386a1c6cbc87e69c8b030d50a746694c097540bb84b7496060d658fa79',
    );
    expect(
      env.signature,
      '74821ec9b9601865ced357d2134141d213da730f558146c61040f229408716e6ea67d35a911d018e172e448c293c68b999f4b26f7237353bbd9905fc2ed2790a',
    );
  });

  test('v2 seal omits plaintext content on the wire', () async {
    final seed = List<int>.filled(32, 1);
    final nodePub = hexToBytes(
      'ac01b2209e86354fb853237b5de0f4fab13c7fcbf433a61c019369617fecf10b',
    );
    final env = await CommandEnvelope.seal(
      commandId: 'cmd_1',
      actorId: 'phone_1',
      targetDeviceId: 'node_abc',
      intent: 'run.create',
      content: [
        {'type': 'text', 'text': 'secret remote prompt'},
      ],
      requestedPrivacy: 'allow_cloud',
      expiresAt: 1700000000000,
      privateKeySeed: seed,
      ecdhPrivateSeed: List<int>.filled(32, 3),
      peerEcdhPublicKey: nodePub,
    );
    expect(env.version, 2);
    expect(env.ciphertext, isNotNull);
    expect(env.nonce, isNotNull);
    final json = env.toJson();
    expect(json.containsKey('content'), isFalse);
    expect(jsonEncode(json).contains('secret remote prompt'), isFalse);
  });
}
