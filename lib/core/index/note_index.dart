import '../notes/note_store.dart';
import 'note_search.dart';

/// Index local de recherche (D-39, §10). Il est jetable : les fichiers `.md`
/// font foi (D-06), et l'index se reconstruit depuis eux.
abstract interface class NoteIndex {
  /// Met l'index à jour pour qu'il contienne exactement [notes] : les notes
  /// nouvelles ou modifiées (date de modification ou longueur différente) sont
  /// réindexées, les notes disparues retirées (CA-10-2).
  Future<void> update(List<Note> notes);

  /// Chemins des notes dont le texte ou le chemin contient [query], sans
  /// tenir compte de la casse ni des accents. [query] fait au moins
  /// [fullTextMinLength] caractères (D-45).
  Future<Set<String>> search(String query);

  Future<void> close();
}

/// Index en mémoire, sans base : pour les tests, et en attendant l'index
/// SQLite si celui-ci ne peut pas s'ouvrir.
class MemoryNoteIndex implements NoteIndex {
  List<Note> _notes = const [];

  @override
  Future<void> update(List<Note> notes) async => _notes = notes;

  @override
  Future<Set<String>> search(String query) async => {
    for (final note in searchFullText(_notes, query)) note.path,
  };

  @override
  Future<void> close() async {}
}
