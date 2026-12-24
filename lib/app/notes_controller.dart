import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../core/git/git_engine.dart';
import '../core/index/note_index.dart';
import '../core/index/note_search.dart';
import '../core/log/app_log.dart';
import '../core/notes/names.dart';
import '../core/notes/note_files.dart';
import '../core/notes/note_images.dart';
import '../core/notes/note_store.dart';
import '../core/notes/note_voices.dart';
import '../core/notes/tags.dart';
import '../core/notes/trash_purge.dart';
import '../core/ssh/reachability.dart';
import '../core/ssh/ssh_address.dart';
import '../core/ssh/ssh_key.dart';
import '../core/ssh/ssh_key_store.dart';
import 'settings/app_settings.dart';

enum SyncStatus {
  idle,
  running,
  failed,
  conflict,

  /// Le serveur est injoignable : pas de connexion. La synchronisation
  /// reprend d'elle-même quand il redevient joignable.
  offline,
}

/// Relie les écrans aux couches des notes, de Git et de la clé SSH.
///
/// Chaque opération écrit le fichier, crée un commit local (D-16), puis lance
/// la synchronisation si un service distant est configuré (§7.3).
class NotesController extends ChangeNotifier {
  NotesController({
    required this._store,
    required this._git,
    required this._keys,
    required this._settings,
    AppLog? log,
    this._reachability = const AlwaysReachable(),
    this.offlineRetry = const Duration(seconds: 10),
    NoteIndex? index,
    this._clock = DateTime.now,
  }) : log = log ?? MemoryAppLog(),
       _index = index ?? MemoryNoteIndex();

  /// Index de recherche (D-39), tenu à jour à chaque rechargement des notes.
  final NoteIndex _index;

  /// Horloge : remplacée dans les tests de la purge (CA-8.1-2, CA-8.1-5).
  final DateTime Function() _clock;

  /// Heure de la dernière purge de la corbeille, réussie ou non.
  DateTime? _lastPurge;

  final Reachability _reachability;

  /// Intervalle entre deux essais de connexion, hors connexion.
  final Duration offlineRetry;
  Timer? _retry;

  /// Journal local de l'application (S15).
  final AppLog log;

  final NoteStore _store;
  final GitEngine _git;
  final SshKeyStore _keys;
  final AppSettings _settings;

  late final Future<void> _ready = _prepare();
  bool _syncAgain = false;
  bool _disposed = false;

  List<Note> notes = const [];

  /// Notes de la corbeille, la plus récemment supprimée en premier (S16).
  List<Note> trash = const [];

  /// Dossiers de notes, dans l'ordre de l'arbre (S07).
  List<String> folders = const [];

  /// Tags des notes (hors corbeille), avec leur nombre de notes, triés par
  /// nom, dans l'ordre d'un dictionnaire (S09). Prototype : calculé en mémoire ; l'index local (D-39) le
  /// remplacera.
  Map<String, int> get tags {
    if (!identical(_tagsOf, notes)) {
      final counts = <String, int>{};
      for (final note in notes) {
        for (final tag in noteTags(note.text)) {
          counts[tag] = (counts[tag] ?? 0) + 1;
        }
      }
      _tags = Map.fromEntries(
        counts.entries.toList()..sort((a, b) => compareNames(a.key, b.key)),
      );
      _tagsOf = notes;
    }
    return _tags;
  }

  List<Note>? _tagsOf;
  Map<String, int> _tags = const {};
  SyncStatus syncStatus = SyncStatus.idle;

  /// Notes modifiées ici et sur le service distant, à départager dans
  /// l'écran S14. Vide hors de l'état [SyncStatus.conflict].
  List<SyncConflict> conflicts = const [];

  /// Cause du dernier échec, montrée seulement dans l'assistant S13.
  Object? syncError;

  bool get syncConfigured => _settings.syncAddress != null;

  /// Adresse du service relié, ou null.
  String? get syncAddress => _settings.syncAddress;

  /// Vrai quand l'hébergeur refuse la clé de cet appareil (D-60) : il faut
  /// reconnecter, réessayer ne suffit pas.
  bool get accessLost =>
      syncStatus == SyncStatus.failed && syncError is AccessDenied;

  /// Crée le dossier et le dépôt local au premier lancement, puis charge les
  /// notes. L'erreur éventuelle est rendue par la première opération.
  Future<void> start() async {
    try {
      await _ready;
      unawaited(log.info('démarrage', '${notes.length} notes'));
    } catch (error) {
      unawaited(log.error('démarrage', error));
      _setSync(SyncStatus.failed, error);
      return;
    }
    await _purgeQuietly();
    await _deleteLeftFiles();
    await sync();
  }

