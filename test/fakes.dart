import 'dart:io';

import 'package:notium/app/device_info.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/github/github_api.dart';
import 'package:notium/core/index/note_search.dart';
import 'package:notium/core/notes/note_images.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/notes/note_voices.dart';
import 'package:notium/core/ssh/ssh_address.dart';
import 'package:notium/core/ssh/ssh_key.dart';
import 'package:notium/core/ssh/ssh_key_store.dart';

/// Contrôleur en mémoire pour les tests d'écran : ni fichier, ni Git.
class FakeNotesController extends NotesController {
  FakeNotesController(
    this.settings, [
    List<(String path, String text)> initial = const [],
    SshKeyPair? keys,
  ]) : super(
         store: NoteStore(Directory('inutilisé')),
         git: FakeGit(),
         keys: MemoryKeyStore()..pair = keys,
         settings: settings,
       ) {
    notes = [for (final (path, text) in initial) _note(path, text)];
  }

  final AppSettings settings;

  /// Nombre d'appels à [disconnect].
  int disconnects = 0;

  @override
  Future<void> disconnect() async {
    disconnects++;
    await settings.clearSyncRemote();
    syncStatus = SyncStatus.idle;
    notifyListeners();
  }

  /// Adresses reliées, et erreur simulée du reliage.
  final connected = <String>[];
  Object? connectError;

  @override
  Future<void> connect(
    SshAddress address, {
    SshKeyPair? keys,
    bool withGitHub = false,
    String? keyTitle,
  }) async {
    if (connectError case final error?) throw error;
    connected.add(address.url);
    await settings.setSyncRemote(
      address.url,
      withGitHub: withGitHub,
      keyTitle: keyTitle,
    );
    setSyncStatus(SyncStatus.idle);
  }

  /// Simule un hébergeur qui refuse la clé de cet appareil (D-60).
  void loseAccess() {
    syncError = const AccessDenied('refus');
    setSyncStatus(SyncStatus.failed);
  }

  /// Nombre de synchronisations demandées.
  int syncCalls = 0;

  @override
  Future<void> sync() async => syncCalls++;

  /// Même règles que le contrôleur (D-44, D-45), en mémoire.
  @override
  Future<List<Note>> search(String query) async {
    final term = query.trim();
    if (term.isEmpty) return notes;
    return term.runes.length < fullTextMinLength
        ? searchSummaries(notes, term)
        : searchFullText(notes, term);
  }

  /// Choix reçus par [resolveConflicts] ; avec [conflictsChanged], ils sont
  /// refusés comme si les conflits avaient changé entre-temps.
  final resolvedConflicts = <Map<String, ConflictChoice>>[];
  bool conflictsChanged = false;

  /// Autre erreur levée par [resolveConflicts].
  Object? resolveError;

  @override
  Future<bool> resolveConflicts(Map<String, ConflictChoice> choices) async {
    resolvedConflicts.add(choices);
    if (resolveError case final error?) throw error;
    if (conflictsChanged) return false;
    setConflicts(const []);
    return true;
  }

  /// Simule des notes en conflit (S14), ou leur fin si [list] est vide.
  void setConflicts(List<SyncConflict> list) {
    conflicts = list;
    syncStatus = list.isEmpty ? SyncStatus.idle : SyncStatus.conflict;
    notifyListeners();
  }

  /// Simule un état de synchronisation, et prévient les écrans.
  void setSyncStatus(SyncStatus status) {
    syncStatus = status;
    notifyListeners();
  }

  static Note _note(String path, String text) =>
      Note(path: path, modified: DateTime(2026), text: text);

  /// Échec simulé des enregistrements.
  bool failing = false;

  /// Images ajoutées, par chemin dans le dépôt, et images commitées.
  final addedImages = <String>[];
  final savedImages = <String>[];
  final discardedImages = <String>[];

  /// Fichiers retirés d'une note déjà enregistrée : supprimés avec son
  /// enregistrement, ou après coup.
  final removedFiles = <String>[];
  final deletedFiles = <String>[];

  @override
  Future<void> deleteUnusedFiles(List<String> files) async =>
      deletedFiles.addAll(files);

  @override
  Future<String> addImage(File source) async {
    final path = '.notium_img/2026/12/18/${source.uri.pathSegments.last}';
    addedImages.add(path);
    return path;
  }

  @override
  Future<void> discardImages(List<String> images) async =>
      discardedImages.addAll(images);

  /// Racine des enregistrements vocaux (créés et lus), si un test en a.
  Directory? voiceRoot;

  @override
  Future<(String, File)> newVoiceFile(String extension) async {
    final path = '.notium_voice/2026/12/18/20261218_204517_123456$extension';
    final file = File('${(voiceRoot ?? Directory.systemTemp).path}/$path');
    // Synchrone : une entrée-sortie réelle n'aboutit pas dans un test de
    // widget.
    file.parent.createSync(recursive: true);
    return (path, file);
  }

