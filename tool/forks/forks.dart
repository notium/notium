// Règles de synchronisation des forks (demande de Bertrand du 22/12/2026).
//
// Utilisées par `tool/sync_forks.dart` et `tool/check_dependency_age.dart`,
// testées par `test/repo/forks_sync_test.dart`. Ce fichier ne fait ni accès
// au réseau ni accès aux fichiers.
//
// Règle : n'utiliser qu'une version stable publiée depuis au moins 10 jours,
// pour laisser le temps de repérer une version publiée par un acteur
// malveillant après la compromission d'une dépendance.

import 'package:yaml/yaml.dart';

/// Âge minimal d'une version avant de pouvoir l'utiliser.
const minimumAge = Duration(days: 10);

/// Organisation des forks.
const forkOwner = 'https://github.com/notium/';

/// Version publiée d'un paquet, d'après l'API de pub.dev.
///
/// L'âge vient de [published], date posée par pub.dev : celle d'un tag ou
/// d'un commit Git est choisie par son auteur et peut être antidatée.
class PublishedVersion {
  const PublishedVersion({
    required this.version,
    required this.published,
    required this.archiveUrl,
    required this.archiveSha256,
    this.retracted = false,
    this.minimumDart,
    this.minimumFlutter,
  });

  factory PublishedVersion.fromJson(Map<String, dynamic> json) {
    final pubspec = json['pubspec'] as Map<String, dynamic>;
    final environment =
        pubspec['environment'] as Map<String, dynamic>? ?? const {};
    return PublishedVersion(
      version: json['version'] as String,
      published: DateTime.parse(json['published'] as String),
      archiveUrl: json['archive_url'] as String,
      archiveSha256: json['archive_sha256'] as String,
      retracted: json['retracted'] == true,
      minimumDart: lowerBound(environment['sdk'] as String?),
      minimumFlutter: lowerBound(environment['flutter'] as String?),
    );
  }

  final String version;
  final DateTime published;
  final String archiveUrl;
  final String archiveSha256;

  /// Version retirée de pub.dev par ses auteurs.
  final bool retracted;

  /// Versions minimales de Dart et de Flutter demandées par le paquet.
  final String? minimumDart;
  final String? minimumFlutter;

  bool get isStable => !_core(version).contains('-');

  Duration ageAt(DateTime now) => now.difference(published);

  bool isOldEnoughAt(DateTime now) => ageAt(now) >= minimumAge;
}

/// Version choisie, et versions plus récentes laissées de côté avec la raison.
typedef Selection = ({PublishedVersion? chosen, Map<String, String> skipped});

/// Choisit la version stable la plus récente publiée depuis au moins
/// [minimumAge], ou `null` s'il n'y a rien de plus récent que [current]. Ne
/// propose jamais de retour en arrière.
Selection selectVersion(
  List<PublishedVersion> versions, {
  required String current,
  required DateTime now,
  required String dartVersion,
  required String flutterVersion,
}) {
  final newer =
      versions.where((v) => compareVersions(v.version, current) > 0).toList()
        ..sort((a, b) => compareVersions(b.version, a.version));
  final skipped = <String, String>{};
  for (final v in newer) {
    final reason =
        refusalOf(v, now) ??
        switch (v) {
          _ when _isAbove(v.minimumDart, dartVersion) =>
            'demande Dart ${v.minimumDart}',
          _ when _isAbove(v.minimumFlutter, flutterVersion) =>
            'demande Flutter ${v.minimumFlutter}',
          _ => null,
        };
    if (reason == null) return (chosen: v, skipped: skipped);
    skipped[v.version] = reason;
  }
  return (chosen: null, skipped: skipped);
}

/// Raison pour laquelle la règle interdit [version] à la date [now], ou
/// `null` si elle est utilisable. Une version absente de pub.dev est refusée.
String? refusalOf(PublishedVersion? version, DateTime now) => switch (version) {
  null => 'absente de pub.dev',
  _ when !version.isStable => 'version non stable',
  _ when version.retracted => 'retirée de pub.dev par ses auteurs',
  _ when !version.isOldEnoughAt(now) =>
    'publiée depuis ${version.ageAt(now).inDays} j, '
        'utilisable le ${_day(version.published.add(minimumAge))}',
  _ => null,
};

bool _isAbove(String? minimum, String available) =>
    minimum != null && compareVersions(minimum, available) > 0;

String _day(DateTime date) {
  final d = date.toUtc();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(d.day)}/${two(d.month)}/${d.year}';
}

/// Borne basse d'une contrainte (`^3.10.0`, `>=3.10.0 <4.0.0`, `3.10.0`).
String? lowerBound(String? constraint) => constraint == null
    ? null
    : RegExp(r'^\s*(?:\^|>=?)?\s*(\d+\.\d+\.\d+[^\s<]*)')
          .firstMatch(constraint)
          ?.group(1);

String _core(String version) => version.split('+').first;

