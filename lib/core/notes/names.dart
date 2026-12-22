/// Forme comparable d'un texte : en minuscules et sans accents, comme
/// l'index (trigrammes, `remove_diacritics`).
String normalizeForSearch(String text) {
  final lower = text.toLowerCase();
  final out = StringBuffer();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    out.write(_unaccented[char] ?? char);
  }
  return out.toString();
}

const _unaccented = {
  'à': 'a', 'á': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', 'å': 'a', //
  'ç': 'c', 'è': 'e', 'é': 'e', 'ê': 'e', 'ë': 'e', //
  'ì': 'i', 'í': 'i', 'î': 'i', 'ï': 'i', 'ñ': 'n', //
  'ò': 'o', 'ó': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
  'ù': 'u', 'ú': 'u', 'û': 'u', 'ü': 'u', 'ý': 'y', 'ÿ': 'y', //
  'œ': 'oe', 'æ': 'ae',
};

/// Ordre d'un dictionnaire pour les noms de tags et de dossiers : sans tenir
/// compte de la casse ni des accents (demande de Bertrand du 22/12/2026).
/// Deux noms qui ne diffèrent que par là gardent un ordre fixe.
int compareNames(String a, String b) {
  final c = normalizeForSearch(a).compareTo(normalizeForSearch(b));
  return c != 0 ? c : a.compareTo(b);
}

/// Les [items] dont le nom, donné par [nameOf], contient [query], dans le même
/// ordre, sans tenir compte de la casse ni des accents (S07, S09).
///
/// Ces noms sont déjà en mémoire : le filtre joue dès le premier caractère,
/// sans passer par l'index, qui n'en demande pas moins de trois (D-45).
List<T> filterByName<T>(
  Iterable<T> items,
  String query,
  String Function(T item) nameOf,
) {
  final term = normalizeForSearch(query.trim());
  return [
    for (final item in items)
      if (normalizeForSearch(nameOf(item)).contains(term)) item,
  ];
}
