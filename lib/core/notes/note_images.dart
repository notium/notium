import 'dart:io';

import 'package:path/path.dart' as p;

/// Images des notes (spec §8.3, D-08, D-15), au format de notium-v1 :
///
/// - fichiers copiés dans `.notium_img/AAAA/MM/JJ/` à la racine du dépôt,
///   sous leur nom d'origine, sans espaces ni caractères spéciaux (D-69,
///   voir [safeName]), les grandes images étant compressées au
///   passage (D-48, D-50 ; voir `image_compression.dart`) ;
/// - ligne `![Image]({{notium_img}}/AAAA/MM/JJ/<nom>)` ajoutée à
///   l'emplacement du curseur (voir `embed_insertion.dart`) : le mot-clé
///   est remplacé par le dossier des images à l'affichage, si bien que
///   l'image se retrouve quel que soit le dossier de la note.
///
/// Dossier, mot-clé et ligne Markdown relevés dans notium-v1
/// (`lib/settings.dart`, `lib/core/note.dart`, branche
/// move-images-path-on-folder-change, commit 0426e78) : ils font partie du
/// format des fichiers, ne pas les changer. Seul le rangement des nouvelles
/// images a changé : notium-v1 et Notium jusqu'à la 0.4 rangeaient par mois
/// (`.notium_img/2026/3/`) ; depuis le 18/12/2026, à la demande de
/// Bertrand, par jour, comme les enregistrements vocaux. Les images déjà
/// rangées gardent leur chemin et s'affichent toujours : la note donne le
/// chemin complet.
abstract final class NoteImages {
  /// Dossier caché des images, à la racine du dépôt.
  static const folder = '.notium_img';

  /// Mot-clé de substitution écrit dans le chemin des images.
  static const keyword = '{{notium_img}}';

  /// Chemin, relatif au dépôt, du dossier des images du jour de [now] :
  /// `.notium_img/AAAA/MM/JJ`, comme `.notium_voice`.
  static String dayFolder(DateTime now) => p.posix.join(
    folder,
    '${now.year}'.padLeft(4, '0'),
    '${now.month}'.padLeft(2, '0'),
    '${now.day}'.padLeft(2, '0'),
  );

  /// Chemin écrit dans la note pour l'image [repoPath]
  /// (`.notium_img/2026/12/18/a.jpg` → `{{notium_img}}/2026/12/18/a.jpg`).
  static String keywordPath(String repoPath) {
    if (!repoPath.startsWith('$folder/')) {
      throw ArgumentError.value(repoPath, 'repoPath', 'hors de $folder');
    }
    return keyword + repoPath.substring(folder.length);
  }

  /// Ligne Markdown d'une image, comme notium-v1.
  static String markdownLine(String keywordPath) => '![Image]($keywordPath)\n';

  /// Nom donné à l'image [name] à l'ajout : seuls les lettres, les chiffres,
  /// `.`, `-` et `_` sont gardés, chaque suite d'autres caractères (espaces,
  /// parenthèses…) devient un `_`, retiré en début et en fin de nom (D-69,
  /// demande de Bertrand du 31/12/2026). `photo (1).png` → `photo_1.png`.
  static String safeName(String name) {
    if (!_unsafe.hasMatch(name)) return _notReserved(name);
    String clean(String part) =>
        part.replaceAll(_unsafe, '_').replaceAll(RegExp(r'^[_.]+|[_.]+$'), '');
    final ext = clean(p.extension(name));
    final stem = clean(p.basenameWithoutExtension(name));
    return _notReserved(
      '${stem.isEmpty ? 'image' : stem}${ext.isEmpty ? '' : '.$ext'}',
    );
  }

  /// Windows refuse les noms comme `con.png` ou `aux.jpg`.
  static String _notReserved(String name) =>
      _reserved.hasMatch(name) ? 'image_$name' : name;

  static final _reserved = RegExp(
    r'^(?:con|prn|aux|nul|com\d|lpt\d)(?:\.|$)',
    caseSensitive: false,
  );

  static final _unsafe = RegExp(
    // Les accents séparés de leur lettre sont gardés, pas les signes
    // invisibles qui suivent un emoji.
    r'(?:[^\p{L}\p{M}\p{N}._-]|[\uFE00-\uFE0F\u20E3])+',
    unicode: true,
  );

  /// Nom libre dans [directory] : [name], sinon `nom_1.ext`, `nom_2.ext`…
  /// Une image existante n'est jamais écrasée (D-15).
  static String freeName(Directory directory, String name) {
    final ext = p.extension(name);
    final stem = p.basenameWithoutExtension(name);
    var candidate = name;
    for (var i = 1; File(p.join(directory.path, candidate)).existsSync(); i++) {
      candidate = '${stem}_$i$ext';
    }
    return candidate;
  }

  /// Fichier local désigné par la source [src] d'une image de la note
  /// [notePath] (relatif au dépôt [root]).
  ///
  /// Avec le mot-clé : sous `.notium_img` à la racine. Sans : relatif au
  /// dossier de la note. Rend null pour une adresse web (non chargée : pas
  /// d'accès réseau depuis une note) ou un chemin qui sortirait du dépôt.
  static File? resolve(String src, {required String root, String? notePath}) {
    var raw = src;
    try {
      raw = Uri.decodeFull(src);
    } on ArgumentError {
      // Laisse la source telle quelle.
    }
    if (RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:').hasMatch(raw)) return null;
    final String relative;
    if (raw.contains(keyword)) {
      relative = raw.replaceAll(keyword, folder);
    } else {
      final dir = notePath == null ? '' : p.posix.dirname(notePath);
      relative = p.posix.join(dir == '.' ? '' : dir, raw);
    }
    final absolute = p.normalize(p.join(root, relative));
    if (!p.isWithin(root, absolute)) return null;
    return File(absolute);
  }

  /// Expression régulière de la cible d'une image, après `![texte](` : entre
  /// chevrons (premier groupe) ou non (second groupe).
  ///
  /// Jusqu'à la version 2.2.2, le nom d'origine était gardé : un chemin qui commence par le
  /// mot-clé peut contenir des espaces et des paires de parenthèses, ce que
  /// Markdown n'accepte pas hors chevrons (bug du 31/12/2026 : une capture
  /// d'écran `Screenshot From ….png` ne s'affichait pas).
  static final target =
      r'(?:<([^>\n]*)>|('
      '${RegExp.escape(keyword)}'
      r'(?:[^()\n]|\([^()\n]*\))*?'
      // Jusqu'à la parenthèse fermante, titre éventuel exclu.
      r'''(?=(?:\s+(?:"[^"\n]*"|'[^'\n]*'))?\s*\))'''
      r'|[^)\s>]*))';

  static final _link = RegExp(r'!\[[^\]]*\]\(\s*' + target);

  /// Sources des images du Markdown [text], dans l'ordre.
  static Iterable<String> sources(String text) =>
      _link.allMatches(text).map((m) => m[1] ?? m[2]!);

  /// Chemins (relatifs au dépôt) des images rangées sous `.notium_img` que
  /// [text] référence avec le mot-clé. Sert à la purge de la corbeille (§8.1).
  static Set<String> referencedIn(String text) => {
    for (final source in sources(text))
      if (source.contains(keyword))
        p.posix.normalize(source.replaceAll(keyword, folder)),
  };
}