  /// Retour au premier plan : relance la purge si la dernière a plus de
  /// 24 h (D-32, CA-8.1-5).
  Future<void> resumed() async {
    final last = _lastPurge;
    if (last == null || _clock().difference(last) <= trashPurgeInterval) {
      return;
    }
    await _purgeQuietly();
    await sync();
  }

  /// Purge sans interrompre le démarrage : un échec est journalisé, et la
  /// note reste dans la corbeille jusqu'à la purge suivante.
  Future<void> _purgeQuietly() async {
    try {
      await purgeTrash();
    } catch (error) {
      unawaited(log.error('purge de la corbeille', error));
    }
  }

  /// Supprime définitivement les notes de la corbeille supprimées depuis plus
  /// de 30 jours (§8.1), avec leurs images qu'aucune autre note n'utilise, en
  /// **un seul commit** dédié (CA-8.1-3). Le commit est local, envoyé à la
  /// synchronisation suivante ; sans service distant, la purge a lieu de même
  /// (CA-8.1-4). Rend le nombre de notes purgées.
  Future<int> purgeTrash() async {
    await _ready;
    final now = _clock();
    _lastPurge = now;
    final expired = [for (final note in expiredTrash(trash, now)) note.path];
    if (expired.isEmpty) return 0;
    final texts = {
      for (final note in trash)
        if (expired.contains(note.path)) note.path: note.text,
    };
    await _trashAction(
      expired,
      _store.deleteFromTrash,
      (names) => 'Purge de la corbeille (plus de 30 jours) : $names',
      cleanup: (done) =>
          _deleteUnusedImages([for (final path in done) ?texts[path]]),
      syncAfter: false,
    );
    return expired.length;
  }

  Future<void> _prepare() async {
    await _store.root.create(recursive: true);
    await _git.init();
    await _reload();
  }

  Future<void> _reload() async {
    notes = await _store.list();
    trash = await _store.listTrash();
    folders = await _store.listFolders();
    _notify();
    // Sans attendre : une recherche passe après la mise à jour en cours.
    unawaited(_updateIndex(notes));
  }

  Future<void> _updateIndex(List<Note> notes) async {
    try {
      await _index.update(notes);
    } catch (error) {
      unawaited(log.error('index', error));
    }
  }

  /// Notes qui contiennent [query], parmi toutes les notes quel que soit le
  /// dossier affiché (D-44), dans l'ordre de la liste. À partir de 3
  /// caractères, le texte complet est cherché par l'index ; avec 1 ou 2
  /// caractères, seuls les titres et extraits (D-45). Ni la casse ni les
  /// accents ne comptent (CA-S06-1).
  Future<List<Note>> search(String query) async {
    final term = query.trim();
    if (term.isEmpty) return notes;
    if (term.runes.length < fullTextMinLength) {
      return searchSummaries(notes, term);
    }
    final current = notes;
    try {
      final paths = await _index.search(term);
      return [
        for (final note in current)
          if (paths.contains(note.path)) note,
      ];
    } catch (error) {
      // Index indisponible : la recherche reste juste, en mémoire.
      unawaited(log.error('index', error));
      return searchFullText(current, term);
    }
  }

  /// Enregistre une note et rend son chemin ; crée la note si [path] est nul,
  /// dans [folder] ('' pour la racine), par défaut le dossier des nouvelles
  /// notes choisi dans les réglages (S11). Rend null si une nouvelle note est
  /// vide (CA-S03-7).
  ///
  /// Les [images] ajoutées depuis le dernier enregistrement (chemins rendus
  /// par [addImage]) entrent dans le même commit que la note (§8.3). Les
  /// fichiers [removed], retirés du texte, sont supprimés dans ce commit, sauf
  /// ceux qu'une note utilise encore (demande de Bertrand du 22/12/2026).
  Future<String?> save(
    String text, {
    String? path,
    List<String> images = const [],
    List<String> removed = const [],
    String? folder,
  }) async {
    final saved =
        path ??
        await _store.create(text, folder: folder ?? _settings.defaultFolder);
    if (saved == null) return null;
    if (path != null) await _store.update(path, text);
    await _ready;
    await _git.commit([
      saved,
      ...images,
      ...await _deleteUnusedFiles(removed),
    ], message: path == null ? 'Ajout : $saved' : 'Mise à jour : $saved');
    unawaited(log.info(path == null ? 'note créée' : 'note modifiée'));
    await _reload();
    unawaited(sync());
    return saved;
  }

