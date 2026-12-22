// Copie locale d'une source et de son fork : recherche du commit publié et
// avance du fork. Utilisée par `tool/sync_forks.dart`.

import 'dart:io';

import 'forks.dart';

/// Copie locale d'un dépôt source, sans le contenu des fichiers (téléchargé
/// au besoin), avec les branches du fork sous `refs/fork/`.
class ForkMirror {
  ForkMirror._(this.directory, this.fork);

  factory ForkMirror.clone(
    Directory directory, {
    required String source,
    required String fork,
  }) {
    runCommand('git', [
      'clone',
      '--quiet',
      '--bare',
      '--filter=blob:none',
      source,
      directory.path,
    ]);
    final mirror = ForkMirror._(directory, fork);
    mirror._fetchFork();
    return mirror;
  }

  final Directory directory;
  final String fork;

  String _git(List<String> args) =>
      runCommand('git', args, workingDirectory: directory.path);

  void _fetchFork() => _git([
    'fetch',
    '--quiet',
    '--no-tags',
    '--prune',
    fork,
    '+refs/heads/*:refs/fork/heads/*',
    '+refs/tags/*:refs/fork/tags/*',
  ]);

  bool _isAncestor(String ancestor, String descendant) =>
      Process.runSync('git', [
        'merge-base',
        '--is-ancestor',
        ancestor,
        descendant,
      ], workingDirectory: directory.path).exitCode ==
      0;

  /// Commit de la source dont le dossier [path] a le contenu de l'archive
  /// publiée [archive] : celui d'un tag de la version, sinon le plus ancien de
  /// la branche principale, sinon le plus ancien des autres branches.
  String commitOf(Directory archive, String path, String version) {
    final published = _hashes(archive);
    final unixPublished = _hashes(archive, unixLineEndings: true);
    final tags = _git(['tag', '--list', '*$version']).lines;
    List<String> history(List<String> revisions) => _git([
      'log',
      ...revisions,
      '--max-count=500',
      '--reverse',
      '--format=%H',
      '--',
      path.isEmpty ? '.' : path,
    ]).lines;
    final candidates = {
      ...tags,
      ...history(['HEAD']),
      ...history(['--branches', '--tags']),
    };
    for (final candidate in candidates) {
      final commit = _git(['rev-parse', '$candidate^{commit}']).trim();
      final committed = _tree(commit, path);
      for (final files in [published, unixPublished]) {
        if (unexpectedDifferences(
          published: files,
          committed: committed,
        ).isEmpty) {
          return commit;
        }
      }
    }
    throw const SyncAnomaly(
      "aucun commit de la source n'a le contenu publié sur pub.dev",
    );
  }

  /// Empreinte Git de chaque fichier de [root]. Avec [unixLineEndings], les
  /// fins de ligne Windows sont d'abord converties, comme le fait Git pour un
  /// paquet publié depuis Windows.
  Map<String, String> _hashes(Directory root, {bool unixLineEndings = false}) {
    final result = <String, String>{};
    final files = root.listSync(recursive: true).whereType<File>().toList();
    final paths = StringBuffer();
    for (final file in files) {
      if (unixLineEndings) {
        final bytes = file.readAsBytesSync();
        file.writeAsBytesSync([
          for (final (i, byte) in bytes.indexed)
            if (byte != 13 || i + 1 == bytes.length || bytes[i + 1] != 10) byte,
        ]);
      }
      paths.writeln(file.path);
    }
    final list = File('${root.path}.files')
      ..writeAsStringSync(paths.toString());
    // Dans la copie de la source : le dépôt de Notium est au format SHA-256,
    // Git y calculerait d'autres empreintes.
    final hashes = runCommand('sh', [
      '-c',
      r'git hash-object --no-filters --stdin-paths < "$1"',
      'sh',
      list.path,
    ], workingDirectory: directory.path).lines;
    for (final (i, file) in files.indexed) {
      result[file.path.substring(root.path.length + 1)] = hashes[i];
    }
    return result;
  }

  Map<String, String> _tree(String commit, String path) {
    final result = Process.runSync('git', [
      'ls-tree',
      '-r',
      '-z',
      '$commit:$path',
    ], workingDirectory: directory.path);
    // Le dossier n'existe pas dans ce commit : aucun fichier.
    if (result.exitCode != 0) return const {};
    return {
      for (final entry in (result.stdout as String).split('\u0000'))
        if (entry.isNotEmpty)
          entry.substring(entry.indexOf('\t') + 1): entry.split(
            RegExp(r'\s'),
          )[2],
    };
  }

  /// Rend [commit] accessible dans le fork : par sa branche principale si
  /// elle peut avancer jusque-là, sinon par un tag. N'écrit que si [push].
  String bringToFork(String commit, {required String tag, required bool push}) {
    final branch = RegExp(r'^ref: refs/heads/(\S+)\s+HEAD')
        .firstMatch(_git(['ls-remote', '--symref', fork, 'HEAD']))![1]!;
    final head = 'refs/fork/heads/$branch';
    if (!_isAncestor(head, 'HEAD')) {
      throw SyncAnomaly(
        'la branche $branch du fork ne fait plus partie de la source '
        '(historique réécrit ?)',
      );
    }
    final refs = _git(['for-each-ref', '--format=%(refname)', 'refs/fork/'])
        .lines;
    if (refs.any((ref) => _isAncestor(commit, ref))) return 'déjà à jour';

    final advances = _isAncestor(head, commit);
    final target = advances ? 'refs/heads/$branch' : 'refs/tags/$tag';
    if (push) {
      // Sans --force : un fork n'est jamais réécrit.
      _git(['push', '--quiet', fork, '$commit:$target']);
      _fetchFork();
    }
    return advances ? 'avance de $branch' : 'ajout du tag $tag';
  }
}

extension on String {
  List<String> get lines =>
      split('\n').where((line) => line.isNotEmpty).toList();
}

/// Anomalie qui laisse une dépendance en l'état et demande un avis humain.
class SyncAnomaly implements Exception {
  const SyncAnomaly(this.message);
  final String message;
}

/// Lance [command] et retourne sa sortie ; un échec est une [SyncAnomaly].
String runCommand(
  String command,
  List<String> args, {
  String? workingDirectory,
}) {
  final result = Process.runSync(
    command,
    args,
    workingDirectory: workingDirectory,
  );
  if (result.exitCode != 0) {
    throw SyncAnomaly(
      'échec de « $command ${args.first} » : '
      '${(result.stderr as String).trim()}',
    );
  }
  return result.stdout as String;
}
