import 'dart:async';
import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'app/notes_controller.dart';
import 'app/notium_app.dart';
import 'app/settings/app_settings.dart';
import 'app/settings/preferences_store.dart';
import 'app/update_check.dart';
import 'core/git/git2dart_engine.dart';
import 'core/git/git_engine.dart';
import 'core/index/sqlite_note_index.dart';
import 'core/log/app_log.dart';
import 'core/notes/note_store.dart';
import 'core/ssh/reachability.dart';
import 'core/ssh/ssh_key_store.dart';
import 'core/updates/latest_version.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load(JsonFilePreferencesStore());
  final support = await getApplicationSupportDirectory();
  final folder = notesDirectory(support);
  // Journal local (S15) : 7 jours, purgé au démarrage (CA-S15-2).
  final log = FileAppLog(Directory(p.join(support.path, 'logs')));
  unawaited(log.purge());
  final previousOnError = FlutterError.onError;
  FlutterError.onError = (details) {
    unawaited(log.error('erreur', details.exception));
    previousOnError?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(log.error('erreur', error));
    return false;
  };
  final notes = NotesController(
    store: NoteStore(folder),
    git: Git2dartEngine(
      folder.path,
      author: () =>
          GitAuthor(name: settings.authorName, email: settings.authorEmail),
    ),
    keys: const SecureSshKeyStore(),
    settings: settings,
    log: log,
    reachability: const SocketReachability(),
    // Index jetable, hors du dépôt des notes (D-39, Annexe C.2).
    index: SqliteNoteIndex(File(p.join(support.path, 'index', 'notes.sqlite'))),
  );
  unawaited(notes.start());
  // Au plus une fois par jour, sans retarder l'ouverture (§8.5).
  final updates = UpdateChecker(
    settings: settings,
    source: WebLatestVersionSource(),
    installed: publishedVersion(),
  );
  unawaited(updates.check());
  // Purge de la corbeille relancée au retour au premier plan (D-32).
  AppLifecycleListener(
    onResume: () {
      unawaited(notes.resumed());
      unawaited(updates.check());
    },
  );
  runApp(NotiumApp(settings: settings, notes: notes));
}
