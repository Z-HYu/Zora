/// CommandEnvelope HMAC v1 + Ed25519/AES-GCM v2 helpers.
/// Must match `core/zora_agent/src/devices/envelope.ts`.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

String bytesToHex(List<int> bytes) {
  final out = StringBuffer();
  for (final b in bytes) {
    out.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}

Uint8List hexToBytes(String hex) {
  final normalized = hex.trim();
  if (normalized.length.isOdd) {
    throw FormatException('hex length must be even');
  }
  final out = Uint8List(normalized.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(normalized.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

class CommandEnvelope {
  final int version;
  final String commandId;
  final String actorId;
  final String targetDeviceId;
  final String intent;
  final List<Map<String, dynamic>> content;
  final String requestedPrivacy;
  final int expiresAt;
  final String? modelId;
  final String? runId;
  final String? threadId;
  final String signature;
  final String? nonce;
  final String? ciphertext;

  const CommandEnvelope({
    this.version = 1,
    required this.commandId,
    required this.actorId,
    required this.targetDeviceId,
    required this.intent,
    required this.content,
    required this.requestedPrivacy,
    required this.expiresAt,
    this.modelId,
    this.runId,
    this.threadId,
    required this.signature,
    this.nonce,
    this.ciphertext,
  });

  static String canonicalize({
    required String commandId,
    required String actorId,
    required String targetDeviceId,
    required String intent,
    required int expiresAt,
    required String requestedPrivacy,
    required List<Map<String, dynamic>> content,
    String? modelId,
    String? runId,
    String? threadId,
  }) {
    return [
      commandId,
      actorId,
      targetDeviceId,
      intent,
      '$expiresAt',
      requestedPrivacy,
      modelId ?? '',
      runId ?? '',
      threadId ?? '',
      jsonEncode(content),
    ].join('\n');
  }

  static String canonicalizeV2({
    required String commandId,
    required String actorId,
    required String targetDeviceId,
    required String intent,
    required int expiresAt,
    required String requestedPrivacy,
    required String nonce,
    required String ciphertext,
    String? modelId,
    String? runId,
    String? threadId,
  }) {
    return [
      '2',
      commandId,
      actorId,
      targetDeviceId,
      intent,
      '$expiresAt',
      requestedPrivacy,
      modelId ?? '',
      runId ?? '',
      threadId ?? '',
      nonce,
      ciphertext,
    ].join('\n');
  }

  static String hmacHex(String secret, String canonical) {
    final hmac = hash.Hmac(hash.sha256, utf8.encode(secret));
    return hmac.convert(utf8.encode(canonical)).toString();
  }

  static CommandEnvelope sign({
    required String commandId,
    required String actorId,
    required String targetDeviceId,
    required String intent,
    required List<Map<String, dynamic>> content,
    required String requestedPrivacy,
    required int expiresAt,
    required String secret,
    String? modelId,
    String? runId,
    String? threadId,
  }) {
    final canonical = canonicalize(
      commandId: commandId,
      actorId: actorId,
      targetDeviceId: targetDeviceId,
      intent: intent,
      expiresAt: expiresAt,
      requestedPrivacy: requestedPrivacy,
      content: content,
      modelId: modelId,
      runId: runId,
      threadId: threadId,
    );
    return CommandEnvelope(
      version: 1,
      commandId: commandId,
      actorId: actorId,
      targetDeviceId: targetDeviceId,
      intent: intent,
      content: content,
      requestedPrivacy: requestedPrivacy,
      expiresAt: expiresAt,
      modelId: modelId,
      runId: runId,
      threadId: threadId,
      signature: hmacHex(secret, canonical),
    );
  }

  /// HKDF-SHA256. Must match Node `deriveEnvelopeKey` in `security/keys.ts`.
  static Uint8List deriveEnvelopeKey(String token) {
    return hkdfSha256(utf8.encode(token));
  }

  /// HKDF-SHA256 over raw IKM (X25519 shared secret or UTF-8 token).
  static Uint8List hkdfSha256(List<int> ikm) {
    final salt = utf8.encode('zora-hkdf-salt');
    final prk = hash.Hmac(hash.sha256, salt).convert(ikm).bytes;
    final info = <int>[...utf8.encode('zora-envelope-v2'), 0x01];
    final okm = hash.Hmac(hash.sha256, prk).convert(info).bytes;
    return Uint8List.fromList(okm);
  }

  static Uint8List randomSeed() {
    final rng = Random.secure();
    return Uint8List.fromList(List<int>.generate(32, (_) => rng.nextInt(256)));
  }

  static Future<String> publicKeyHexFromSeed(List<int> seed) async {
    final pair = await Ed25519().newKeyPairFromSeed(seed);
    final pub = await pair.extractPublicKey();
    return bytesToHex(pub.bytes);
  }

  static Future<String> publicEcdhKeyHexFromSeed(List<int> seed) async {
    final pair = await X25519().newKeyPairFromSeed(seed);
    final pub = await pair.extractPublicKey();
    return bytesToHex(pub.bytes);
  }

  static Future<Uint8List> sharedEnvelopeKey({
    required List<int> ecdhPrivateSeed,
    required List<int> peerEcdhPublicKey,
  }) async {
    final x25519 = X25519();
    final keyPair = await x25519.newKeyPairFromSeed(ecdhPrivateSeed);
    final remote = SimplePublicKey(peerEcdhPublicKey, type: KeyPairType.x25519);
    final secret = await x25519.sharedSecretKey(
      keyPair: keyPair,
      remotePublicKey: remote,
    );
    final shared = await secret.extractBytes();
    return hkdfSha256(shared);
  }

  static Future<CommandEnvelope> seal({
    required String commandId,
    required String actorId,
    required String targetDeviceId,
    required String intent,
    required List<Map<String, dynamic>> content,
    required String requestedPrivacy,
    required int expiresAt,
    required List<int> privateKeySeed,
    required List<int> ecdhPrivateSeed,
    required List<int> peerEcdhPublicKey,
    String? modelId,
    String? runId,
    String? threadId,
    List<int>? nonceBytes,
  }) async {
    final key = await sharedEnvelopeKey(
      ecdhPrivateSeed: ecdhPrivateSeed,
      peerEcdhPublicKey: peerEcdhPublicKey,
    );
    final nonce = Uint8List.fromList(
      nonceBytes ?? List<int>.generate(12, (_) => Random.secure().nextInt(256)),
    );
    final aes = AesGcm.with256bits();
    final box = await aes.encrypt(
      utf8.encode(jsonEncode(content)),
      secretKey: SecretKey(key),
      nonce: nonce,
    );
    final packed = <int>[...box.cipherText, ...box.mac.bytes];
    final nonceHex = bytesToHex(nonce);
    final ciphertextHex = bytesToHex(packed);
    final canonical = canonicalizeV2(
      commandId: commandId,
      actorId: actorId,
      targetDeviceId: targetDeviceId,
      intent: intent,
      expiresAt: expiresAt,
      requestedPrivacy: requestedPrivacy,
      nonce: nonceHex,
      ciphertext: ciphertextHex,
      modelId: modelId,
      runId: runId,
      threadId: threadId,
    );
    final keyPair = await Ed25519().newKeyPairFromSeed(privateKeySeed);
    final signature = await Ed25519().sign(
      utf8.encode(canonical),
      keyPair: keyPair,
    );
    return CommandEnvelope(
      version: 2,
      commandId: commandId,
      actorId: actorId,
      targetDeviceId: targetDeviceId,
      intent: intent,
      content: const [],
      requestedPrivacy: requestedPrivacy,
      expiresAt: expiresAt,
      modelId: modelId,
      runId: runId,
      threadId: threadId,
      nonce: nonceHex,
      ciphertext: ciphertextHex,
      signature: bytesToHex(signature.bytes),
    );
  }

  Map<String, dynamic> toJson() {
    if (version == 2 && ciphertext != null && nonce != null) {
      return {
        'version': 2,
        'commandId': commandId,
        'actorId': actorId,
        'targetDeviceId': targetDeviceId,
        'intent': intent,
        'requestedPrivacy': requestedPrivacy,
        'expiresAt': expiresAt,
        if (modelId != null && modelId!.isNotEmpty) 'modelId': modelId,
        if (runId != null && runId!.isNotEmpty) 'runId': runId,
        if (threadId != null) 'threadId': threadId,
        'nonce': nonce,
        'ciphertext': ciphertext,
        'signature': signature,
      };
    }
    return {
      'commandId': commandId,
      'actorId': actorId,
      'targetDeviceId': targetDeviceId,
      'intent': intent,
      'content': content,
      'requestedPrivacy': requestedPrivacy,
      'expiresAt': expiresAt,
      if (modelId != null && modelId!.isNotEmpty) 'modelId': modelId,
      if (runId != null && runId!.isNotEmpty) 'runId': runId,
      if (threadId != null) 'threadId': threadId,
      'signature': signature,
    };
  }
}
