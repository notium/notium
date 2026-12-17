import 'dart:io';

import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/ssh/ssh_key.dart';
import 'package:notium/core/ssh/ssh_key_store.dart';

/// Contrôleur en mémoire pour les tests d'écran : ni fichier, ni Git.
class FakeNotesController extends NotesController {
  FakeNotesController(
    AppSettings settings, [
    List<(String path, String text)> initial = const [],
  ]) : super(
         store: NoteStore(Directory('inutilisé')),
         git: FakeGit(),
         keys: MemoryKeyStore(),
         settings: settings,
       ) {
    notes = [for (final (path, text) in initial) _note(path, text)];
  }

  static Note _note(String path, String text) =>
      Note(path: path, modified: DateTime(2026), text: text);

  /// Échec simulé des enregistrements.
  bool failing = false;

  @override
  Future<String?> save(String text, {String? path}) async {
    if (failing) throw const FileSystemException('plein');
    if (path == null && text.trim().isEmpty) return null;
    final saved = path ?? 'note-${notes.length + 1}.md';
    notes = [
      _note(saved, text),
      for (final note in notes)
        if (note.path != saved) note,
    ];
    notifyListeners();
    return saved;
  }

  @override
  Future<void> moveToTrash(String path) async {
    trash = [
      for (final note in notes)
        if (note.path == path) _note(path, note.text),
      ...trash,
    ];
    notes = [
      for (final note in notes)
        if (note.path != path) note,
    ];
    notifyListeners();
  }
}

/// Retient les commits et rend les résultats de synchronisation prévus.
class FakeGit implements GitEngine {
  final commits = <List<String>>[];
  final remotes = <SyncRemote>[];
  Object? failure;
  SyncResult result = const SyncResult(SyncOutcome.upToDate, hostKey: 'hote');

  @override
  Future<void> init() async {}

  @override
  Future<bool> commit(List<String> paths, {required String message}) async {
    commits.add(paths);
    return true;
  }

  @override
  Future<SyncResult> sync(SyncRemote remote) async {
    remotes.add(remote);
    if (failure case final failure?) throw failure;
    return result;
  }
}

class MemoryKeyStore implements SshKeyStore {
  SshKeyPair? pair;

  @override
  Future<SshKeyPair?> load() async => pair;

  @override
  Future<void> save(SshKeyPair pair) async => this.pair = pair;

  @override
  Future<void> clear() async => pair = null;
}
