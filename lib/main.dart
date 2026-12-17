import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:path_provider/path_provider.dart';

import 'app/notes_controller.dart';
import 'app/notium_app.dart';
import 'app/settings/app_settings.dart';
import 'app/settings/preferences_store.dart';
import 'core/git/git2dart_engine.dart';
import 'core/notes/note_store.dart';
import 'core/ssh/ssh_key_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = await AppSettings.load(JsonFilePreferencesStore());
  final folder = notesDirectory(await getApplicationSupportDirectory());
  final notes = NotesController(
    store: NoteStore(folder),
    git: Git2dartEngine(folder.path),
    keys: const SecureSshKeyStore(),
    settings: settings,
  );
  unawaited(notes.start());
  runApp(NotiumApp(settings: settings, notes: notes));
}