  /// Copie l'image [source] dans `.notium_img/AAAA/MM/JJ/` et rend son
  /// chemin dans le dépôt. Elle est commitée avec la note à son
  /// enregistrement (voir [save]) ; sinon, [discardImages] la retire.
  Future<String> addImage(File source) async {
    await _ready;
    return _store.addImage(source);
  }

  /// Chemin dans le dépôt et fichier d'un nouvel enregistrement vocal, à
  /// écrire par l'enregistreur. Comme une image, il est commité avec la note
  /// à son enregistrement ; sinon, [discardImages] le retire.
  Future<(String path, File file)> newVoiceFile(String extension) async {
    await _ready;
    final path = await _store.newVoicePath(extension);
    return (path, File(_store.absolute(path)));
  }

  /// Fichier local d'un enregistrement vocal désigné dans une note, ou null.
  File? voiceFile(String src) =>
      NoteVoices.resolve(src, root: _store.root.path);

  /// Retire des images copiées mais jamais enregistrées avec leur note.
  Future<void> discardImages(List<String> images) async {
    await _deleteUnusedFiles(images);
  }

  /// Supprime, en un commit, ceux des fichiers [files] (images et
  /// enregistrements déjà enregistrés, retirés d'une note) qu'aucune note
  /// n'utilise plus. Un échec est journalisé, sans gêner l'utilisateur : la
  /// note, elle, est déjà enregistrée.
  Future<void> deleteUnusedFiles(List<String> files) async {
    await _ready;
    if (await _deleteAndCommit(files)) unawaited(sync());
  }

  /// Rend false s'il n'y avait rien à supprimer.
  Future<bool> _deleteAndCommit(List<String> files) async {
    final deleted = await _deleteUnusedFiles(files);
    if (deleted.isEmpty) return false;
    try {
      final names = deleted.map(p.posix.basename).join(', ');
      await _git.commit(deleted, message: 'Suppression de fichiers : $names');
    } catch (error) {
      unawaited(log.info('fichiers retirés : échec', '${error.runtimeType}'));
    }
    return true;
  }

  /// Fichiers à supprimer laissés par la session précédente, arrêtée avant la
  /// fermeture de la note.
  late List<String> _leftFiles = _settings.filesToDelete;

  /// Fichiers retirés du texte de la note ouverte.
  List<String> _removedFiles = const [];

  /// Retient hors du dépôt les fichiers [files] retirés du texte de la note
  /// ouverte, pour que [start] les supprime si l'application est arrêtée avant
  /// sa fermeture (demande de Bertrand du 22/12/2026). Une liste vide les
  /// oublie. Un échec est journalisé : il ne doit pas gêner l'enregistrement.
  Future<void> rememberRemovedFiles(List<String> files) async {
    // Lus d'abord : ceux de la session précédente ne sont pas oubliés, même si
    // une note est enregistrée avant la fin du démarrage.
    final left = _leftFiles;
    _removedFiles = files;
    try {
      await _settings.setFilesToDelete({...left, ...files}.toList());
    } catch (error) {
      unawaited(log.info('fichiers retirés : échec', '${error.runtimeType}'));
    }
  }

  /// Termine le nettoyage que la session précédente n'a pas pu faire, dans un
  /// commit envoyé à la synchronisation suivante.
  Future<void> _deleteLeftFiles() async {
    if (_leftFiles.isEmpty) return;
    await _deleteAndCommit(_leftFiles);
    _leftFiles = const [];
    await rememberRemovedFiles(_removedFiles);
  }

  /// Fichier local d'une image de la note [notePath], ou null (§8.3).
  File? imageFile(String src, {String? notePath}) =>
      NoteImages.resolve(src, root: _store.root.path, notePath: notePath);

  /// Déplace une note vers la corbeille (§8.1) ; [purgeTrash] l'y supprime
  /// après 30 jours.
  Future<void> moveToTrash(String path) async {
    await _ready;
    final trashed = await _store.moveToTrash(path);
    await _git.commit([
      path,
      trashed,
    ], message: 'Déplacement vers la corbeille : $path');
    await _reload();
    unawaited(sync());
  }

  /// Déplace plusieurs notes vers la corbeille (S05, S09), en un seul commit
  /// dont le message ne contient que les noms de fichiers (D-29).
  Future<void> moveAllToTrash(List<String> paths) => _trashAction(
    paths,
    _store.moveToTrash,
    (names) => 'Déplacement vers la corbeille : $names',
  );

