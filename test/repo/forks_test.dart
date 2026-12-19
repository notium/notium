// Forks des dépendances (consigne de Bertrand du 18/12/2026, CLAUDE.md) :
// chaque dépendance directe est prise dans son fork sous l'organisation
// notium, figé sur un commit, par une surcharge de dependency_overrides.
//
// En cas d'échec après un ajout de dépendance : demander le fork à
// Bertrand, l'inscrire dans dependency_overrides, puis
//   flutter pub get && dart run tool/generate_sbom.dart
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

/// Dépendances directes dont le fork n'existe pas encore sous notium.
/// Chaque entrée dit quel dépôt source attend son fork.
const forksEnAttente = <String, String>{
  // Partage d'une note en PDF (demande de Bertrand du 19/12/2026).
  'pdf': 'https://github.com/DavBfr/dart_pdf',
};

final _commit = RegExp(r'^[0-9a-f]{40}$');

void main() {
  final pubspec = loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
  final lock =
      (loadYaml(File('pubspec.lock').readAsStringSync()) as YamlMap)['packages']
          as YamlMap;
  final overrides = pubspec['dependency_overrides'] as YamlMap;

  Map<String, Object?> directes(String section) => {
    for (final e in (pubspec[section] as YamlMap).entries)
      if (e.value is! YamlMap || (e.value as YamlMap)['sdk'] == null)
        e.key as String: e.value,
  };

  final deps = {...directes('dependencies'), ...directes('dev_dependencies')};

  test('chaque dépendance directe vient de son fork notium, figé sur un '
      'commit', () {
    for (final name in deps.keys) {
      if (forksEnAttente.containsKey(name)) continue;
      final locked = lock[name] as YamlMap;
      expect(locked['source'], 'git', reason: '$name : source');
      final desc = locked['description'] as YamlMap;
      expect(
        desc['url'].toString(),
        startsWith('https://github.com/notium/'),
        reason: '$name : dépôt',
      );
      expect(desc['ref'].toString(), matches(_commit), reason: '$name : ref');
      expect(desc['resolved-ref'], desc['ref'], reason: '$name : commit');
    }
  });

  test('chaque fork est déclaré dans dependency_overrides', () {
    for (final name in deps.keys) {
      if (forksEnAttente.containsKey(name)) continue;
      final override = overrides[name];
      expect(override, isA<YamlMap>(), reason: '$name : surcharge absente');
      final git = (override as YamlMap)['git'] as YamlMap;
      expect(git['ref'].toString(), matches(_commit), reason: name);
    }
    for (final name in overrides.keys) {
      expect(deps, contains(name), reason: '$name surchargé sans être direct');
    }
  });

  test('la version écrite dans le pubspec est celle du commit figé', () {
    for (final e in deps.entries) {
      if (forksEnAttente.containsKey(e.key)) continue;
      expect(
        e.value.toString(),
        (lock[e.key] as YamlMap)['version'].toString(),
        reason: e.key,
      );
    }
  });

  test('les forks en attente restent des dépendances directes', () {
    expect(deps.keys, containsAll(forksEnAttente.keys));
  });
}
