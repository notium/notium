import 'dart:convert';
import 'dart:ffi' show StructPointer;
import 'dart:io';
import 'dart:isolate';

import 'package:git2dart/git2dart.dart';
import 'package:path/path.dart' as p;

import '../notes/note_files.dart';
import '../notes/note_voices.dart';
import 'git_engine.dart';

/// [GitEngine] on top of libgit2 (D-40, subject to trial S1).
///
/// libgit2 calls block, so each operation runs in its own isolate. Operations
/// are queued: two of them never touch the repository at the same time.
class Git2dartEngine implements GitEngine {
  /// [author] is read at each commit, so that a change in the settings
  /// applies at once (CA-S11-2).
  Git2dartEngine(this.path, {GitAuthor Function()? author})
    : _author = author ?? (() => const GitAuthor());

  final String path;
  final GitAuthor Function() _author;

  GitAuthor get author => _author();
  Future<void> _last = Future.value();

  @override
  Future<void> init() {
    final path = this.path;
    return _run(() => _init(path));
  }

  @override
  Future<bool> commit(List<String> paths, {required String message}) {
    final path = this.path, author = this.author;
    return _run(() => _commit(path, author, paths, message));
  }

  @override
  Future<SyncResult> sync(SyncRemote remote) {
    final path = this.path, author = this.author;
    return _run(() => _sync(path, author, remote));
  }

  @override
  Future<void> resolve(
    Map<String, ConflictChoice> choices, {
    required String message,
  }) {
    final path = this.path, author = this.author;
    return _run(() => _resolve(path, author, choices, message));
  }

  @override
  Future<void> removeRemote() {
    final path = this.path;
    return _run(() => _removeRemote(path));
  }

  Future<T> _run<T>(T Function() work) {
    final result = _last.then((_) => _inIsolate(work));
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }
}

/// Top-level, so that the isolate receives [work] and not the engine itself.
Future<T> _inIsolate<T>(T Function() work) => Isolate.run(() {
  try {
    return work();
  } on GitFailure {
    rethrow;
  } catch (error) {
    // Native errors may not be sendable between isolates.
    throw GitFailure('$error');
  }
});

const _remoteName = 'origin';
const _localBranch = 'main';
const _localRef = 'refs/heads/$_localBranch';
const _trackingPrefix = 'refs/remotes/$_remoteName/';
const _mergeRef = 'refs/notium/merge';

void _init(String path) {
  if (Directory(p.join(path, '.git')).existsSync()) return;
  Repository.init(path: path, initialHead: _localBranch).free();
}

bool _commit(
  String path,
  GitAuthor author,
  List<String> paths,
  String message,
) {
  final repo = Repository.open(path);
  try {
    final index = repo.index..read();
    for (final file in paths) {
      if (File(p.join(path, file)).existsSync()) {
        index.add(file);
      } else if (index.find(file)) {
        index.remove(file);
      }
    }
    index.write();

    final treeOid = index.writeTree();
    final parent = _localCommit(repo);
    if (parent == null ? index.isEmpty : parent.treeOid.sha == treeOid.sha) {
      return false;
    }
    final signature = _signature(author);
    Commit.create(
      repo: repo,
      updateRef: 'HEAD',
      author: signature,
      committer: signature,
      message: message,
      tree: Tree.lookup(repo: repo, oid: treeOid),
      parents: [?parent],
    );
    return true;
  } finally {
    repo.free();
  }
}

