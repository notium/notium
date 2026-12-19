import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/ssh/ssh_address.dart';

import '../fakes.dart';

void main() {
  late Directory temp;
  late FakeGit git;
  late AppSettings settings;
  late NotesController notes;
  final address = SshAddress.tryParse('git@example.org:moi/notes.git')!;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('notium_controller');
    git = FakeGit();
    settings = await AppSettings.load(MemoryPreferencesStore());
    notes = NotesController(
      store: NoteStore(notesDirectory(temp)),
      git: git,
      keys: MemoryKeyStore(),
      settings: settings,
    );
    await notes.start();
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test('CA-7.3-2 : chaque opération fait un commit, sans distant', () async {
    final path = (await notes.save('un'))!;
    await notes.save('deux', path: path);
    await notes.moveToTrash(path);
    expect(git.commits, [
      [path],
      [path],
      [path, '.trash/$path'],
    ]);
    expect(git.remotes, isEmpty);
    expect(notes.notes, isEmpty);
    expect(
      File('${notesDirectory(temp).path}/.trash/$path').readAsStringSync(),
      'deux',
    );
  });

  test('une note vide ne crée ni fichier ni commit', () async {
    expect(await notes.save('  '), isNull);
    expect(git.commits, isEmpty);
  });

  test('après le reliage, chaque enregistrement synchronise avec la clé du '
      'serveur retenue', () async {
    await notes.connect(address);
    expect(notes.syncConfigured, isTrue);
    await notes.save('un');
    await syncSettled(notes);
    expect(git.remotes, hasLength(2));
    expect(git.remotes.last.knownHostKey, 'hote');
    expect(notes.syncStatus, SyncStatus.idle);
  });

  test('CA-S13-2 : un reliage raté ne retient pas l\'adresse', () async {
    git.failure = const GitFailure('refus');
    await expectLater(notes.connect(address), throwsA(isA<GitFailure>()));
    expect(notes.syncConfigured, isFalse);
    expect(notes.syncStatus, SyncStatus.failed);
  });

  test(
    'CA-7.3-1 : un échec est visible, puis la synchronisation reprend',
    () async {
      await notes.connect(address);
      git.failure = const GitFailure('hors ligne');
      await notes.sync();
      expect(notes.syncStatus, SyncStatus.failed);
      git.failure = null;
      await notes.sync();
      expect(notes.syncStatus, SyncStatus.idle);
    },
  );

  test('bug du 19/12/2026 : une autre clé du serveur, acceptée par '
      'known_hosts, remplace la clé enregistrée', () async {
    await notes.connect(address);
    expect(settings.syncHostKey, 'hote');
    git.result = const SyncResult(SyncOutcome.upToDate, hostKey: 'ed25519');
    await notes.sync();
    expect(notes.syncStatus, SyncStatus.idle);
    expect(settings.syncHostKey, 'ed25519');
    expect(settings.syncAddress, address.url);
    // La synchronisation suivante attend la nouvelle clé.
    await notes.sync();
    expect(git.remotes.last.knownHostKey, 'ed25519');
  });

  test('bug du 17/12/2026 : supprimer toutes les notes garde la '
      'synchronisation configurée', () async {
    await notes.connect(address);
    final a = (await notes.save('un'))!;
    final b = (await notes.save('deux'))!;
    await notes.moveToTrash(a);
    await notes.moveToTrash(b);
    // Laisse finir les synchronisations lancées par chaque opération.
    await syncSettled(notes);
    expect(notes.syncStatus, SyncStatus.idle);

    expect(notes.notes, isEmpty);
    expect(notes.syncConfigured, isTrue);
    expect(settings.syncAddress, address.url);
    expect(settings.syncHostKey, 'hote');

    final before = git.remotes.length;
    await notes.sync();
    expect(git.remotes, hasLength(before + 1));
    expect(git.remotes.last.address.url, address.url);
  });

  test(
    'bug du 17/12/2026 : une note supprimée apparaît dans la corbeille',
    () async {
      final path = (await notes.save('à jeter'))!;
      await notes.moveToTrash(path);
      expect(notes.trash.map((n) => n.path), [path]);
      expect(notes.trash.single.text, 'à jeter');
    },
  );

  test('CA-S14-1 : un conflit est signalé', () async {
    await notes.connect(address);
    git.result = const SyncResult(SyncOutcome.conflict);
    await notes.sync();
    expect(notes.syncStatus, SyncStatus.conflict);
  });

  test('S14 (18/12/2026) : les notes en conflit sont gardées, puis la '
      'résolution fait un commit dédié et synchronise', () async {
    await notes.connect(address);
    const conflict = SyncConflict('n.md', local: 'ici', remote: 'là-bas');
    git.result = const SyncResult(SyncOutcome.conflict, conflicts: [conflict]);
    await notes.sync();
    expect(notes.conflicts.single.path, 'n.md');

    git.result = const SyncResult(SyncOutcome.pushed);
    final syncs = git.remotes.length;
    expect(await notes.resolveConflicts({'n.md': ConflictChoice.both}), isTrue);
    expect(git.resolutions.single, {'n.md': ConflictChoice.both});
    expect(git.messages.last, 'Résolution de conflit : n.md');
    expect(git.remotes, hasLength(syncs + 1));
    expect(notes.conflicts, isEmpty);
    expect(notes.syncStatus, SyncStatus.idle);
  });

  test('S14 : si les conflits ont changé, ils sont relus', () async {
    await notes.connect(address);
    git.result = const SyncResult(
      SyncOutcome.conflict,
      conflicts: [SyncConflict('n.md', local: 'a', remote: 'b')],
    );
    await notes.sync();
    git
      ..failure = const ConflictsChanged()
      ..resolveOnly = true;
    git.result = const SyncResult(
      SyncOutcome.conflict,
      conflicts: [SyncConflict('m.md', local: 'a', remote: 'b')],
    );
    expect(
      await notes.resolveConflicts({'n.md': ConflictChoice.local}),
      isFalse,
    );
    expect(notes.conflicts.single.path, 'm.md');
    expect(notes.syncStatus, SyncStatus.conflict);
  });

  test('bug du 18/12/2026 : une autre erreur de résolution n\'est pas '
      'présentée comme des notes changées', () async {
    await notes.connect(address);
    git.result = const SyncResult(
      SyncOutcome.conflict,
      conflicts: [SyncConflict('n.md', local: 'a', remote: 'b')],
    );
    await notes.sync();
    git
      ..failure = const GitFailure('current tip is not the first parent')
      ..resolveOnly = true;
    await expectLater(
      notes.resolveConflicts({'n.md': ConflictChoice.local}),
      throwsA(isA<GitFailure>()),
    );
    expect(notes.conflicts.single.path, 'n.md');
  });
}

/// Attend la fin des synchronisations lancées en tâche de fond.
///
/// La synchronisation lit le disque : `pumpEventQueue` ne suffit pas à la
/// voir finir de façon fiable (échec en CI le 18/12/2026), on attend donc
/// en temps réel, avec une limite.
Future<void> syncSettled(NotesController notes) async {
  final limit = DateTime.now().add(const Duration(seconds: 10));
  do {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  } while (notes.syncStatus == SyncStatus.running &&
      DateTime.now().isBefore(limit));
}
