// Synchronisation hebdomadaire des forks (demande de Bertrand du
// 22/12/2026) : seule une version stable publiée depuis au moins 10 jours
// peut être utilisée.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

import '../../tool/forks/fork_mirror.dart';
import '../../tool/forks/forks.dart';

final _now = DateTime.utc(2026, 12, 22, 12);

PublishedVersion _version(
  String version, {
  Duration age = const Duration(days: 30),
  bool retracted = false,
  String? dart,
  String? flutter,
}) => PublishedVersion(
  version: version,
  published: _now.subtract(age),
  archiveUrl: '',
  archiveSha256: '',
  retracted: retracted,
  minimumDart: dart,
  minimumFlutter: flutter,
);

Selection _select(
  List<PublishedVersion> versions, {
  String current = '1.0.0',
}) => selectVersion(
  versions,
  current: current,
  now: _now,
  dartVersion: '3.14.3',
  flutterVersion: '3.50.3',
);

void main() {
  group('règle des 10 jours', () {
    test('une version publiée depuis moins de 10 jours est refusée', () {
      final (:chosen, :skipped) = _select([
        _version('1.1.0', age: const Duration(days: 10, seconds: -1)),
      ]);
      expect(chosen, isNull);
      expect(skipped['1.1.0'], contains('utilisable le 22/12/2026'));
    });

    test('une version publiée depuis 10 jours exactement est acceptée', () {
      final selection = _select([
        _version('1.1.0', age: const Duration(days: 10)),
      ]);
      expect(selection.chosen?.version, '1.1.0');
    });

    test('la plus récente des versions assez anciennes est choisie', () {
      final (:chosen, :skipped) = _select([
        _version('1.1.0'),
        _version('1.10.0', age: const Duration(days: 12)),
        _version('1.9.0'),
        _version('1.11.0', age: const Duration(days: 2)),
      ]);
      expect(chosen?.version, '1.10.0');
      expect(skipped.keys, ['1.11.0']);
    });

    test('une préversion ou une version retirée est refusée', () {
      final (:chosen, :skipped) = _select([
        _version('2.0.0-beta.1'),
        _version('1.2.0', retracted: true),
      ]);
      expect(chosen, isNull);
      expect(skipped, {
        '2.0.0-beta.1': 'version non stable',
        '1.2.0': 'retirée de pub.dev par ses auteurs',
      });
    });

    test('jamais de retour à une version antérieure', () {
      expect(_select([_version('0.9.0'), _version('1.0.0')]).chosen, isNull);
    });

    test('une version qui demande un Dart ou un Flutter plus récent est '
        'laissée de côté', () {
      final (:chosen, :skipped) = _select([
        _version('1.1.0', dart: '3.14.0', flutter: '3.50.0'),
        _version('1.2.0', dart: '3.15.0'),
        _version('1.3.0', flutter: '3.60.0'),
      ]);
      expect(chosen?.version, '1.1.0');
      expect(skipped.keys, ['1.3.0', '1.2.0']);
    });

    test('une version absente de pub.dev est refusée', () {
      expect(refusalOf(null, _now), 'absente de pub.dev');
    });
  });

  test("l'ordre des versions est celui de pub", () {
    const ordered = [
      '1.0.0-alpha',
      '1.0.0-alpha.2',
      '1.0.0-alpha.10',
      '1.0.0-beta',
      '1.0.0',
      '1.0.0+1',
      '1.0.0+2',
      '1.0.2',
      '1.0.10',
    ];
    final shuffled = [...ordered.reversed]..sort(compareVersions);
    expect(shuffled, ordered);
  });

  test("les données de l'API de pub.dev sont lues", () {
    final version = PublishedVersion.fromJson({
      'version': '2.1.7',
      'retracted': true,
      'pubspec': {
        'environment': {'sdk': '^3.13.0', 'flutter': '>=3.47.0 <4.0.0'},
      },
      'archive_url': 'https://pub.dev/api/archives/a-2.1.7.tar.gz',
      'archive_sha256': 'abc',
      'published': '2026-12-17T20:41:03.123Z',
    });
    expect(version.published.isUtc, isTrue);
    expect(version.retracted, isTrue);
    expect(version.minimumDart, '3.13.0');
    expect(version.minimumFlutter, '3.47.0');
  });

  group('pubspec.yaml du projet', () {
    final text = File('pubspec.yaml').readAsStringSync();
    final pins = readPins(text);

    test('chaque fork a son dépôt source dans tool/forks/sources.yaml', () {
      final sources = loadYaml(
        File('tool/forks/sources.yaml').readAsStringSync(),
      ) as YamlMap;
      expect(sources.keys.toSet(), pins.map((p) => p.fork).toSet());
    });

    test('chaque dépendance peut être mise à jour, sans toucher au reste', () {
      final commit = 'a' * 40;
      for (final pin in pins) {
        final updated = updatePin(text, pin, version: '99.0.0', commit: commit);
        final after = readPins(updated).firstWhere((p) => p.name == pin.name);
        expect(after.version, '99.0.0', reason: pin.name);
        expect(after.commit, commit, reason: pin.name);
        final before = text.split('\n');
        final lines = updated.split('\n');
        expect(lines, hasLength(before.length));
        expect(
          [
            for (final (i, line) in lines.indexed)
              if (line != before[i]) i,
          ],
          hasLength(2),
          reason: pin.name,
        );
      }
    });
  });

  test('les paquets changés, directs ou transitifs, sont repérés', () {
    String lock(Map<String, String> packages) =>
        'packages:\n'
        '  flutter:\n    source: sdk\n    version: "0.0.0"\n'
        '${[for (final e in packages.entries) '  ${e.key}:\n    source: hosted\n    version: "${e.value}"\n'].join()}';
    expect(
      changedPackages(
        lock({'a': '1.0.0', 'b': '1.0.0', 'c': '1.0.0'}),
        lock({'a': '1.0.0', 'b': '1.0.1', 'd': '2.0.0'}),
      ),
      {'b': '1.0.1', 'd': '2.0.0'},
    );
  });

  group('avance du fork', () {
    late Directory root;
    late Directory source;
    late Directory fork;
    late Directory archive;

    String git(Directory directory, List<String> args) {
      final result = Process.runSync('git', [
        '-c',
        'user.name=Test',
        '-c',
        'user.email=test@example.invalid',
        '-c',
        'commit.gpgsign=false',
        ...args,
      ], workingDirectory: directory.path);
      expect(result.exitCode, 0, reason: '$args : ${result.stderr}');
      return (result.stdout as String).trim();
    }

    String commit(String content) {
      File('${source.path}/lib/a.dart').writeAsStringSync(content);
      git(source, ['add', '.']);
      git(source, ['commit', '--quiet', '--allow-empty', '-m', content]);
      return git(source, ['rev-parse', 'HEAD']);
    }

    void publish(String content) =>
        File('${archive.path}/lib/a.dart').writeAsStringSync(content);

    ForkMirror clone() => ForkMirror.clone(
      Directory('${root.path}/mirror.git'),
      source: source.path,
      fork: fork.path,
    );

    setUp(() {
      root = Directory.systemTemp.createTempSync('notium-fork-test-');
      source = Directory('${root.path}/source');
      fork = Directory('${root.path}/fork.git');
      archive = Directory('${root.path}/archive');
      for (final directory in [source, archive]) {
        Directory('${directory.path}/lib').createSync(recursive: true);
      }
      git(root, [
        'init',
        '--quiet',
        '--object-format=sha1',
        '--initial-branch=main',
        source.path,
      ]);
      commit('v1');
      git(root, ['clone', '--quiet', '--bare', source.path, fork.path]);
    });

    tearDown(() => root.deleteSync(recursive: true));

    test("le fork avance jusqu'à la version retenue, pas au-delà", () {
      final v2 = commit('v2');
      git(source, ['tag', 'v2.0.0']);
      commit('travail en cours');
      publish('v2');

      final mirror = clone();
      expect(mirror.commitOf(archive, '', '2.0.0'), v2);
      expect(
        mirror.bringToFork(v2, tag: 'notium/a-2.0.0', push: true),
        'avance de main',
      );
      expect(git(fork, ['rev-parse', 'main']), v2);
      expect(
        mirror.bringToFork(v2, tag: 'notium/a-2.0.0', push: true),
        'déjà à jour',
      );
    });

    test('sans push, le fork ne change pas', () {
      final before = git(fork, ['rev-parse', 'main']);
      final v2 = commit('v2');
      clone().bringToFork(v2, tag: 'notium/a-2.0.0', push: false);
      expect(git(fork, ['rev-parse', 'main']), before);
    });

    test('un tag déplacé vers un autre contenu que la version publiée est '
        'ignoré', () {
      final v2 = commit('v2');
      commit('code malveillant');
      git(source, ['tag', 'v2.0.0']);
      publish('v2');
      expect(clone().commitOf(archive, '', '2.0.0'), v2);
    });

    test('une version publiée dont le contenu est absent de la source est '
        'refusée', () {
      commit('v2');
      git(source, ['tag', 'v2.0.0']);
      publish('code malveillant');
      expect(
        () => clone().commitOf(archive, '', '2.0.0'),
        throwsA(isA<SyncAnomaly>()),
      );
    });

    test('un paquet publié avec des fins de ligne Windows est reconnu', () {
      final v2 = commit('a\nb\n');
      publish('a\r\nb\r\n');
      expect(clone().commitOf(archive, '', '2.0.0'), v2);
    });

    test("un commit hors de la branche principale est gardé par un tag", () {
      git(source, ['checkout', '--quiet', '-b', 'release']);
      final release = commit('v1.0.1');
      git(source, ['checkout', '--quiet', 'main']);
      commit('v2');
      git(fork, ['fetch', '--quiet', source.path, 'main:main']);
      expect(
        clone().bringToFork(release, tag: 'notium/a-1.0.1', push: true),
        'ajout du tag notium/a-1.0.1',
      );
      expect(git(fork, ['rev-parse', 'notium/a-1.0.1']), release);
    });

    test("si la source a réécrit son historique, le fork n'est pas touché", () {
      final before = git(fork, ['rev-parse', 'main']);
      git(source, ['checkout', '--quiet', '--orphan', 'autre']);
      final rewritten = commit('v2');
      git(source, ['branch', '--quiet', '-M', 'main']);
      expect(
        () => clone().bringToFork(rewritten, tag: 'notium/a-2.0.0', push: true),
        throwsA(isA<SyncAnomaly>()),
      );
      expect(git(fork, ['rev-parse', 'main']), before);
      expect(git(fork, ['tag']), isEmpty);
    });
  });
}