  /// Remet des notes de la corbeille à leur place d'origine (S16), en un seul
  /// commit dont le message ne contient que les noms de fichiers (D-29).
  Future<void> restore(List<String> paths) => _trashAction(
    paths,
    _store.restore,
    (names) => 'Restauration depuis la corbeille : $names',
  );

  /// Supprime définitivement des notes de la corbeille (S16), en un seul
  /// commit (D-29). Leurs images sous `.notium_img` partent dans le même
  /// commit (§8.1), sauf celles qu'une autre note utilise encore.
  Future<void> deleteForever(List<String> paths) async {
    final texts = {
      for (final note in trash)
        if (paths.contains(note.path)) note.path: note.text,
    };
    await _trashAction(
      paths,
      _store.deleteFromTrash,
      (names) => 'Suppression définitive : $names',
      cleanup: (done) =>
          _deleteUnusedImages([for (final path in done) ?texts[path]]),
    );
  }

  /// Supprime les images et enregistrements de [texts] qu'aucune note
  /// restante n'utilise. Rend les chemins supprimés, pour le commit.
  Future<List<String>> _deleteUnusedImages(List<String> texts) =>
      _deleteUnusedFiles({
        for (final text in texts) ...NoteFiles.referencedIn(text),
      });

  /// Supprime ceux des images et enregistrements [files] qu'aucune note,
  /// listée, dans la corbeille ou en conflit, n'utilise, avec la transcription
  /// de chaque enregistrement supprimé. Rend les chemins supprimés, pour le
  /// commit. En cas d'erreur, le reste est gardé et l'opération en cours
  /// continue.
  Future<List<String>> _deleteUnusedFiles(Iterable<String> files) async {
    final candidates = files.toSet();
    final deleted = <String>[];
    if (candidates.isEmpty) return deleted;
    try {
      final texts = [
        for (final note in [
          ...await _store.list(),
          ...await _store.listTrash(),
        ])
          note.text,
        for (final conflict in conflicts) ...[
          ?conflict.local,
          ?conflict.remote,
        ],
      ];
      for (final file in candidates) {
        if (texts.any((text) => NoteFiles.isReferenced(text, file))) continue;
        await _store.discardImage(file);
        deleted.add(file);
        // La transcription posée par Notium BG à côté d'un enregistrement part
        // avec lui, dans le même commit (demandé par Bertrand le 19/12/2026).
        if (!_isVoice(file)) continue;
        final transcript = NoteVoices.transcriptPath(file);
        if (await File(_store.absolute(transcript)).exists()) {
          await _store.discardImage(transcript);
          deleted.add(transcript);
        }
      }
    } catch (error) {
      // Le type seul : le texte de l'erreur peut nommer un fichier.
      unawaited(log.info('fichiers retirés : échec', '${error.runtimeType}'));
    }
    return deleted;
  }

  static bool _isVoice(String path) => path.startsWith('${NoteVoices.folder}/');

  Future<void> _trashAction(
    List<String> paths,
    Future<String> Function(String path) action,
    String Function(String names) message, {
    Future<List<String>> Function(List<String> done)? cleanup,
    bool syncAfter = true,
  }) async {
    if (paths.isEmpty) return;
    await _ready;
    final touched = <String>[];
    final done = <String>[];
    try {
      for (final path in paths) {
        touched
          ..add(await action(path))
          ..add(path);
        done.add(path);
      }
    } finally {
      // Ce qui a déjà été fait est enregistré, même si une note échoue.
      if (done.isNotEmpty) {
        if (cleanup != null) touched.addAll(await cleanup(done));
        await _git.commit(touched, message: message(done.join(', ')));
        unawaited(log.info('corbeille', '${done.length} notes'));
      }
      await _reload();
    }
    if (syncAfter) unawaited(sync());
  }

  /// Crée le dossier [folder], en un commit (CA-S07-1).
  Future<void> createFolder(String folder) => _folderAction(
    () async => [await _store.createFolder(folder)],
    () => 'Création du dossier : $folder',
  );

  /// Renomme le dossier [from] en [to], avec son contenu, en un commit
  /// (CA-S07-1).
  Future<void> renameFolder(String from, String to) => _folderAction(
    () => _store.renameFolder(from, to),
    () => 'Renommage du dossier : $from → $to',
  );

