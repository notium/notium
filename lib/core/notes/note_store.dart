import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import 'image_compression.dart';
import 'names.dart';
import 'note_filename.dart';
import 'note_images.dart';
import 'note_voices.dart';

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

  /// Copie l'image [source] dans `.notium_img/AAAA/MM/JJ/` sous son nom
  /// d'origine, sans espaces ni caractères spéciaux (D-69), avec un suffixe
  /// `_1`, `_2`… si le nom est pris (§8.3, D-15). Rend son chemin relatif.
  ///
  /// Une image JPEG, PNG ou BMP de plus de 2048 pixels de côté ou de plus
  /// de 1 Mo est compressée au passage, dans son format, métadonnées gardées
  /// (D-48, D-50 ; voir [ImageCompression]) ; les autres images sont copiées
  /// telles quelles.
  Future<String> addImage(File source, {DateTime? now}) async {
    final folder = NoteImages.dayFolder(now ?? DateTime.now());
    final directory = Directory(_absolute(folder));
    await directory.create(recursive: true);
    final name = NoteImages.freeName(
      directory,
      NoteImages.safeName(p.basename(source.path)),
    );
    final path = p.posix.join(folder, name);
    final bytes = await source.readAsBytes();
    // Hors du fil de l'interface : une grande photo prend une ou deux
    // secondes à réencoder.
    final compressed = ImageCompression.isSupported(bytes)
        ? await Isolate.run(() => ImageCompression.compress(bytes))
        : null;
    if (compressed == null) {
      await source.copy(_absolute(path));
    } else {
      await File(_absolute(path)).writeAsBytes(compressed, flush: true);
    }
    return path;
  }

  /// Crée le dossier du jour sous `.notium_voice` et rend le chemin relatif
  /// d'un nouvel enregistrement vocal, au nom daté UTC et libre, avec
  /// l'extension [extension]. Le fichier lui-même est écrit par
  /// l'enregistreur.
  Future<String> newVoicePath(String extension, {DateTime? now}) async {
    final when = now ?? DateTime.now();
    final folder = NoteVoices.dayFolder(when);
    final directory = Directory(_absolute(folder));
    await directory.create(recursive: true);
    final name = _filenames.next(
      exists: (n) => File(p.join(directory.path, n)).existsSync(),
      extension: extension,
    );
    return p.posix.join(folder, name);
  }

  /// Chemin absolu d'un fichier du dépôt.
  String absolute(String path) => _absolute(path);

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

  /// Fichier vide qui fait exister un dossier pour Git, qui ne suit que les
  /// fichiers (repris de notium-v1).
  static const folderMarker = '.gitignore';

  /// Tous les dossiers de notes, triés, chacun en chemin relatif avec des `/`.
  /// Les dossiers cachés (`.git`, `.trash`, `.notium_img`) sont ignorés.
  Future<List<String>> listFolders() async {
    final folders = <String>[];
    Future<void> walk(Directory dir) async {
      await for (final entity in dir.list(followLinks: false)) {
        if (entity is! Directory) continue;
        if (p.basename(entity.path).startsWith('.')) continue;
        folders.add(_relative(entity.path));
        await walk(entity);
      }
    }

    await walk(root);
    folders.sort(compareFolders);
    return folders;
  }

  /// Ordre de l'arbre : un dossier juste avant ses sous-dossiers, sans tenir
  /// compte de la casse ni des accents.
  static int compareFolders(String a, String b) {
    final x = a.split('/');
    final y = b.split('/');
    for (var i = 0; i < x.length && i < y.length; i++) {
      final c = compareNames(x[i], y[i]);
      if (c != 0) return c;
    }
    return x.length.compareTo(y.length);
  }

  /// Crée le dossier [folder] et rend le chemin de son fichier marqueur, à
  /// commiter. Refuse un nom invalide ou un dossier qui existe déjà (S07).
  Future<String> createFolder(String folder) async {
    _checkFolderName(folder);
    final directory = Directory(_absolute(folder));
    if (await directory.exists()) {
      throw FileSystemException('Folder already exists', folder);
    }
    final marker = p.posix.join(folder, folderMarker);
    await File(_absolute(marker)).create(recursive: true);
    return marker;
  }

  /// Renomme ou déplace le dossier [from] en [to], avec tout son contenu.
  /// Rend les anciens et nouveaux chemins de ses fichiers, à commiter.
  Future<List<String>> renameFolder(String from, String to) async {
    _checkFolderName(to);
    if (to == from || p.posix.isWithin(from, to)) {
      throw ArgumentError.value(to, 'to', 'inside the folder itself');
    }
    final source = Directory(_absolute(from));
    final target = Directory(_absolute(to));
    if (await target.exists()) {
      throw FileSystemException('Folder already exists', to);
    }
    final files = await _filesIn(source);
    await target.parent.create(recursive: true);
    await source.rename(target.path);
    return [
      for (final file in files) ...[
        file,
        p.posix.join(to, p.posix.relative(file, from: from)),
      ],
    ];
  }

  /// Supprime le dossier [folder] et ses sous-dossiers. Chaque fichier part
  /// dans la corbeille, sous son chemin d'origine, au lieu d'être détruit
  /// (CA-S07-2) ; seuls les fichiers marqueurs sont effacés. Rend tous les
  /// chemins touchés, à commiter.
  Future<List<String>> deleteFolder(String folder, {DateTime? now}) async {
    final directory = Directory(_absolute(folder));
    if (folder.isEmpty || p.basename(folder).startsWith('.')) {
      throw ArgumentError.value(folder, 'folder', 'not a notes folder');
    }
    final touched = <String>[];
    for (final file in await _filesIn(directory)) {
      touched.add(file);
      if (p.posix.basename(file) == folderMarker) {
        await File(_absolute(file)).delete();
      } else {
        touched.add(await moveToTrash(file, now: now));
      }
    }
    await directory.delete(recursive: true);
    return touched;
  }

  /// Déplace la note [path] dans le dossier [folder] ('' pour la racine), sous
  /// le même nom, ou avec un suffixe `_1`, `_2`… si le nom est pris (D-15).
  /// Rend son nouveau chemin.
  Future<String> moveNote(String path, String folder) async {
    final name = p.posix.basename(path);
    final stem = p.posix.basenameWithoutExtension(name);
    final extension = p.posix.extension(name);
    var target = p.posix.join(folder, name);
    for (var i = 1; File(_absolute(target)).existsSync(); i++) {
      if (target == path) return path;
      target = p.posix.join(folder, '${stem}_$i$extension');
    }
    final file = File(_absolute(target));
    await file.parent.create(recursive: true);
    await File(_absolute(path)).rename(file.path);
    return target;
  }

  /// Fichiers de [directory] et de ses sous-dossiers, en chemins relatifs.
  Future<List<String>> _filesIn(Directory directory) async => [
    await for (final entity in directory.list(
      recursive: true,
      followLinks: false,
    ))
      if (entity is File) _relative(entity.path),
  ];

  void _checkFolderName(String folder) {
    final parts = folder.split('/');
    if (folder.trim().isEmpty ||
        parts.any(
          (part) =>
              part.trim().isEmpty ||
              part.startsWith('.') ||
              part.contains(RegExp(r'[\\:*?"<>|]')),
        )) {
      throw ArgumentError.value(folder, 'folder', 'invalid folder name');
    }
  }

  String _relative(String absolute) =>
      p.split(p.relative(absolute, from: root.path)).join('/');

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
