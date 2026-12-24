import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

/// An SSH key pair in OpenSSH text form.
class SshKeyPair {
  const SshKeyPair({required this.publicKey, required this.privateKey});

  /// The `ssh-ed25519 AAAA… comment` line to paste at the Git host.
  final String publicKey;

  /// Secret: never shown, copied or logged (CA-S12-1).
  final String privateKey;

  @override
  String toString() => 'SshKeyPair(<hidden>)';
}

/// The fingerprint of [publicKey] as Git hosts show it: `SHA256:…`.
Future<String> sshFingerprint(String publicKey) async {
  final blob = base64.decode(publicKey.trim().split(' ')[1]);
  final digest = await Sha256().hash(blob);
  return 'SHA256:${base64.encode(digest.bytes).replaceAll('=', '')}';
}

/// Generates an Ed25519 key pair. Trial S1 must confirm that libssh2 accepts
/// it on each platform.
Future<SshKeyPair> generateEd25519KeyPair({String comment = 'notium'}) async {
  final pair = await Ed25519().newKeyPair();
  return encodeOpenSshEd25519(
    seed: Uint8List.fromList(await pair.extractPrivateKeyBytes()),
    publicKey: Uint8List.fromList((await pair.extractPublicKey()).bytes),
    comment: comment,
  );
}

/// Encodes a raw Ed25519 key in the unencrypted `openssh-key-v1` format.
SshKeyPair encodeOpenSshEd25519({
  required Uint8List seed,
  required Uint8List publicKey,
  required String comment,
}) {
  if (seed.length != 32 || publicKey.length != 32) {
    throw ArgumentError('an Ed25519 seed and public key have 32 bytes each');
  }
  const type = 'ssh-ed25519';
  final publicBlob =
      (_SshWriter()
            ..text(type)
            ..bytes(publicKey))
          .take();

  final check = Random.secure().nextInt(0x100000000);
  final secret = _SshWriter()
    ..uint32(check)
    ..uint32(check)
    ..text(type)
    ..bytes(publicKey)
    ..bytes([...seed, ...publicKey])
    ..text(comment);
  for (var pad = 1; secret.length % 8 != 0; pad++) {
    secret.raw([pad]);
  }

  final file =
      (_SshWriter()
            ..raw([...ascii.encode('openssh-key-v1'), 0])
            ..text('none') // cipher
            ..text('none') // key derivation
            ..text('') // key derivation options
            ..uint32(1) // number of keys
            ..bytes(publicBlob)
            ..bytes(secret.take()))
          .take();

  final body = base64.encode(file);
  final lines = [
    for (var i = 0; i < body.length; i += 70)
      body.substring(i, min(i + 70, body.length)),
  ];
  return SshKeyPair(
    publicKey: '$type ${base64.encode(publicBlob)} $comment',
    privateKey:
        '-----BEGIN OPENSSH PRIVATE KEY-----\n'
        '${lines.join('\n')}\n'
        '-----END OPENSSH PRIVATE KEY-----\n',
  );
}

/// Writes the length-prefixed fields of the SSH wire format (RFC 4251 §5).
class _SshWriter {
  final _out = BytesBuilder();

  int get length => _out.length;

  void raw(List<int> value) => _out.add(value);

  void uint32(int value) =>
      _out.add(Uint8List(4)..buffer.asByteData().setUint32(0, value));

  void bytes(List<int> value) {
    uint32(value.length);
    _out.add(value);
  }

  void text(String value) => bytes(utf8.encode(value));

  Uint8List take() => _out.takeBytes();
}
