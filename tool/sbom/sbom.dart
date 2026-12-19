// Outils partagés pour le SBOM (spécification §9.1, D-36, D-37).
//
// Utilisés par `tool/generate_sbom.dart` (génération) et par
// `test/repo/sbom_test.dart` (contrôle automatique, CA-9.1-1 à CA-9.1-5).
//
// Le périmètre est celui des dépendances embarquées dans l'application :
// dépendances de `dependencies` du pubspec et leurs dépendances
// transitives. Les dépendances de développement (`dev_dependencies`) ne sont
// pas livrées et ne figurent donc pas dans le SBOM.

import 'dart:convert';
import 'dart:io';

import 'package:yaml/yaml.dart';

/// En-tête du fichier SBOM.csv.
const sbomHeader = 'name,version,license';

/// Titre de la section des droits d'auteur dans les fichiers de `licenses/`.
const copyrightSectionTitle =
    "Droits d'auteur des dépendances sous cette licence";

/// Séparateur placé autour du titre de section.
const copyrightSectionRule =
    '=============================================================';

/// Licences fixées à la main quand le fichier LICENSE du paquet ne permet pas
/// une détection fiable.
///
/// `sky_engine` est le moteur Flutter : son fichier LICENSE regroupe les
/// mentions de toutes les bibliothèques du moteur (plusieurs licences).
/// L'application embarque ces mentions et les affiche dans l'écran des
/// licences ; le dépôt y renvoie par un fichier dédié.
const licenseOverrides = <String, String>{
  'sky_engine': 'LicenseRef-Flutter-Engine',
};

/// Une ligne du SBOM.
class SbomEntry {
  const SbomEntry(this.name, this.version, this.license);

  final String name;
  final String version;
  final String license;

  String toCsv() => '$name,$version,$license';

  /// Ligne attendue dans la section des droits d'auteur (format D-37).
  String get copyrightPrefix => '$name, version $version :';

  static SbomEntry parse(String line) {
    final parts = line.split(',');
    if (parts.length != 3) {
      throw FormatException('Ligne SBOM invalide : "$line"');
    }
    return SbomEntry(parts[0].trim(), parts[1].trim(), parts[2].trim());
  }
}

/// Paquet Dart résolu, embarqué dans l'application.
class ResolvedPackage {
  const ResolvedPackage({
    required this.name,
    required this.version,
    required this.directory,
    required this.isSdk,
  });

  final String name;
  final String version;
  final Directory directory;
  final bool isSdk;

  /// Fichier de licence du paquet. Pour un paquet du SDK Flutter sans
  /// fichier propre, celui du SDK (dossiers parents).
  File? get licenseFile {
    var dir = directory;
    for (var depth = 0; depth < (isSdk ? 3 : 1); depth++) {
      final found = _licenseIn(dir);
      if (found != null) return found;
      dir = dir.parent;
    }
    return null;
  }

  static File? _licenseIn(Directory directory) {
    if (!directory.existsSync()) return null;
    for (final entity in directory.listSync()) {
      if (entity is! File) continue;
      final base = entity.uri.pathSegments.last.toLowerCase();
      if (base == 'license' ||
          base == 'license.txt' ||
          base == 'license.md' ||
          base == 'licence') {
        return entity;
      }
    }
    return null;
  }
}

/// Lit `SBOM.csv`.
List<SbomEntry> readSbom(File file) {
  final lines = const LineSplitter()
      .convert(file.readAsStringSync())
      .where((l) => l.trim().isNotEmpty)
      .toList();
  if (lines.isEmpty || lines.first.trim() != sbomHeader) {
    throw FormatException('En-tête attendu : "$sbomHeader"');
  }
  return lines.skip(1).map(SbomEntry.parse).toList();
}

/// Écrit `SBOM.csv`, trié par nom (insensible à la casse), en UTF-8.
void writeSbom(File file, List<SbomEntry> entries) {
  final sorted = [...entries]..sort(compareEntries);
  final buffer = StringBuffer()..writeln(sbomHeader);
  for (final e in sorted) {
    buffer.writeln(e.toCsv());
  }
  file.writeAsStringSync(buffer.toString());
}

