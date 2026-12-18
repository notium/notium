import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'ssh_key.dart';

/// Where the SSH key pair is kept.
abstract interface class SshKeyStore {
  Future<SshKeyPair?> load();
  Future<void> save(SshKeyPair pair);
  Future<void> clear();
}

/// Keeps the key in the secure storage of the platform (SEC-03, CA-S12-2).
///
/// Errors are passed on: when Linux has no running keyring, the caller must
/// say so and never fall back to a clear-text file (trial S3).
class SecureSshKeyStore implements SshKeyStore {
  const SecureSshKeyStore([this._storage = const FlutterSecureStorage()]);

  static const _public = 'ssh_public_key';
  static const _private = 'ssh_private_key';

  final FlutterSecureStorage _storage;

  @override
  Future<SshKeyPair?> load() async {
    final publicKey = await _storage.read(key: _public);
    final privateKey = await _storage.read(key: _private);
    if (publicKey == null || privateKey == null) return null;
    return SshKeyPair(publicKey: publicKey, privateKey: privateKey);
  }

  @override
  Future<void> save(SshKeyPair pair) async {
    await _storage.write(key: _private, value: pair.privateKey);
    await _storage.write(key: _public, value: pair.publicKey);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: _private);
    await _storage.delete(key: _public);
  }
}
