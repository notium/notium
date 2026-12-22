// Synchronise les forks des dépendances avec leur source (demande de
// Bertrand du 22/12/2026), une fois par semaine.
//
// Usage, à la racine du dépôt :
//
//   dart run tool/sync_forks.dart            # rapport seul, ne change rien
//   dart run tool/sync_forks.dart --apply    # avance les forks et le pubspec
//   dart run tool/sync_forks.dart --simulate-date=2027-01-15   # rapport seul
//
// Pour chaque dépendance prise dans un fork :
//
// 1. choix de la version stable la plus récente publiée sur pub.dev depuis
//    au moins 10 jours ;
// 2. recherche, dans le dépôt source (tool/forks/sources.yaml), du commit
//    dont le contenu est celui de l'archive publiée. Un tag ne suffit pas :
//    il peut être déplacé et sa date falsifiée ;
// 3. avance du fork jusqu'à ce commit, sans jamais réécrire son historique ;
// 4. mise à jour de la version et du commit dans pubspec.yaml.
//
// Le fork ne reçoit donc rien de plus récent que la version retenue. Toute
// anomalie laisse la dépendance en l'état et donne un code de sortie 1.

import 'dart:io';

import 'package:yaml/yaml.dart';

import 'forks/fork_mirror.dart';
import 'forks/forks.dart';
import 'forks/pub_dev.dart';

const _simulate = '--simulate-date=';

Future<void> main(List<String> args) async {
  final apply = args.contains('--apply');
  final simulated = args
      .where((a) => a.startsWith(_simulate))
      .map((a) => DateTime.parse(a.substring(_simulate.length)))
      .firstOrNull;
  final known = args.every((a) => a == '--apply' || a.startsWith(_simulate));
  if (!known || (apply && simulated != null)) {
    stderr.writeln(
      'Usage : dart run tool/sync_forks.dart '
      '[--apply | ${_simulate}AAAA-MM-JJ]',
    );
    exitCode = 2;
    return;
  }

  final work = Directory.systemTemp.createTempSync('notium-forks-');
  final pubDev = PubDev();
  try {
    final sync = _Sync(
      now: simulated ?? DateTime.now(),
      apply: apply,
      work: work,
      pubDev: pubDev,
    );
    await sync.run();
    if (sync.anomalies.isNotEmpty) exitCode = 1;
  } finally {
    pubDev.close();
    work.deleteSync(recursive: true);
  }
}

class _Sync {
  _Sync({
    required this.now,
    required this.apply,
    required this.work,
    required this.pubDev,
  });

  final DateTime now;
  final bool apply;
  final Directory work;
  final PubDev pubDev;

  final pubspec = File('pubspec.yaml');
  final anomalies = <String>[];
  final _mirrors = <String, ForkMirror>{};
  final _sources =
      loadYaml(File('tool/forks/sources.yaml').readAsStringSync()) as YamlMap;

  Future<void> run() async {
    final text = pubspec.readAsStringSync();
    final environment = (loadYaml(text) as YamlMap)['environment'] as YamlMap;
    final pins = readPins(text);
    final published = await Future.wait([
      for (final pin in pins) pubDev.versionsOf(pin.name),
    ]);

    final updates = <String>[];
    final waiting = <String>[];
    for (final (i, pin) in pins.indexed) {
      final current = published[i]
          .where((v) => v.version == pin.version)
          .firstOrNull;
      final refusal = refusalOf(current, now);
      if (refusal != null) {
        anomalies.add('${pin.name} ${pin.version}, déjà utilisée : $refusal');
      }

      final (:chosen, :skipped) = selectVersion(
        published[i],
        current: pin.version,
        now: now,
        dartVersion: lowerBound(environment['sdk'].toString())!,
        flutterVersion: lowerBound(environment['flutter'].toString())!,
      );
      for (final MapEntry(:key, :value) in skipped.entries) {
        waiting.add('${pin.name} $key : $value');
      }
      if (chosen == null) continue;

      try {
        final (commit, forkChange) = await _update(pin, chosen);
        updates.add(
          '| ${pin.name} | ${pin.version} | ${chosen.version} '
          '| ${chosen.published.toIso8601String().substring(0, 10)} '
          '(${chosen.ageAt(now).inDays} j) '
          '| ${_sources[pin.fork]}/compare/${pin.commit}...$commit '
          '| $forkChange |',
        );
      } on SyncAnomaly catch (e) {
        anomalies.add('${pin.name} ${chosen.version} : ${e.message}');
      }
    }
    _report(pins.length, updates, waiting);
  }

  /// Trouve le commit de [version] et, avec `--apply`, avance le fork puis
  /// le pubspec. Retourne le commit et ce qui change dans le fork.
  Future<(String, String)> _update(
    ForkPin pin,
    PublishedVersion version,
  ) async {
    final source = _sources[pin.fork] as String?;
    if (source == null) {
      throw SyncAnomaly('source de ${pin.fork} absente de sources.yaml');
    }
    final mirror = _mirrors[pin.fork] ??= ForkMirror.clone(
      Directory('${work.path}/${pin.fork}.git'),
      source: source,
      fork: '$forkOwner${pin.fork}',
    );
    final archive = await _download(pin.name, version);
    final commit = mirror.commitOf(archive, pin.path, version.version);
    final forkChange = mirror.bringToFork(
      commit,
      tag: 'notium/${pin.name}-${version.version}',
      push: apply,
    );
    if (apply) {
      pubspec.writeAsStringSync(
        updatePin(
          pubspec.readAsStringSync(),
          pin,
          version: version.version,
          commit: commit,
        ),
      );
    }
    return (commit, forkChange);
  }

  /// Télécharge l'archive publiée, contrôle son empreinte et l'ouvre.
  Future<Directory> _download(String name, PublishedVersion version) async {
    final file = File('${work.path}/$name.tar.gz')
      ..writeAsBytesSync(await pubDev.download(version.archiveUrl));
    final sha256 = runCommand('sha256sum', [file.path]).split(' ').first;
    if (sha256 != version.archiveSha256) {
      throw const SyncAnomaly("empreinte de l'archive différente de pub.dev");
    }
    final directory = Directory('${work.path}/$name')..createSync();
    runCommand('tar', ['-xzf', file.path, '-C', directory.path]);
    return directory;
  }

  void _report(int count, List<String> updates, List<String> waiting) {
    void section(String title, List<String> lines) {
      if (lines.isEmpty) return;
      stdout.writeln('\n## $title\n');
      lines.forEach(stdout.writeln);
    }

    stdout.writeln(
      '$count dépendances contrôlées, ${updates.length} à mettre à jour.',
    );
    section(apply ? 'Mises à jour faites' : 'Mises à jour possibles', [
      if (updates.isNotEmpty) ...[
        '| Paquet | Avant | Après | Publiée le | Changements | Fork |',
        '|---|---|---|---|---|---|',
        ...updates,
      ],
    ]);
    section('Versions laissées de côté', [for (final w in waiting) '- $w']);
    section('Anomalies', [for (final a in anomalies) '- $a']);
  }
}
