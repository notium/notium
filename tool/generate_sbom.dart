// Régénère SBOM.csv et les sections de droits d'auteur de licenses/.
//
// Usage, à la racine du dépôt, après `flutter pub get` :
//
//   dart run tool/generate_sbom.dart
//
// - Les paquets Dart embarqués (dépendances hors développement, directes et
//   transitives) sont lus dans le fichier de verrouillage.
// - Les ressources tierces qui ne sont pas des paquets (polices…) sont
//   listées à la main dans tool/sbom/extra_resources.csv.
// - Le texte standard de chaque licence déjà présente dans licenses/ est
//   conservé ; seule la section des droits d'auteur est réécrite.
//   Les lignes des ressources de extra_resources.csv sont conservées telles
//   quelles : elles se mettent à jour à la main.
//
// Toute licence non reconnue arrête le script : elle doit être revue avant
// l'ajout de la dépendance (spécification §9.1, CA-9.1-4).

import 'dart:io';

import 'sbom/sbom.dart';

void main() {
  final project = Directory.current;
  final packages = resolveRuntimePackages(project);
  final extras = readSbom(File('tool/sbom/extra_resources.csv'));

  final unknown = <String>[];
  final entries = <SbomEntry>[...extras];
  final byLicense = <String, List<String>>{};
  final firstPackageOf = <String, ResolvedPackage>{};

  for (final p in packages) {
    final license = licenseOf(p);
    if (license == null) {
      unknown.add('${p.name} ${p.version}');
      continue;
    }
    entries.add(SbomEntry(p.name, p.version, license));
    firstPackageOf.putIfAbsent(license, () => p);
    final copyrights = copyrightLinesOf(p);
    final prefix = SbomEntry(p.name, p.version, license).copyrightPrefix;
    byLicense
        .putIfAbsent(license, () => [])
        .addAll(
          copyrights.isEmpty
              ? ['$prefix voir les mentions du fichier de licence du paquet']
              : copyrights.map((c) => '$prefix $c'),
        );
  }

  if (unknown.isNotEmpty) {
    stderr.writeln('Licence non reconnue, à revoir à la main :');
    for (final u in unknown) {
      stderr.writeln('  - $u');
    }
    exitCode = 1;
    return;
  }

  writeSbom(File('SBOM.csv'), entries);

  final licensesDir = Directory('licenses')..createSync();
  final allLicenses = {...entries.map((e) => e.license)};
  for (final license in allLicenses) {
    final file = File('${licensesDir.path}/$license.txt');
    String standard;
    var kept = <String>[];
    if (file.existsSync()) {
      final split = splitLicenseFile(file.readAsStringSync());
      standard = split.standardText;
      final extraPrefixes = extras
          .where((e) => e.license == license)
          .map((e) => e.copyrightPrefix);
      kept = split.copyrightLines
          .where((l) => extraPrefixes.any(l.startsWith))
          .toList();
    } else {
      final source = firstPackageOf[license]?.licenseFile;
      if (source == null) {
        stderr.writeln('Texte de licence introuvable pour $license.');
        exitCode = 1;
        return;
      }
      standard = stripCopyrightLines(source.readAsStringSync());
      stdout.writeln('Nouveau fichier licenses/$license.txt : à relire.');
    }
    final lines = [...kept, ...?byLicense[license]]..sort();
    file.writeAsStringSync(joinLicenseFile(standard, lines));
  }

  for (final f in licensesDir.listSync().whereType<File>()) {
    final id = f.uri.pathSegments.last.replaceAll(RegExp(r'\.txt$'), '');
    if (!allLicenses.contains(id)) {
      stdout.writeln('Fichier non cité dans le SBOM : ${f.path}');
    }
  }

  stdout.writeln('SBOM.csv : ${entries.length} lignes.');
}