int compareEntries(SbomEntry a, SbomEntry b) {
  final byName = a.name.toLowerCase().compareTo(b.name.toLowerCase());
  return byName != 0 ? byName : a.name.compareTo(b.name);
}

/// Résout les paquets embarqués à partir de `.dart_tool/package_config.json`
/// (chemins), de `pubspec.lock` (versions) et des pubspec de chaque paquet
/// (graphe des dépendances, hors dépendances de développement).
List<ResolvedPackage> resolveRuntimePackages(Directory project) {
  final config = jsonDecode(
    File('${project.path}/.dart_tool/package_config.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  final configDir = Directory('${project.path}/.dart_tool');
  final roots = <String, Directory>{};
  for (final p in (config['packages'] as List).cast<Map<String, dynamic>>()) {
    final uri = configDir.uri.resolve(p['rootUri'] as String);
    roots[p['name'] as String] = Directory.fromUri(uri);
  }

  final rootPubspec = loadYaml(
    File('${project.path}/pubspec.yaml').readAsStringSync(),
  ) as YamlMap;
  final rootName = rootPubspec['name'] as String;
  final flutterVersion = (rootPubspec['environment'] as YamlMap)['flutter']
      .toString();

  final lock = loadYaml(
    File('${project.path}/pubspec.lock').readAsStringSync(),
  ) as YamlMap;
  final lockPackages = lock['packages'] as YamlMap;

  List<String> depsOf(String name) {
    final dir = roots[name];
    if (dir == null) return const [];
    final pubspec = File('${dir.path}/pubspec.yaml');
    if (!pubspec.existsSync()) return const [];
    final yaml = loadYaml(pubspec.readAsStringSync());
    if (yaml is! YamlMap) return const [];
    final deps = yaml['dependencies'];
    if (deps is! YamlMap) return const [];
    return deps.keys.cast<String>().where(roots.containsKey).toList();
  }

  final seen = <String>{};
  final stack = [...depsOf(rootName)];
  while (stack.isNotEmpty) {
    final name = stack.removeLast();
    if (name == rootName || !seen.add(name)) continue;
    stack.addAll(depsOf(name));
  }

  final result = <ResolvedPackage>[];
  for (final name in seen) {
    final locked = lockPackages[name] as YamlMap?;
    final source = locked?['source']?.toString() ?? 'sdk';
    final isSdk = source == 'sdk';
    final String version;
    if (isSdk) {
      version = flutterVersion;
    } else if (source == 'git') {
      // Paquet pris dans un fork (dépendances directes) : version publiée
      // et commit figé, par exemple « 2.9.0@87f42fa… ».
      final desc = locked!['description'] as YamlMap;
      version = '${locked['version']}@${desc['resolved-ref']}';
    } else {
      version = locked!['version'].toString();
    }
    result.add(
      ResolvedPackage(
        name: name,
        version: version,
        directory: roots[name]!,
        isSdk: isSdk,
      ),
    );
  }
  result.sort((a, b) => a.name.compareTo(b.name));
  return result;
}

/// Détecte l'identifiant SPDX à partir du texte d'un fichier de licence.
///
/// Retourne `null` si la licence n'est pas reconnue : elle doit alors être
/// revue à la main (spécification §9.1, CA-9.1-4).
String? detectSpdx(String text) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ');
  if (t.contains('Apache License') && t.contains('Version 2.0')) {
    return 'Apache-2.0';
  }
  if (t.contains('Permission is hereby granted, free of charge')) {
    return 'MIT';
  }
  if (t.contains('Redistribution and use in source and binary forms')) {
    final hasEndorse = t.contains('endorse or promote products');
    return hasEndorse ? 'BSD-3-Clause' : 'BSD-2-Clause';
  }
  return null;
}

/// Licence d'un paquet résolu (identifiant SPDX), ou `null` si inconnue.
String? licenseOf(ResolvedPackage p) {
  final override = licenseOverrides[p.name];
  if (override != null) return override;
  final file = p.licenseFile;
  if (file == null) return null;
  return detectSpdx(file.readAsStringSync());
}

/// Mentions de droits d'auteur fixées à la main.
const copyrightOverrides = <String, List<String>>{
  'sky_engine': [
    'mentions de chaque bibliothèque du moteur dans le fichier LICENSE '
        'du paquet sky_engine (voir le texte ci-dessus)',
  ],
};

/// Lignes de droits d'auteur d'un paquet : celles de son fichier de licence,
/// à défaut celles de l'en-tête de sa bibliothèque principale
/// (`lib/<nom>.dart`).
List<String> copyrightLinesOf(ResolvedPackage p) {
  final override = copyrightOverrides[p.name];
  if (override != null) return override;
  final fromLicense = _copyrightLines(p.licenseFile);
  if (fromLicense.isNotEmpty) return fromLicense;
  final mainLib = File('${p.directory.path}/lib/${p.name}.dart');
  return _copyrightLines(mainLib.existsSync() ? mainLib : null)
      .map((l) => l.replaceFirst(RegExp(r'^//+\s*'), ''))
      .take(1)
      .toList();
}

List<String> _copyrightLines(File? file) {
  if (file == null) return const [];
  final lines = <String>[];
  for (final raw in const LineSplitter().convert(file.readAsStringSync())) {
    final line = raw.trim().replaceFirst(RegExp(r'^//+\s*'), '');
    if (RegExp(r'^Copyright\b', caseSensitive: false).hasMatch(line) &&
        !line.toLowerCase().contains('copyright notice') &&
        !line.toLowerCase().contains('copyright holders') &&
        !line.toLowerCase().contains('copyright owner') &&
        !line.toLowerCase().contains('copyright license') &&
        !line.toLowerCase().contains('copyright statement')) {
      lines.add(line);
    }
    if (lines.length >= 5) break;
  }
  return lines;
}

/// Sépare un fichier de `licenses/` en texte standard et lignes de droits
/// d'auteur.
({String standardText, List<String> copyrightLines}) splitLicenseFile(
  String content,
) {
  final marker = content.indexOf(copyrightSectionTitle);
  if (marker < 0) {
    return (standardText: content.trimRight(), copyrightLines: const []);
  }
  final ruleBefore = content.lastIndexOf(copyrightSectionRule, marker);
  final standard = content
      .substring(0, ruleBefore < 0 ? marker : ruleBefore)
      .trimRight();
  final afterTitle = content.indexOf('\n', marker);
  var rest = afterTitle < 0 ? '' : content.substring(afterTitle + 1);
  if (rest.startsWith(copyrightSectionRule)) {
    rest = rest.substring(copyrightSectionRule.length);
  }
  final lines = const LineSplitter()
      .convert(rest)
      .map((l) => l.trimRight())
      .where((l) => l.trim().isNotEmpty)
      .toList();
  return (standardText: standard, copyrightLines: lines);
}

/// Recompose un fichier de `licenses/`.
String joinLicenseFile(String standardText, List<String> copyrightLines) {
  final b = StringBuffer()
    ..writeln(standardText.trimRight())
    ..writeln()
    ..writeln()
    ..writeln(copyrightSectionRule)
    ..writeln(copyrightSectionTitle)
    ..writeln(copyrightSectionRule)
    ..writeln();
  for (final l in copyrightLines) {
    b.writeln(l);
  }
  return b.toString();
}

/// Retire les lignes de droits d'auteur d'un texte de licence de paquet pour
/// en garder le texte standard.
String stripCopyrightLines(String text) {
  final lines = const LineSplitter()
      .convert(text)
      .where((l) => !RegExp(r'^\s*Copyright\b').hasMatch(l))
      .toList();
  while (lines.isNotEmpty && lines.first.trim().isEmpty) {
    lines.removeAt(0);
  }
  return lines.join('\n').trimRight();
}