/// Compare deux versions selon l'ordre de pub (semver, puis numéro de
/// construction après `+`).
int compareVersions(String a, String b) {
  final (coreA, preA, buildA) = _split(a);
  final (coreB, preB, buildB) = _split(b);
  final core = _compareParts(coreA, coreB);
  if (core != 0) return core;
  // Une préversion précède la version stable du même numéro.
  if (preA.isEmpty != preB.isEmpty) return preA.isEmpty ? 1 : -1;
  final pre = _compareParts(preA, preB);
  return pre != 0 ? pre : _compareParts(buildA, buildB);
}

(List<String>, List<String>, List<String>) _split(String version) {
  final match = RegExp(r'^(\d+\.\d+\.\d+)(?:-([^+]+))?(?:\+(.+))?$')
      .firstMatch(version);
  if (match == null) throw FormatException('Version illisible : "$version"');
  List<String> parts(int group) => match.group(group)?.split('.') ?? const [];
  return (parts(1), parts(2), parts(3));
}

int _compareParts(List<String> a, List<String> b) {
  for (var i = 0; i < a.length && i < b.length; i++) {
    final x = int.tryParse(a[i]);
    final y = int.tryParse(b[i]);
    final order = switch ((x, y)) {
      (final x?, final y?) => x.compareTo(y),
      (_?, null) => -1,
      (null, _?) => 1,
      _ => a[i].compareTo(b[i]),
    };
    if (order != 0) return order;
  }
  return a.length.compareTo(b.length);
}

/// Dépendance directe prise dans un fork.
class ForkPin {
  const ForkPin({
    required this.name,
    required this.version,
    required this.fork,
    required this.commit,
    required this.path,
  });

  final String name;
  final String version;

  /// Nom du fork sous l'organisation notium.
  final String fork;
  final String commit;

  /// Dossier du paquet dans le dépôt, vide pour la racine.
  final String path;
}

/// Lit les forks déclarés dans `pubspec.yaml`.
List<ForkPin> readPins(String pubspecText) {
  final pubspec = loadYaml(pubspecText) as YamlMap;
  final versions = {
    ...pubspec['dependencies'] as YamlMap,
    ...pubspec['dev_dependencies'] as YamlMap,
  };
  return [
    for (final MapEntry(:key, :value)
        in (pubspec['dependency_overrides'] as YamlMap).entries)
      if (value case {'git': final YamlMap git})
        ForkPin(
          name: key as String,
          version: versions[key].toString(),
          fork: _forkName(git['url'].toString()),
          commit: git['ref'].toString(),
          path: git['path']?.toString() ?? '',
        ),
  ];
}

String _forkName(String url) {
  if (!url.startsWith(forkOwner)) {
    throw FormatException('Dépôt hors de $forkOwner : $url');
  }
  return url.substring(forkOwner.length);
}

/// Écrit la nouvelle version et le nouveau commit de [pin] dans le texte du
/// pubspec, sans toucher au reste (commentaires compris).
String updatePin(
  String pubspecText,
  ForkPin pin, {
  required String version,
  required String commit,
}) {
  final name = RegExp.escape(pin.name);
  final versionLine = RegExp(
    '^(  $name: )${RegExp.escape(pin.version)}\$',
    multiLine: true,
  );
  final refLine = RegExp(
    '^(  $name:\\n    git:\\n      url: [^\\n]+\\n      ref: )${pin.commit}\$',
    multiLine: true,
  );
  for (final line in [versionLine, refLine]) {
    if (line.allMatches(pubspecText).length != 1) {
      throw FormatException('${pin.name} : ligne introuvable dans le pubspec');
    }
  }
  return pubspecText
      .replaceFirstMapped(versionLine, (m) => '${m[1]}$version')
      .replaceFirstMapped(refLine, (m) => '${m[1]}$commit');
}

/// Paquets de [lockText] venus de pub.dev ou d'un fork, dont la version
/// n'est pas celle de [baseLockText] : nom et version.
Map<String, String> changedPackages(String baseLockText, String lockText) {
  Map<String, String> read(String text) => {
    for (final MapEntry(:key, :value)
        in ((loadYaml(text) as YamlMap)['packages'] as YamlMap).entries)
      if ((value as YamlMap)['source'] != 'sdk')
        key as String: value['version'].toString(),
  };
  final base = read(baseLockText);
  return {
    for (final MapEntry(:key, :value) in read(lockText).entries)
      if (base[key] != value) key: value,
  };
}

/// Fichiers publiés sur pub.dev qui diffèrent du commit du dépôt source.
/// Les deux tables associent un chemin à l'empreinte de son contenu.
///
/// Sont ignorés les fichiers qui n'entrent pas dans l'application : exemples,
/// tests, documents et règles d'analyse à la racine.
List<String> unexpectedDifferences({
  required Map<String, String> published,
  required Map<String, String> committed,
}) => [
  for (final MapEntry(:key, :value) in published.entries)
    if (!_isOutsideApp(key) && committed[key] != value) key,
]..sort();

bool _isOutsideApp(String path) =>
    path.startsWith('example/') ||
    path.startsWith('test/') ||
    path == 'analysis_options.yaml' ||
    (!path.contains('/') && path.endsWith('.md'));