SyncResult _sync(String path, GitAuthor author, SyncRemote target) {
  final repo = Repository.open(path);
  String? hostKey;
  var hostKeyChanged = false;
  final rejected = <String>[];

  final callbacks = Callbacks(
    credentials: KeypairFromMemory(
      username: target.address.user,
      pubKey: target.keys.publicKey,
      privateKey: target.keys.privateKey,
      passPhrase: '',
    ),
    certificateCheck: (certificate, host, {required valid}) {
      final digest = certificate.hostkey?.sha256;
      if (digest == null) return false;
      final seen = base64.encode(digest);
      if (!trustHostKey(
        known: target.knownHostKey,
        seen: seen,
        inKnownHosts: valid,
      )) {
        hostKeyChanged = true;
        return false;
      }
      hostKey = seen;
      return true;
    },
    pushUpdateReference: (ref, error) {
      if (error.isNotEmpty) rejected.add(error);
    },
  );

  try {
    final remote = _origin(repo, target.address.url);

    // Drop what an earlier remote left behind, then read the current one.
    for (final ref in repo.references.where(
      (r) => r.startsWith(_trackingPrefix),
    )) {
      Reference.delete(repo: repo, name: ref);
    }
    remote.fetch(
      refspecs: ['+refs/heads/*:$_trackingPrefix*'],
      callbacks: callbacks,
    );

    final branch = _remoteBranch(repo);
    var local = _localCommit(repo);
    var outcome = SyncOutcome.upToDate;
    var mustPush = false;

    if (branch == null) {
      if (local == null) return SyncResult(outcome, hostKey: hostKey);
      mustPush = true;
    } else {
      final theirs = Commit.lookup(
        repo: repo,
        oid: Reference.lookup(
          repo: repo,
          name: '$_trackingPrefix$branch',
        ).target,
      );
      if (local == null) {
        Checkout.commit(repo: repo, commit: theirs);
        Reference.create(repo: repo, name: _localRef, target: theirs.oid);
        outcome = SyncOutcome.pulled;
      } else {
        final counts = repo.aheadBehind(local: local.oid, upstream: theirs.oid);
        final ahead = counts[0], behind = counts[1];
        if (behind > 0 && ahead == 0) {
          _moveTo(repo, theirs);
          outcome = SyncOutcome.pulled;
        } else if (behind > 0) {
          final merged = _merge(repo, author, local, theirs);
          if (merged == null) {
            return SyncResult(
              SyncOutcome.conflict,
              hostKey: hostKey,
              conflicts: _conflicts(repo, local, theirs),
            );
          }
          _moveTo(repo, merged);
          outcome = SyncOutcome.merged;
          mustPush = true;
        } else {
          mustPush = ahead > 0;
        }
      }
    }

    if (mustPush) {
      remote.push(
        refspecs: ['$_localRef:refs/heads/${branch ?? _localBranch}'],
        callbacks: callbacks,
      );
      if (rejected.isNotEmpty) {
        throw GitFailure('push refused: ${rejected.join(', ')}');
      }
      if (outcome == SyncOutcome.upToDate) outcome = SyncOutcome.pushed;
    }
    return SyncResult(outcome, hostKey: hostKey);
  } catch (error) {
    if (hostKeyChanged) throw const HostKeyChanged();
    if ('$error'.contains('unsupported object format')) {
      throw const UnsupportedRemoteFormat();
    }
    if (AccessDenied.matches('$error')) throw AccessDenied('$error');
    rethrow;
  } finally {
    repo.free();
  }
}

void _removeRemote(String path) {
  final repo = Repository.open(path);
  try {
    if (repo.remotes.contains(_remoteName)) {
      Remote.delete(repo: repo, name: _remoteName);
    }
  } finally {
    repo.free();
  }
}

Remote _origin(Repository repo, String url) {
  if (!repo.remotes.contains(_remoteName)) {
    return Remote.create(repo: repo, name: _remoteName, url: url);
  }
  Remote.setUrl(repo: repo, remote: _remoteName, url: url);
  return Remote.lookup(repo: repo, name: _remoteName);
}

/// The branch to follow: `main`, then `master`, then the only one there is.
/// Null when the remote is empty.
String? _remoteBranch(Repository repo) {
  final names = [
    for (final ref in repo.references)
      if (ref.startsWith(_trackingPrefix) && !ref.endsWith('/HEAD'))
        ref.substring(_trackingPrefix.length),
  ];
  if (names.isEmpty) return null;
  for (final usual in const ['main', 'master']) {
    if (names.contains(usual)) return usual;
  }
  if (names.length == 1) return names.single;
  throw const GitFailure('cannot tell which remote branch holds the notes');
}

Commit? _localCommit(Repository repo) => repo.isBranchUnborn
    ? null
    : Commit.lookup(repo: repo, oid: repo.head.target);

/// Merges in memory and returns the merge commit, or null on a conflict. The
/// files and the local branch are left alone. It also works when the two
/// histories have nothing in common (D-30).
Commit? _merge(Repository repo, GitAuthor author, Commit ours, Commit theirs) {
  final index = Merge.commits(repo: repo, ourCommit: ours, theirCommit: theirs);
  if (index.hasConflicts) return null;

  return _mergeCommit(repo, author, index, ours, theirs, 'Synchronisation');
}

/// Writes the merge commit of [index]. Its working reference is cleared
/// first: a merge left there earlier would refuse the new commit (bug of
/// 18/12/2026, « Appliquer » always failed on Bertrand's phone).
Commit _mergeCommit(
  Repository repo,
  GitAuthor author,
  Index index,
  Commit ours,
  Commit theirs,
  String message,
) {
  if (repo.references.contains(_mergeRef)) {
    Reference.delete(repo: repo, name: _mergeRef);
  }
  final signature = _signature(author);
  final oid = Commit.create(
    repo: repo,
    updateRef: _mergeRef,
    author: signature,
    committer: signature,
    message: message,
    tree: Tree.lookup(repo: repo, oid: index.writeTree(repo)),
    parents: [ours, theirs],
  );
  return Commit.lookup(repo: repo, oid: oid);
}

