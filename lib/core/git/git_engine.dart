import '../ssh/ssh_address.dart';
import '../ssh/ssh_key.dart';

/// Git operations on the notes folder. Screens depend on this interface only,
/// so that the library behind it can change (spec C.1).
abstract interface class GitEngine {
  /// Creates the local repository if there is none (D-16).
  Future<void> init();

  /// Records [paths], relative to the notes folder, in one commit. A path whose
  /// file is gone is recorded as deleted. Returns false if nothing changed.
  Future<bool> commit(List<String> paths, {required String message});

  /// Fetches, merges and pushes. Local commits are kept whatever happens: on a
  /// network error this throws, and the next call starts again (CA-7.3-1).
  Future<SyncResult> sync(SyncRemote remote);

  /// Forgets the remote. Local notes and history stay as they are (CA-S12-3).
  Future<void> removeRemote();
}

/// Author of the commits (D-28).
class GitAuthor {
  const GitAuthor({this.name = 'Notium', this.email = 'notium@notium.org'});

  final String name;
  final String email;
}

class SyncRemote {
  const SyncRemote({
    required this.address,
    required this.keys,
    this.knownHostKey,
  });

  final SshAddress address;
  final SshKeyPair keys;

  /// SHA-256 fingerprint of the server seen earlier. When it is null, the first
  /// key is accepted and returned in [SyncResult.hostKey], to be saved.
  final String? knownHostKey;
}

enum SyncOutcome { upToDate, pushed, pulled, merged, conflict }

class SyncResult {
  const SyncResult(this.outcome, {this.hostKey});

  /// With [SyncOutcome.conflict], neither side was changed (CA-S14-1).
  final SyncOutcome outcome;
  final String? hostKey;
}

class GitFailure implements Exception {
  const GitFailure(this.message);

  final String message;

  @override
  String toString() => 'GitFailure: $message';
}

/// The server does not show the key seen earlier: it may be an impostor.
class HostKeyChanged extends GitFailure {
  const HostKeyChanged() : super('the server key has changed');
}

/// The remote repository uses SHA-256, which git2dart cannot synchronize yet
/// (found in trial S1). It must be created again in the SHA-1 format.
class UnsupportedRemoteFormat extends GitFailure {
  const UnsupportedRemoteFormat() : super('the remote repository uses SHA-256');
}
