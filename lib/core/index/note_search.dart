import '../notes/names.dart';
import '../notes/note_preview.dart';
import '../notes/note_store.dart';

/// Longueur minimale d'un terme cherché dans le texte complet, par l'index
/// en trigrammes ; en deçà, seuls les titres et extraits sont parcourus
/// (D-45).
const fullTextMinLength = 3;

/// Longueur de l'extrait d'une note : à peu près ce que montre une carte
/// (S05).
const excerptLength = 300;

/// Titre et extrait d'une note, tels qu'ils sont montrés à l'écran.
({String title, String excerpt}) noteSummary(String text) {
  final preview = notePreview(text);
  final firstLine = preview
      .split('\n')
      .firstWhere((line) => line.trim().isNotEmpty, orElse: () => '');
  return (
    title: firstLine.trim(),
    excerpt: preview.length <= excerptLength
        ? preview
        : preview.substring(0, excerptLength),
  );
}

/// Recherche courte (1 ou 2 caractères, D-45) : sur les titres et extraits
/// de toutes les notes (D-44), en mémoire, dans l'ordre de [notes].
List<Note> searchSummaries(List<Note> notes, String query) {
  final term = normalizeForSearch(query.trim());
  if (term.isEmpty) return notes;
  return [
    for (final note in notes)
      if (_summaryMatches(note, term)) note,
  ];
}

bool _summaryMatches(Note note, String term) {
  final summary = noteSummary(note.text);
  return normalizeForSearch(summary.title).contains(term) ||
      normalizeForSearch(summary.excerpt).contains(term);
}

/// Recherche complète en mémoire : texte et chemin de chaque note. Sert de
/// référence aux tests et de secours si l'index est indisponible.
List<Note> searchFullText(List<Note> notes, String query) {
  final term = normalizeForSearch(query.trim());
  if (term.isEmpty) return notes;
  return [
    for (final note in notes)
      if (normalizeForSearch(note.text).contains(term) ||
          normalizeForSearch(note.path).contains(term))
        note,
  ];
}
