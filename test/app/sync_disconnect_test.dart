// Demandé par Bertrand le 18/12/2026 : dissocier le service de
// synchronisation (CA-S12-3) et choisir le dossier des nouvelles notes (S11).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/ssh/ssh_address.dart';

import '../fakes.dart';
import 'notes_controller_test.dart' show syncSettled;

void main() {
  late Directory temp;
  late FakeGit git;
  late MemoryPreferencesStore prefs;
  late AppSettings settings;
  late NotesController notes;
  final address = SshAddress.tryParse('git@example.org:moi/notes.git')!;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('notium_disconnect');
    git = FakeGit();
    prefs = MemoryPreferencesStore();
    settings = await AppSettings.load(prefs);
    notes = NotesController(
      store: NoteStore(notesDirectory(temp)),
      git: git,
      keys: MemoryKeyStore(),
      settings: settings,
    );
    await notes.start();
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test('CA-S12-3 : dissocier garde toutes les notes et tout l\'historique, '
      'et la synchronisation redevient non configurée', () async {
    await notes.connect(address);
    final a = (await notes.save('un'))!;
    await notes.save('deux');
    await syncSettled(notes);
    final commits = git.commits.length;
    final syncs = git.remotes.length;

    await notes.disconnect();

    expect(notes.syncConfigured, isFalse);
    expect(notes.syncStatus, SyncStatus.idle);
    expect(settings.syncAddress, isNull);
    expect(settings.syncHostKey, isNull);
    expect(git.removedRemotes, 1);
    expect(git.commits, hasLength(commits), reason: 'aucun commit retiré');
    expect(notes.notes, hasLength(2));
    expect(File('${notesDirectory(temp).path}/$a').readAsStringSync(), 'un');
    // L'oubli est enregistré.
    final reloaded = await AppSettings.load(prefs);
    expect(reloaded.syncAddress, isNull);

    // Ensuite, les opérations restent locales.
    await notes.save('trois');
    await syncSettled(notes);
    expect(git.remotes, hasLength(syncs));
    expect(git.commits, hasLength(commits + 1));
  });

  test('après dissociation, un nouveau reliage repart de zéro', () async {
    await notes.connect(address);
    await notes.disconnect();
    final other = SshAddress.tryParse('git@example.org:moi/autre.git')!;
    await notes.connect(other);
    expect(settings.syncAddress, other.url);
    expect(git.remotes.last.address.url, other.url);
    expect(git.remotes.last.knownHostKey, isNull);
  });

  test(
    'S11 : une nouvelle note va dans le dossier choisi dans les réglages',
    () async {
      await settings.setDefaultFolder('Boîte');
      final path = (await notes.save('un'))!;
      expect(path, startsWith('Boîte/'));
      // Un dossier donné explicitement l'emporte.
      expect(await notes.save('deux', folder: ''), isNot(contains('/')));
      expect(await notes.save('trois', folder: 'Autre'), startsWith('Autre/'));

      await settings.setDefaultFolder('');
      expect(settings.defaultFolder, '');
      expect(await notes.save('quatre'), isNot(contains('/')));
    },
  );

  test(
    'CA-S11-2 : auteur par défaut, modifiable, et vide redonne le défaut',
    () async {
      expect(settings.authorName, 'Notium');
      expect(settings.authorEmail, 'notium@notium.org');
      await settings.setAuthor(name: ' Bertrand ', email: 'b@example.org');
      expect(settings.authorName, 'Bertrand');
      expect(settings.authorEmail, 'b@example.org');
      expect((await AppSettings.load(prefs)).authorName, 'Bertrand');
      await settings.setAuthor(name: '', email: '  ');
      expect(settings.authorName, 'Notium');
      expect(settings.authorEmail, 'notium@notium.org');
    },
  );
}
