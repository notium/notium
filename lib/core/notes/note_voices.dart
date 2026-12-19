import 'dart:io';

import 'package:path/path.dart' as p;

import 'note_images.dart';

/// Enregistrements vocaux des notes, demandés par Bertrand le 18/12/2026, sur
/// le modèle des images (§8.3) :
///
/// - fichiers dans `.notium_voice/AAAA/MM/JJ/` à la racine du dépôt, date
///   locale de l'enregistrement (précisé par Bertrand le 18/12/2026) ;
/// - nom `AAAAMMJJ_HHMMSS_NNNNNN.<ext>`, date et heure UTC de
///   l'enregistrement, comme les notes (D-14) ;
/// - ligne `{{Voice}}({{notium_voice}}/AAAA/MM/JJ/<nom>)` ajoutée en fin de
///   note : le mot-clé est remplacé par le dossier des enregistrements. Ce
///   n'est volontairement pas un lien Markdown, pour ne pas être confondu
///   avec un lien de la note (précisé par Bertrand le 18/12/2026).
abstract final class NoteVoices {
  /// Dossier caché des enregistrements, à la racine du dépôt.
  static const folder = '.notium_voice';

  /// Mot-clé de substitution écrit dans le chemin des enregistrements.
  static const keyword = '{{notium_voice}}';

  /// Marque qui précède le chemin dans la note.
  static const marker = '{{Voice}}';

  /// Chemin, relatif au dépôt, du dossier des enregistrements du jour de
  /// [now] : `.notium_voice/AAAA/MM/JJ`.
  static String dayFolder(DateTime now) => p.posix.join(
    folder,
    '${now.year}'.padLeft(4, '0'),
    '${now.month}'.padLeft(2, '0'),
    '${now.day}'.padLeft(2, '0'),
  );

  /// Chemin écrit dans la note pour l'enregistrement [repoPath].
  static String keywordPath(String repoPath) {
    if (!repoPath.startsWith('$folder/')) {
      throw ArgumentError.value(repoPath, 'repoPath', 'hors de $folder');
    }
    return keyword + repoPath.substring(folder.length);
  }

  /// Ligne d'un enregistrement dans la note.
  static String markdownLine(String keywordPath) => '$marker($keywordPath)\n';

  /// Ajoute [line] en fin de [body], comme une image.
  static String append(String body, String line) =>
      NoteImages.append(body, line);

  /// `{{Voice}}(…)` dont la cible contient le mot-clé. Groupe 1 : la cible.
  static final link = RegExp(
    RegExp.escape(marker) +
        r'\(\s*([^)\s]*' +
        RegExp.escape(keyword) +
        r'[^)\s]*)\s*\)',
  );

  /// Fin du nom du fichier de transcription que Notium BG pose à côté d'un
  /// enregistrement (conception de Notium BG, `internal/voicenotes`).
  static const transcriptSuffix = '.transcript.json';

  /// Chemin, relatif au dépôt, du fichier de transcription de l'enregistrement
  /// [voicePath] : `.notium_voice/AAAA/MM/JJ/<nom>.transcript.json`, où `<nom>`
  /// est le nom de l'enregistrement sans son extension.
  static String transcriptPath(String voicePath) =>
      p.posix.withoutExtension(voicePath) + transcriptSuffix;

  /// Chemins (relatifs au dépôt) des enregistrements que [text] référence.
  static Set<String> referencedIn(String text) => {
    for (final m in link.allMatches(text))
      p.posix.normalize(_decode(m[1]!).replaceAll(keyword, folder)),
  };

  /// Fichier local de la cible [src] d'un lien (relatif au dépôt [root]), ou
  /// null s'il sortirait du dépôt.
  static File? resolve(String src, {required String root}) {
    final raw = _decode(src);
    if (!raw.contains(keyword)) return null;
    final absolute = p.normalize(p.join(root, raw.replaceAll(keyword, folder)));
    if (!p.isWithin(p.join(root, folder), absolute)) return null;
    return File(absolute);
  }

  static String _decode(String src) {
    try {
      return Uri.decodeFull(src);
    } on ArgumentError {
      return src;
    }
  }
}