  /// Supprime des dossiers et leurs sous-dossiers en un seul commit (CA-S07-1,
  /// D-29) : leurs notes partent dans la corbeille (CA-S07-2). Un dossier
  /// déjà compris dans un autre de la liste n'est traité qu'une fois.
  Future<void> deleteFolders(List<String> folders) {
    final roots = [
      for (final folder in folders)
        if (!folders.any((other) => p.posix.isWithin(other, folder))) folder,
    ];
    return _folderAction(() async {
      final touched = <String>[];
      for (final folder in roots) {
        touched.addAll(await _store.deleteFolder(folder));
      }
      return touched;
    }, () => 'Suppression du dossier : ${roots.join(', ')}');
  }

  /// Déplace la note [path] dans [folder] ('' pour la racine), en un commit,
  /// et rend son nouveau chemin (S03).
  Future<String> moveNote(String path, String folder) async {
    var moved = path;
    await _folderAction(() async {
      moved = await _store.moveNote(path, folder);
      return moved == path ? const [] : [path, moved];
    }, () => 'Déplacement : $path → $moved');
    return moved;
  }

  /// Déplace plusieurs notes dans [folder] ('' pour la racine), en un seul
  /// commit dont le message ne contient que les noms de fichiers (S17, D-29).
  /// Les notes déjà dans ce dossier ne changent pas.
  Future<void> moveNotes(List<String> paths, String folder) async {
    await _ready;
    final touched = <String>[];
    final done = <String>[];
    try {
      for (final path in paths) {
        final moved = await _store.moveNote(path, folder);
        if (moved == path) continue;
        touched.addAll([path, moved]);
        done.add(path);
      }
    } finally {
      // Ce qui a déjà été déplacé est enregistré, même si une note échoue.
      if (done.isNotEmpty) {
        final target = folder.isEmpty ? 'la racine' : folder;
        await _git.commit(
          touched,
          message: 'Déplacement vers $target : ${done.join(', ')}',
        );
        unawaited(log.info('dossiers', '${touched.length} fichiers'));
      }
      await _reload();
    }
    if (done.isNotEmpty) unawaited(sync());
  }

  Future<void> _folderAction(
    Future<List<String>> Function() action,
    String Function() message,
  ) async {
    await _ready;
    try {
      final touched = await action();
      if (touched.isEmpty) return;
      await _git.commit(touched, message: message());
      unawaited(log.info('dossiers', '${touched.length} fichiers'));
    } finally {
      await _reload();
    }
    unawaited(sync());
  }

  /// La clé publique à ajouter chez l'hébergeur. La paire est créée au premier
  /// appel ; la clé privée ne sort pas du coffre de la plateforme (CA-S12-1).
  Future<String> publicKey() async => (await deviceKeys()).publicKey;

  /// La paire de clés de cet appareil, créée au premier appel.
  Future<SshKeyPair> deviceKeys() => _loadOrCreateKeys();

  Future<SshKeyPair> _loadOrCreateKeys() async {
    final existing = await _keys.load();
    if (existing != null) return existing;
    final created = await generateEd25519KeyPair();
    await _keys.save(created);
    return created;
  }

  /// Relie le dépôt local à [address]. L'adresse n'est retenue que si la
  /// première synchronisation aboutit.
  ///
  /// Une nouvelle paire [keys] ne remplace l'ancienne qu'à ce moment (S13).
  /// [withGitHub] : l'assistant a tout préparé chez GitHub (D-58), où la clé
  /// s'appelle [keyTitle].
  Future<void> connect(
    SshAddress address, {
    SshKeyPair? keys,
    bool withGitHub = false,
    String? keyTitle,
  }) async {
    await _ready;
    _setSync(SyncStatus.running);
    try {
      final result = await _git.sync(
        SyncRemote(address: address, keys: keys ?? await _loadOrCreateKeys()),
      );
      if (keys != null) await _keys.save(keys);
      await _settings.setSyncRemote(
        address.url,
        hostKey: result.hostKey,
        withGitHub: withGitHub,
        keyTitle: keyTitle,
      );
      unawaited(log.info('reliage', result.outcome.name));
      await _finish(result);
    } catch (error) {
      unawaited(log.error('reliage', error));
      _setSync(SyncStatus.failed, error);
      rethrow;
    }
  }

  /// Dissocie le service de synchronisation (S12) : les notes et l'historique
  /// locaux restent intacts (CA-S12-3), et la synchronisation redevient « non
  /// configurée ». La clé SSH est gardée, pour un nouveau reliage.
  Future<void> disconnect() async {
    await _ready;
    _syncAgain = false;
    await _git.removeRemote();
    await _settings.clearSyncRemote();
    _stopRetrying();
    _setSync(SyncStatus.idle);
    unawaited(log.info('dissociation'));
  }

