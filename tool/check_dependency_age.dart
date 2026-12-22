// Vérifie que chaque dépendance ajoutée ou mise à jour, directe ou
// transitive, est une version stable publiée depuis au moins 10 jours
// (demande de Bertrand du 22/12/2026).
//
// Usage, à la racine du dépôt, après `flutter pub get` :
//
//   dart run tool/check_dependency_age.dart [référence]
//
// Compare pubspec.lock à celui de la référence Git (origin/main par défaut).
// Lancé par la CI sur chaque pull request.

import 'dart:io';

import 'forks/forks.dart';
import 'forks/pub_dev.dart';

Future<void> main(List<String> args) async {
  final reference = args.isEmpty ? 'origin/main' : args.single;
  final base = Process.runSync('git', ['show', '$reference:pubspec.lock']);
  if (base.exitCode != 0) {
    stderr.write(base.stderr);
    exitCode = 2;
    return;
  }
  final changed = changedPackages(
    base.stdout as String,
    File('pubspec.lock').readAsStringSync(),
  );

  final now = DateTime.now();
  final pubDev = PubDev();
  final refused = <String>[];
  try {
    await Future.wait([
      for (final MapEntry(key: name, value: version) in changed.entries)
        pubDev.versionsOf(name).then((versions) {
          final published = versions
              .where((v) => v.version == version)
              .firstOrNull;
          final reason = refusalOf(published, now);
          if (reason != null) refused.add('$name $version : $reason');
        }),
    ]);
  } finally {
    pubDev.close();
  }

  if (refused.isEmpty) {
    stdout.writeln(
      'Dépendances changées depuis $reference : ${changed.length}, '
      'toutes stables et publiées depuis au moins ${minimumAge.inDays} jours.',
    );
    return;
  }
  stderr.writeln(
    'Dépendances refusées (règle des ${minimumAge.inDays} jours) :',
  );
  for (final line in refused..sort()) {
    stderr.writeln('  - $line');
  }
  exitCode = 1;
}
