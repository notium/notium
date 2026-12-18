import 'dart:io';

import 'package:path/path.dart' as p;

import 'note_filename.dart';
import 'note_images.dart';

/// A note as listed on screen. The `.md` file stays the source of truth (D-06).
class Note {
  const Note({required this.path, required this.modified, required this.text});

  /// Path relative to the notes folder, always with `/` separators.
  final String path;
  final DateTime modified;
  final String text;
}

/// Reads and writes note files. It knows nothing about Git: the caller commits
/// the paths that these methods return.
class NoteStore {
  NoteStore(this.root, {NoteFilename? filenames})
    : _filenames = filenames ?? NoteFilename();

  final Directory root;
  final NoteFilename _filenames;

  /// Creates a note and returns its relative path, or null when [text] is
  /// blank: an empty note is never saved (CA-S03-7).
  Future<String?> create(String text, {String folder = ''}) async {
    if (text.trim().isEmpty) return null;
    final name = _filenames.next(
      exists: (n) => File(_absolute(p.posix.join(folder, n))).existsSync(),
    );
    final path = p.posix.join(folder, name);
    await _writeAtomically(path, text);
    return path;
  }

  Future<void> update(String path, String text) => _writeAtomically(path, text);

  /// Hidden folder that holds deleted notes (spec §8.1).
  static const trashFolder = '.trash';

  /// Moves a note to the hidden `.trash` folder, where it keeps its folder and
  /// name (spec §8.1), and returns its new path.
  ///
  /// The file's modification time becomes the deletion time, so that the trash
  /// can show it. Prototype only: the spec stores it in the note's metadata.
  Future<String> moveToTrash(String path, {DateTime? now}) async {
    final trashed = p.posix.join(trashFolder, path);
    final target = File(_absolute(trashed));
    await target.parent.create(recursive: true);
    await File(_absolute(path)).rename(target.path);
    await target.setLastModified(now ?? DateTime.now());
    return trashed;
  }

  Future<String> read(String path) => File(_absolute(path)).readAsString();

  /// Copie l'image [source], sans la transformer, dans
  /// `.notium_img/<année>/<mois>/` sous son nom d'origine, ou avec un suffixe
  /// `_1`, `_2`… si le nom est pris (§8.3, D-15). Rend son chemin relatif.
  Future<String> addImage(File source, {DateTime? now}) async {
    final folder = NoteImages.monthFolder(now ?? DateTime.now());
    final directory = Directory(_absolute(folder));
    await directory.create(recursive: true);
    final name = NoteImages.freeName(directory, p.basename(source.path));
    final path = p.posix.join(folder, name);
    await source.copy(_absolute(path));
    return path;
  }

  /// Supprime une image copiée mais jamais enregistrée avec sa note.
  Future<void> discardImage(String path) async {
    final file = File(_absolute(path));
    if (await file.exists()) await file.delete();
  }

  /// Puts a trashed note back at [path], its original folder and name, which
  /// is created again if needed (S16). The bytes are untouched (CA-8.1-1).
  /// Returns the trash path it came from. Refuses to overwrite a note.
  Future<String> restore(String path) async {
    final trashed = p.posix.join(trashFolder, path);
    final target = File(_absolute(path));
    if (await target.exists()) {
      throw FileSystemException('A note already exists there', path);
    }
    await target.parent.create(recursive: true);
    await File(_absolute(trashed)).rename(target.path);
    return trashed;
  }

  /// Deletes a trashed note for good and returns its trash path (S16).
  Future<String> deleteFromTrash(String path) async {
    final trashed = p.posix.join(trashFolder, path);
    await File(_absolute(trashed)).delete();
    return trashed;
  }

  /// All notes, most recently modified first (CA-S05-1). Hidden folders
  /// (`.git`, `.trash`, `.notium_img`) and other file types are skipped.
  ///
  /// Prototype only: this reads every file. The SQLite index (D-39) replaces it.
  Future<List<Note>> list() async {
    final notes = <Note>[];
    await _collect(root, notes);
    notes.sort((a, b) => b.modified.compareTo(a.modified));
    return notes;
  }

  /// Notes in the trash, most recently deleted first. Each [Note.path] is the
  /// note's original path (without `.trash/`), and [Note.modified] is the
  /// deletion time.
  Future<List<Note>> listTrash() async {
    final trash = Directory(_absolute(trashFolder));
    if (!await trash.exists()) return const [];
    final notes = <Note>[];
    await _collect(trash, notes, base: trash.path);
    notes.sort((a, b) => b.modified.compareTo(a.modified));
    return notes;
  }

  Future<void> _collect(Directory dir, List<Note> into, {String? base}) async {
    await for (final entity in dir.list(followLinks: false)) {
      if (p.basename(entity.path).startsWith('.')) continue;
      if (entity is Directory) {
        await _collect(entity, into, base: base);
      } else if (entity is File && p.extension(entity.path) == '.md') {
        into.add(
          Note(
            path: p
                .split(p.relative(entity.path, from: base ?? root.path))
                .join('/'),
            modified: await entity.lastModified(),
            text: await entity.readAsString(),
          ),
        );
      }
    }
  }

  /// Writes to a temporary file, then renames it, so that a crash never leaves
  /// a half-written note (spec §10).
  Future<void> _writeAtomically(String path, String text) async {
    final target = File(_absolute(path));
    await target.parent.create(recursive: true);
    final temp = File(
      p.join(target.parent.path, '.${p.basename(target.path)}.tmp'),
    );
    await temp.writeAsString(text, flush: true);
    await temp.rename(target.path);
  }

  String _absolute(String path) {
    final absolute = p.normalize(p.join(root.path, path));
    if (!p.isWithin(root.path, absolute)) {
      throw ArgumentError.value(path, 'path', 'outside the notes folder');
    }
    return absolute;
  }
}