  @override
  File? voiceFile(String src) =>
      voiceRoot == null ? null : NoteVoices.resolve(src, root: voiceRoot!.path);

  /// Racine du dépôt pour résoudre les images du mode lecture.
  Directory? imageRoot;

  @override
  File? imageFile(String src, {String? notePath}) => imageRoot == null
      ? null
      : NoteImages.resolve(src, root: imageRoot!.path, notePath: notePath);

  @override
  Future<String?> save(
    String text, {
    String? path,
    List<String> images = const [],
    List<String> removed = const [],
    String? folder,
  }) async {
    if (failing) throw const FileSystemException('plein');
    if (path == null && text.trim().isEmpty) return null;
    folder ??= settings.defaultFolder;
    final name = 'note-${notes.length + 1}.md';
    final saved = path ?? (folder.isEmpty ? name : '$folder/$name');
    savedImages.addAll(images);
    removedFiles.addAll(removed);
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

  /// Opérations sur les dossiers, dans l'ordre (S07).
  final folderActions = <String>[];

  @override
  Future<void> createFolder(String folder) async {
    if (failing) throw const FileSystemException('existe');
    folderActions.add('créer $folder');
    folders = [...folders, folder]..sort(NoteStore.compareFolders);
    notifyListeners();
  }

  @override
  Future<void> renameFolder(String from, String to) async {
    if (failing) throw const FileSystemException('existe');
    folderActions.add('renommer $from $to');
    String moved(String path) => path == from || path.startsWith('$from/')
        ? '$to${path.substring(from.length)}'
        : path;
    folders = [for (final f in folders) moved(f)]
      ..sort(NoteStore.compareFolders);
    notes = [for (final n in notes) _note(moved(n.path), n.text)];
    notifyListeners();
  }

  @override
  Future<void> deleteFolders(List<String> deleted) async {
    if (failing) throw const FileSystemException('refus');
    folderActions.add('supprimer ${deleted.join(' ')}');
    bool inside(String path) =>
        deleted.any((folder) => path == folder || path.startsWith('$folder/'));
    folders = [
      for (final f in folders)
        if (!inside(f)) f,
    ];
    trash = [
      for (final n in notes)
        if (inside(n.path)) n,
      ...trash,
    ];
    notes = [
      for (final n in notes)
        if (!inside(n.path)) n,
    ];
    notifyListeners();
  }

  @override
  Future<String> moveNote(String path, String folder) async {
    if (failing) throw const FileSystemException('plein');
    final name = path.split('/').last;
    final moved = folder.isEmpty ? name : '$folder/$name';
    folderActions.add('déplacer $path $moved');
    notes = [for (final n in notes) n.path == path ? _note(moved, n.text) : n];
    notifyListeners();
    return moved;
  }

  @override
  Future<void> moveNotes(List<String> paths, String folder) async {
    for (final path in paths) {
      await moveNote(path, folder);
    }
  }

  @override
  Future<void> moveAllToTrash(List<String> paths) async {
    if (failing) throw const FileSystemException('plein');
    for (final path in paths) {
      await moveToTrash(path);
    }
  }

  @override
  Future<void> restore(List<String> paths) async {
    if (failing) throw const FileSystemException('plein');
    notes = [
      for (final note in trash)
        if (paths.contains(note.path)) _note(note.path, note.text),
      ...notes,
    ];
    trash = [
      for (final note in trash)
        if (!paths.contains(note.path)) note,
    ];
    notifyListeners();
  }

  @override
  Future<void> deleteForever(List<String> paths) async {
    if (failing) throw const FileSystemException('plein');
    trash = [
      for (final note in trash)
        if (!paths.contains(note.path)) note,
    ];
    notifyListeners();
  }
}

/// Retient les commits et rend les résultats de synchronisation prévus.
class FakeGit implements GitEngine {
  final commits = <List<String>>[];
  final messages = <String>[];
  final remotes = <SyncRemote>[];
  Object? failure;
  SyncResult result = const SyncResult(SyncOutcome.upToDate, hostKey: 'hote');

  @override
  Future<void> init() async {}

  @override
  Future<bool> commit(List<String> paths, {required String message}) async {
    commits.add(paths);
    messages.add(message);
    return true;
  }

  /// Avec [failure], seul [resolve] échoue.
  bool resolveOnly = false;

  @override
  Future<SyncResult> sync(SyncRemote remote) async {
    remotes.add(remote);
    if (failure case final failure? when !resolveOnly) throw failure;
    return result;
  }

  /// Choix et messages reçus par [resolve].
  final resolutions = <Map<String, ConflictChoice>>[];

