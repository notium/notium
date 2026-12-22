import 'dart:convert';

import 'note_images.dart';
import 'note_voices.dart';

/// Images et enregistrements vocaux d'une note, qui suivent la même règle :
/// un fichier qu'aucune note n'utilise plus est supprimé.
abstract final class NoteFiles {
  /// Chemins (relatifs au dépôt) des images et enregistrements que [text]
  /// référence. Un chemin qui sortirait de leurs dossiers est ignoré.
  static Set<String> referencedIn(String text) => {
    for (final path in NoteImages.referencedIn(text))
      if (path.startsWith('${NoteImages.folder}/')) path,
    for (final path in NoteVoices.referencedIn(text))
      if (path.startsWith('${NoteVoices.folder}/')) path,
  };

  /// Si [text] utilise encore le fichier [path] (relatif au dépôt).
  ///
  /// Volontairement plus large que [referencedIn], pour ne jamais supprimer
  /// un fichier utilisé : il suffit que la date et le nom du fichier soient
  /// écrits quelque part. Cela couvre les noms avec des espaces ou des
  /// parenthèses, les chemins sans mot-clé et les chemins encodés (`%20`).
  static bool isReferenced(String text, String path) {
    final name = path.substring(path.indexOf('/'));
    return text.contains(name) || _decode(text).contains(name);
  }

  static final _encoded = RegExp('(?:%[0-9a-fA-F]{2})+');

  /// Comme [Uri.decodeFull], sans échouer sur un « % » ordinaire du texte.
  static String _decode(String text) => text.replaceAllMapped(
    _encoded,
    (m) => utf8.decode([
      for (final hex in m[0]!.substring(1).split('%'))
        int.parse(hex, radix: 16),
    ], allowMalformed: true),
  );
}
