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

  /// Settles the conflicts that the last [sync] reported, one [choices] entry
  /// for each of its paths, in one merge commit named [message]; the files
  /// are updated and the next [sync] sends it (S14). Throws
  /// [ConflictsChanged] if the conflicts are no longer the same: [sync] again
  /// to read them.
  Future<void> resolve(
    Map<String, ConflictChoice> choices, {
    required String message,
  });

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
  const SyncResult(this.outcome, {this.hostKey, this.conflicts = const []});

  /// With [SyncOutcome.conflict], neither side was changed (CA-S14-1).
  final SyncOutcome outcome;
  final String? hostKey;

  /// With [SyncOutcome.conflict], the files changed on both sides.
  final List<SyncConflict> conflicts;
}

/// A file changed differently on this device and on the remote (S14).
class SyncConflict {
  const SyncConflict(this.path, {this.local, this.remote});

  final String path;

  /// The text on this device, or null if it was deleted here.
  final String? local;

  /// The text on the remote, or null if it was deleted there.
  final String? remote;
}

/// Which version of a conflicting file to keep (S14).
enum ConflictChoice {
  /// The version of this device.
  local,

  /// The version of the remote.
  remote,

  /// Both: the local one keeps the name, the remote one gets the first free
  /// `_1`, `_2`… suffix.
  both,
}

class GitFailure implements Exception {
  const GitFailure(this.message);

  final String message;

  @override
  String toString() => 'GitFailure: $message';
}

/// The server answers but refuses the key: it was removed, it cannot write, or
/// the repository is gone (D-60). SSH does not always tell which.
class AccessDenied extends GitFailure {
  const AccessDenied(super.message);

  /// Whether the native error [text] is a refusal, and not a network error.
  static bool matches(String text) {
    final lower = text.toLowerCase();
    return const [
      'incorrect credentials',
      'repository not found',
      'marked as read only',
      'permission denied (publickey',
    ].any(lower.contains);
  }
}

/// The conflicts to settle are no longer those that the last sync reported.
class ConflictsChanged extends GitFailure {
  const ConflictsChanged() : super('the conflicts have changed');
}

/// The server does not show the key seen earlier: it may be an impostor.
class HostKeyChanged extends GitFailure {
  const HostKeyChanged() : super('the server key has changed');
}

/// Whether to trust the server key whose SHA-256 fingerprint is [seen].
///
/// A server has several keys (ed25519, ECDSA, RSA), and libgit2 asks for
/// the type it finds first in `~/.ssh/known_hosts`: once OpenSSH adds the
/// server there, another key of the same server can show up (bug reported
/// by Bertrand on 19/12/2026). So a key different from [known] is still
/// trusted when [inKnownHosts] (libgit2 found it in `~/.ssh/known_hosts`);
/// its fingerprint then replaces [known]. Any other key is refused.
bool trustHostKey({
  required String? known,
  required String seen,
  required bool inKnownHosts,
}) => known == null || known == seen || inKnownHosts;

/// The remote repository uses SHA-256, which git2dart cannot synchronize yet
/// (found in trial S1). It must be created again in the SHA-1 format.
class UnsupportedRemoteFormat extends GitFailure {
  const UnsupportedRemoteFormat() : super('the remote repository uses SHA-256');
}