  /// Synchronise, si un service distant est configuré. Un échec ne perd rien :
  /// le prochain appel reprend (CA-7.3-1).
  Future<void> sync() async {
    final address = SshAddress.tryParse(_settings.syncAddress ?? '');
    if (address == null) return;
    if (syncStatus == SyncStatus.running || _probing) {
      if (!_probing) _syncAgain = true;
      return;
    }
    // Hors connexion, on vérifie d'abord sans rien changer à l'écran.
    if (syncStatus == SyncStatus.offline) {
      _probing = true;
      try {
        if (!await _reachability.canReach(address)) return;
      } finally {
        _probing = false;
      }
      _stopRetrying();
      unawaited(log.info('connexion rétablie'));
    }
    do {
      _syncAgain = false;
      _setSync(SyncStatus.running);
      try {
        await _ready;
        final keys = await _keys.load();
        if (keys == null) throw const GitFailure('SSH key not found');
        final result = await _git.sync(
          SyncRemote(
            address: address,
            keys: keys,
            knownHostKey: _settings.syncHostKey,
          ),
        );
        unawaited(log.info('synchronisation', result.outcome.name));
        // Autre clé du même serveur, reconnue par ~/.ssh/known_hosts : elle
        // devient la clé attendue (bug du 19/12/2026).
        if (result.hostKey case final hostKey?
            when hostKey != _settings.syncHostKey) {
          await _settings.setSyncRemote(address.url, hostKey: hostKey);
          unawaited(log.info('clé du serveur mise à jour'));
        }
        await _finish(result);
      } catch (error) {
        if (await _reachability.canReach(address)) {
          unawaited(log.error('synchronisation', error));
          _setSync(SyncStatus.failed, error);
        } else {
          unawaited(log.info('hors connexion'));
          _setSync(SyncStatus.offline, error);
          _syncAgain = false;
          _retry ??= Timer.periodic(offlineRetry, (_) => unawaited(sync()));
        }
      }
    } while (_syncAgain);
  }

  bool _probing = false;

  void _stopRetrying() {
    _retry?.cancel();
    _retry = null;
  }

  /// Garde, pour chaque note en conflit, la version choisie dans S14, en un
  /// seul commit dédié aux noms de fichiers (D-29), puis synchronise. Rend
  /// false si les conflits ont changé entre-temps : ils sont alors relus.
  /// Toute autre erreur est journalisée et transmise à l'écran, qui ne doit
  /// pas la présenter comme un changement des notes (bug du 18/12/2026).
  Future<bool> resolveConflicts(Map<String, ConflictChoice> choices) async {
    await _ready;
    try {
      await _git.resolve(
        choices,
        message: 'Résolution de conflit : ${choices.keys.join(', ')}',
      );
    } on ConflictsChanged catch (error) {
      unawaited(log.info('résolution de conflit', '$error'));
      await sync();
      return false;
    } catch (error) {
      unawaited(log.error('résolution de conflit', error));
      rethrow;
    }
    unawaited(log.info('résolution de conflit', '${choices.length} notes'));
    conflicts = const [];
    _setSync(SyncStatus.idle);
    await _reload();
    await sync();
    return true;
  }

  Future<void> _finish(SyncResult result) async {
    _stopRetrying();
    conflicts = result.conflicts;
    await _reload();
    _setSync(
      result.outcome == SyncOutcome.conflict
          ? SyncStatus.conflict
          : SyncStatus.idle,
    );
  }

  void _setSync(SyncStatus status, [Object? error]) {
    syncStatus = status;
    syncError = error;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _stopRetrying();
    unawaited(_index.close());
    super.dispose();
  }
}

/// Donne accès aux notes dans l'arbre des widgets.
class NotesScope extends InheritedNotifier<NotesController> {
  const NotesScope({
    super.key,
    required NotesController notes,
    required super.child,
  }) : super(notifier: notes);

  /// Le contrôleur, en suivant ses changements.
  static NotesController of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<NotesScope>()!.notifier!;

  /// Le contrôleur, sans suivre ses changements.
  static NotesController read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<NotesScope>()!.notifier!;
}

/// Dossier des notes, dans le stockage privé de l'application.
Directory notesDirectory(Directory support) =>
    Directory('${support.path}${Platform.pathSeparator}notes');