/// The files changed on both sides when merging [theirs] into [ours].
List<SyncConflict> _conflicts(Repository repo, Commit ours, Commit theirs) {
  final index = Merge.commits(repo: repo, ourCommit: ours, theirCommit: theirs);
  String? text(IndexEntry? entry) => entry == null
      ? null
      : utf8.decode(
          Blob.lookup(repo: repo, oid: entry.oid).contentBytes,
          allowMalformed: true,
        );
  return [
    for (final MapEntry(key: path, value: entry) in index.conflicts.entries)
      SyncConflict(path, local: text(entry.our), remote: text(entry.their)),
  ]..sort((a, b) => a.path.compareTo(b.path));
}

void _resolve(
  String path,
  GitAuthor author,
  Map<String, ConflictChoice> choices,
  String message,
) {
  final repo = Repository.open(path);
  try {
    final branch = _remoteBranch(repo);
    final ours = _localCommit(repo);
    if (branch == null || ours == null) {
      throw const GitFailure('nothing to resolve');
    }
    final theirs = Commit.lookup(
      repo: repo,
      oid: Reference.lookup(repo: repo, name: '$_trackingPrefix$branch').target,
    );
    final index = Merge.commits(
      repo: repo,
      ourCommit: ours,
      theirCommit: theirs,
    );
    final conflicts = index.conflicts;
    if (!_sameKeys(conflicts.keys, choices.keys)) {
      throw const ConflictsChanged();
    }
    for (final MapEntry(key: file, value: entry) in conflicts.entries) {
      final local = entry.our, remote = entry.their;
      entry.remove();
      final kept = switch (choices[file]!) {
        ConflictChoice.local => [local],
        ConflictChoice.remote => [remote],
        ConflictChoice.both => [local, remote],
      };
      for (final (i, version) in kept.indexed) {
        if (version == null) continue;
        if (i == 1 && local != null) version.path = _freeName(index, file);
        _stageZero(version);
        index.add(version);
        _keepFiles(repo, index, version, [ours, theirs]);
      }
    }
    if (index.hasConflicts) throw const GitFailure('conflicts left');

    _moveTo(repo, _mergeCommit(repo, author, index, ours, theirs, message));
  } finally {
    repo.free();
  }
}

/// Puts back in [index] the images and voice notes that the kept [note] uses
/// and that one device had deleted: they are still in one of the [sides].
void _keepFiles(
  Repository repo,
  Index index,
  IndexEntry note,
  List<Commit> sides,
) {
  final text = utf8.decode(
    Blob.lookup(repo: repo, oid: note.oid).contentBytes,
    allowMalformed: true,
  );
  final files = {
    for (final file in NoteFiles.referencedIn(text)) ...[
      file,
      if (file.startsWith('${NoteVoices.folder}/'))
        NoteVoices.transcriptPath(file),
    ],
  };
  if (files.every(index.find)) return;
  for (final side in sides) {
    final tree = Index.newInMemory()..readTree(side.tree);
    for (final file in files) {
      if (!index.find(file) && tree.find(file)) index.add(tree[file]);
    }
  }
}

bool _sameKeys(Iterable<String> a, Iterable<String> b) =>
    a.length == b.length && a.toSet().containsAll(b);

/// `note_1.md`, `note_2.md`…: the first name that [index] does not hold.
String _freeName(Index index, String file) {
  final extension = p.extension(file);
  final stem = file.substring(0, file.length - extension.length);
  for (var n = 1; ; n++) {
    final name = '${stem}_$n$extension';
    if (!index.find(name)) return name;
  }
}

/// A conflict entry carries its stage (1 to 3) in its flags; the resolved
/// file goes back to stage 0.
void _stageZero(IndexEntry entry) {
  // ignore: invalid_use_of_internal_member
  final raw = entry.pointer.ref;
  raw.flags = raw.flags & ~_stageMask;
}

const _stageMask = 0x3000;

/// Updates the files first, then the branch. The safe checkout refuses to
/// overwrite a file with unsaved changes, and the branch then stays in place.
void _moveTo(Repository repo, Commit commit) {
  Checkout.commit(repo: repo, commit: commit);
  Reference.setTarget(repo: repo, name: _localRef, target: commit.oid);
}

Signature _signature(GitAuthor author) =>
    Signature.create(name: author.name, email: author.email);
