import 'dart:io';
import 'dart:isolate';

import 'package:sqlite3/sqlite3.dart';

import '../notes/note_store.dart';
import 'note_index.dart';

/// Index SQLite, recherche plein texte FTS5 en trigrammes (D-39) : une suite
/// quelconque d'au moins 3 caractères est retrouvée, sans tenir compte de la
/// casse ni des accents.
///
/// Le fichier [file] est dans le stockage privé de l'application, jamais
/// dans le dépôt des notes (Annexe C.2). Chaque opération ouvre la base dans
/// un isolat à part, pour ne pas bloquer l'écran.
class SqliteNoteIndex implements NoteIndex {
  SqliteNoteIndex(this.file);

  final File file;

  /// Version de la structure. Toute autre version dans le fichier le fait
  /// supprimer et reconstruire (Annexe C.2).
  static const schemaVersion = 1;

  /// Empreinte (date de modification et longueur) de chaque note connue de
  /// l'index, par chemin.
  Map<String, String>? _known;
  Future<void> _last = Future.value();

  @override
  Future<void> update(List<Note> notes) => _serial(() async {
    final path = file.path;
    final Map<String, String> known =
        _known ?? await _inIsolate<Map<String, String>>(path, _readKnown);
    _known = known;
    final changed = [
      for (final note in notes)
        if (known[note.path] != _stamp(note))
          (note.path, _stamp(note), note.text),
    ];
    final present = {for (final note in notes) note.path};
    final removed = [
      for (final p in known.keys)
        if (!present.contains(p)) p,
    ];
    if (changed.isEmpty && removed.isEmpty) return;
    try {
      await _writeInIsolate(path, changed, removed);
    } catch (_) {
      _known = null; // Relu à la prochaine mise à jour.
      rethrow;
    }
    for (final (p, stamp, _) in changed) {
      known[p] = stamp;
    }
    removed.forEach(known.remove);
  });

  @override
  Future<Set<String>> search(String query) => _serial(() {
    return _searchInIsolate(file.path, query);
  });

  @override
  Future<void> close() => _serial(() async {});

  static String _stamp(Note note) =>
      '${note.modified.microsecondsSinceEpoch}:${note.text.length}';

  Future<T> _serial<T>(Future<T> Function() work) {
    final result = _last.then((_) => work());
    _last = result.then((_) {}, onError: (_) {});
    return result;
  }
}

// Fonctions de premier niveau : la fermeture envoyée à l'isolat ne doit
// capturer que des valeurs simples, jamais l'index lui-même.
Future<T> _inIsolate<T>(String path, T Function(String path) work) =>
    Isolate.run(() => work(path));

Future<void> _writeInIsolate(
  String path,
  List<(String, String, String)> changed,
  List<String> removed,
) => Isolate.run(() => _write(path, changed, removed));

Future<Set<String>> _searchInIsolate(String path, String query) =>
    Isolate.run(() => _search(path, query));

Database _open(String path) {
  File(path).parent.createSync(recursive: true);
  var db = sqlite3.open(path);
  final version = db.select('PRAGMA user_version').first.columnAt(0) as int;
  if (version != SqliteNoteIndex.schemaVersion) {
    // Structure inconnue ou ancienne : l'index est jetable (D-06).
    db.close();
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final f = File('$path$suffix');
      if (f.existsSync()) f.deleteSync();
    }
    db = sqlite3.open(path);
    db.execute('''
      CREATE TABLE notes(
        id INTEGER PRIMARY KEY, path TEXT NOT NULL UNIQUE, stamp TEXT NOT NULL
      );
      CREATE VIRTUAL TABLE notes_fts USING fts5(
        path, body, tokenize = 'trigram remove_diacritics 1'
      );
      PRAGMA user_version = ${SqliteNoteIndex.schemaVersion};
    ''');
  }
  return db;
}

Map<String, String> _readKnown(String path) {
  final db = _open(path);
  try {
    return {
      for (final row in db.select('SELECT path, stamp FROM notes'))
        row['path'] as String: row['stamp'] as String,
    };
  } finally {
    db.close();
  }
}

void _write(
  String path,
  List<(String, String, String)> changed,
  List<String> removed,
) {
  final db = _open(path);
  try {
    db.execute('BEGIN');
    // Le texte indexé porte le même rowid que sa note : chaque suppression
    // passe par la clé, sans parcourir la table plein texte.
    final findId = db.prepare('SELECT id FROM notes WHERE path = ?');
    final deleteNote = db.prepare('DELETE FROM notes WHERE id = ?');
    final deleteText = db.prepare('DELETE FROM notes_fts WHERE rowid = ?');
    final insertNote = db.prepare(
      'INSERT INTO notes(path, stamp) VALUES (?, ?)',
    );
    final updateNote = db.prepare('UPDATE notes SET stamp = ? WHERE id = ?');
    final insertText = db.prepare(
      'INSERT INTO notes_fts(rowid, path, body) VALUES (?, ?, ?)',
    );
    int? idOf(String p) {
      final rows = findId.select([p]);
      return rows.isEmpty ? null : rows.first.columnAt(0) as int;
    }

    for (final p in removed) {
      final id = idOf(p);
      if (id == null) continue;
      deleteNote.execute([id]);
      deleteText.execute([id]);
    }
    for (final (p, stamp, text) in changed) {
      var id = idOf(p);
      if (id == null) {
        insertNote.execute([p, stamp]);
        id = db.lastInsertRowId;
      } else {
        deleteText.execute([id]);
        updateNote.execute([stamp, id]);
      }
      insertText.execute([id, p, text]);
    }
    for (final statement in [
      findId,
      deleteNote,
      deleteText,
      insertNote,
      updateNote,
      insertText,
    ]) {
      statement.close();
    }
    db.execute('COMMIT');
  } catch (_) {
    if (!db.autocommit) db.execute('ROLLBACK');
    rethrow;
  } finally {
    db.close();
  }
}

Set<String> _search(String path, String query) {
  final db = _open(path);
  try {
    // Une chaîne entre guillemets : une suite de caractères, pas une
    // expression FTS5 (les guillemets du terme sont doublés).
    final phrase = '"${query.replaceAll('"', '""')}"';
    return {
      for (final row in db.select(
        'SELECT path FROM notes_fts WHERE notes_fts MATCH ?',
        [phrase],
      ))
        row['path'] as String,
    };
  } finally {
    db.close();
  }
}
