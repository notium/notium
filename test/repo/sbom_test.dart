// SBOM et licences (spécification §9.1) : CA-9.1-1, CA-9.1-2, CA-9.1-3,
// CA-9.1-5, CA-5.4-3.
//
// En cas d'échec après un ajout de dépendance :
//   dart run tool/generate_sbom.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/sbom/sbom.dart';

void main() {
  final sbom = readSbom(File('SBOM.csv'));
  final extras = readSbom(File('tool/sbom/extra_resources.csv'));
  final packages = resolveRuntimePackages(Directory.current);
  final licensesDir = Directory('licenses');

  test('SBOM.csv est trié par nom, sans doublon', () {
    final names = sbom.map((e) => e.name).toList();
    expect(names.toSet().length, names.length);
    expect([...sbom]..sort(compareEntries), orderedEquals(sbom));
  });

  test('CA-9.1-1 : chaque dépendance embarquée a sa ligne complète', () {
    final byName = {for (final e in sbom) e.name: e};
    for (final p in packages) {
      final entry = byName[p.name];
      expect(entry, isNotNull, reason: '${p.name} absent de SBOM.csv');
      expect(entry!.version, p.version, reason: 'version de ${p.name}');
      expect(entry.license, isNotEmpty, reason: 'licence de ${p.name}');
    }
    final expected = {
      ...packages.map((p) => p.name),
      ...extras.map((e) => e.name),
    };
    expect(
      byName.keys.toSet(),
      expected,
      reason: 'SBOM.csv cite une dépendance qui n\'est plus embarquée',
    );
  });

  test('CA-5.4-3 : chaque police embarquée a sa ligne', () {
    final names = sbom.map((e) => e.name).toSet();
    expect(names, containsAll(['IBM Plex Sans', 'IBM Plex Mono']));
  });

  test('CA-9.1-2 : licences citées et fichiers de licences/ correspondent', () {
    final cited = sbom.map((e) => e.license).toSet();
    final files = licensesDir
        .listSync()
        .whereType<File>()
        .map((f) => f.uri.pathSegments.last)
        .where((n) => n.endsWith('.txt'))
        .map((n) => n.substring(0, n.length - 4))
        .toSet();
    expect(files, cited);
  });

  test('CA-9.1-5 : chaque dépendance a sa ligne de droits d\'auteur', () {
    for (final e in sbom) {
      final text = File('${licensesDir.path}/${e.license}.txt')
          .readAsStringSync();
      final split = splitLicenseFile(text);
      expect(
        split.copyrightLines.any((l) => l.startsWith(e.copyrightPrefix)),
        isTrue,
        reason:
            'licenses/${e.license}.txt : ligne "${e.copyrightPrefix}" '
            'manquante',
      );
    }
  });
}