  @override
  Future<void> resolve(
    Map<String, ConflictChoice> choices, {
    required String message,
  }) async {
    if (failure case final failure?) throw failure;
    resolutions.add(choices);
    messages.add(message);
  }

  /// Nombre d'appels à [removeRemote].
  int removedRemotes = 0;

  @override
  Future<void> removeRemote() async => removedRemotes++;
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

/// GitHub simulé pour l'assistant (S13) : un compte et son espace éventuel.
class FakeGitHub implements GitHubApi, GitHubAccess {
  /// Réponses à venir de [checkCode] ; ensuite, le code est accepté.
  final answers = <CodeAnswer>[];
  bool installed = true;

  /// Espaces du compte, par nom.
  final spaces = <String, GitHubSpaceState>{};

  /// Espaces qui contiennent déjà des notes.
  final withNotes = <String>{};

  /// Espaces que Notium n'est pas autorisé à voir.
  final hidden = <String>{};

  /// Notium est autorisé sur tout le compte (« All repositories »).
  bool everywhere = false;
  String login = 'moi';

  /// Raccourci pour `notium-notes`.
  set space(GitHubSpaceState state) => state == GitHubSpaceState.missing
      ? spaces.remove(githubSpaceName)
      : spaces[githubSpaceName] = state;

  /// État rendu par la création de l'espace.
  GitHubSpaceState created = GitHubSpaceState.usable;

  /// Clés déjà prises par un autre espace.
  final takenKeys = <String>[];

  /// Erreur du prochain appel qui porte ce nom.
  final failures = <String, Object>{};

  /// Appels reçus, dans l'ordre, sauf les attentes.
  final calls = <String>[];
  final keys = <(String title, String publicKey)>[];

  /// Espace de chaque clé de [keys].
  final keySpaces = <String>[];
  int codes = 0;
  int codeChecks = 0;
  bool forgotten = false;

  void _call(String name) {
    calls.add(name);
    if (failures.remove(name) case final error?) throw error;
  }

  @override
  Future<GitHubCode> requestCode() async {
    _call('code');
    forgotten = false;
    return GitHubCode(
      userCode: 'ABCD-000${++codes}',
      deviceCode: 'secret',
      page: 'https://github.com/login/device',
      interval: const Duration(milliseconds: 10),
    );
  }

  @override
  Future<CodeAnswer> checkCode(GitHubCode code) async {
    codeChecks++;
    if (failures.remove('attente') case final error?) throw error;
    return answers.isEmpty ? CodeAccepted(this) : answers.removeAt(0);
  }

  void _use(String name) {
    if (forgotten) throw StateError('accès oublié');
    _call(name);
  }

  @override
  Future<bool> isInstalled() async {
    if (forgotten) throw StateError('accès oublié');
    return installed;
  }

  @override
  Future<String> account() async {
    if (forgotten) throw StateError('accès oublié');
    return login;
  }

  @override
  Future<({List<GitHubSpace> spaces, bool complete})> listSpaces() async {
    _use('lister');
    final list = [
      for (final MapEntry(key: name, value: state) in spaces.entries)
        GitHubSpace(
          // Le contenu n'est pas connu à ce moment.
          state == GitHubSpaceState.foreign ? GitHubSpaceState.usable : state,
          owner: login,
          name: name,
        ),
    ];
    return (spaces: list, complete: everywhere);
  }

  @override
  Future<GitHubSpace> findSpace(String name) async {
    _use('chercher $name');
    return GitHubSpace(
      spaces[name] ?? GitHubSpaceState.missing,
      owner: login,
      name: name,
      hasNotes: withNotes.contains(name),
    );
  }

  @override
  Future<GitHubSpace> createSpace(String name) async {
    _use('créer $name');
    final taken = hidden.contains(name) || spaces.containsKey(name);
    if (!taken) spaces[name] = created;
    return GitHubSpace(
      taken ? GitHubSpaceState.unreachable : created,
      owner: login,
      name: name,
    );
  }

  @override
  Future<({AddKeyResult result, String title})> addKey(
    GitHubSpace space, {
    required String title,
    required String publicKey,
  }) async {
    _use('clé');
    if (takenKeys.contains(publicKey)) {
      return (result: AddKeyResult.usedElsewhere, title: title);
    }
    for (final (known, key) in keys) {
      if (key == publicKey) {
        return (result: AddKeyResult.alreadyThere, title: known);
      }
    }
    keys.add((title, publicKey));
    keySpaces.add(space.name);
    return (result: AddKeyResult.added, title: title);
  }

  @override
  void forget() => forgotten = true;
}

/// Appareil simulé : retient les pages ouvertes.
class FakeDevice implements DeviceInfo {
  final pages = <String>[];
  bool hasBrowser = true;

  @override
  Future<bool> openPage(String url) async {
    pages.add(url);
    return hasBrowser;
  }

  @override
  Future<String> name() async => 'Galaxy A54';
}
