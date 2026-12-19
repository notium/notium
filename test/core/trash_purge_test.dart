// Purge automatique de la corbeille (§8.1, D-07, D-17, D-32), demandée par
// Bertrand le 18/12/2026 : CA-8.1-2 à CA-8.1-5.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/notes/note_store.dart';

import '../fakes.dart';

void main() {
  late Directory temp;
  late Directory root;
  late FakeGit git;
  late DateTime now;
  final deletedAt = DateTime(2026, 11, 1, 12);

  setUp(() {
    temp = Directory.systemTemp.createTempSync('notium_purge');
    root = notesDirectory(temp);
    git = FakeGit();
    now = deletedAt;
  });
  tearDown(() => temp.deleteSync(recursive: true));

  /// Un contrôleur neuf, comme à un démarrage de l'application, sans service
  /// distant (CA-8.1-4).
  Future<NotesController> launch() async {
    final notes = NotesController(
      store: NoteStore(root),
      git: git,
      keys: MemoryKeyStore(),
      settings: await AppSettings.load(MemoryPreferencesStore()),
      clock: () => now,
    );
    await notes.start();
    return notes;
  }

  /// Écrit une note directement dans la corbeille, supprimée à [deleted].
  String trashed(String name, String text, DateTime deleted) {
    final file = File('${root.path}/.trash/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync(text);
    file.setLastModifiedSync(deleted);
    return name;
  }

  File image(String name) => File('${root.path}/.notium_img/2026/11/$name')
    ..createSync(recursive: true)
    ..writeAsStringSync(name);

  test(
    'CA-8.1-2 : à J+29 la note reste ; à J+31 le démarrage la purge',
    () async {
      root.createSync(recursive: true);
      trashed('a.md', 'A', deletedAt);

      now = deletedAt.add(const Duration(days: 29));
      var notes = await launch();
      expect(notes.trash.map((n) => n.path), ['a.md']);
      expect(git.commits, isEmpty);
      notes.dispose();

      now = deletedAt.add(const Duration(days: 31));
      notes = await launch();
      expect(notes.trash, isEmpty);
      expect(File('${root.path}/.trash/a.md').existsSync(), isFalse);
    },
  );

  test('CA-8.1-3 : un seul commit dédié pour toutes les notes purgées, avec '
      'leurs images', () async {
    root.createSync(recursive: true);
    image('a.jpg');
    image('commune.jpg');
    trashed('a.md', '![Image]({{notium_img}}/2026/11/a.jpg)\n', deletedAt);
    trashed('b.md', 'B', deletedAt);
    trashed('c.md', '![Image]({{notium_img}}/2026/11/commune.jpg)', deletedAt);
    final recent = trashed(
      'recente.md',
      '![Image]({{notium_img}}/2026/11/commune.jpg)',
      deletedAt.add(const Duration(days: 10)),
    );

    now = deletedAt.add(const Duration(days: 31));
    final notes = await launch();

    expect(git.commits, hasLength(1));
    expect(git.commits.single.toSet(), {
      'a.md',
      '.trash/a.md',
      'b.md',
      '.trash/b.md',
      'c.md',
      '.trash/c.md',
      '.notium_img/2026/11/a.jpg',
    });
    expect(git.messages.single, startsWith('Purge de la corbeille'));
    expect(git.messages.single, isNot(contains('![Image]')));
    expect(notes.trash.map((n) => n.path), [recent]);
    expect(
      File('${root.path}/.notium_img/2026/11/a.jpg').existsSync(),
      isFalse,
    );
    // Encore utilisée par une note de la corbeille non purgée.
    expect(
      File('${root.path}/.notium_img/2026/11/commune.jpg').existsSync(),
      isTrue,
    );
  });

  test('CA-8.1-4 : sans service distant, la purge a lieu', () async {
    root.createSync(recursive: true);
    trashed('a.md', 'A', deletedAt);
    now = deletedAt.add(const Duration(days: 40));
    final notes = await launch();
    expect(notes.syncConfigured, isFalse);
    expect(notes.trash, isEmpty);
    expect(git.commits, hasLength(1));
    expect(git.remotes, isEmpty);
  });

  test('CA-8.1-5 : au retour au premier plan, purge après 25 h, pas après '
      '2 h', () async {
    root.createSync(recursive: true);
    // Atteint 30 jours une heure après le démarrage.
    trashed(
      'a.md',
      'A',
      deletedAt
          .subtract(const Duration(days: 30))
          .add(const Duration(hours: 1)),
    );
    final notes = await launch();
    expect(notes.trash, hasLength(1));

    now = deletedAt.add(const Duration(hours: 2));
    await notes.resumed();
    expect(notes.trash, hasLength(1), reason: 'dernière purge il y a 2 h');
    expect(git.commits, isEmpty);

    now = deletedAt.add(const Duration(hours: 25));
    await notes.resumed();
    expect(notes.trash, isEmpty);
    expect(git.commits, hasLength(1));
  });

  test('rien à purger : aucun commit', () async {
    final notes = await launch();
    expect(await notes.purgeTrash(), 0);
    expect(git.commits, isEmpty);
  });

  test('les enregistrements vocaux d\'une note purgée partent avec elle, '
      'sauf s\'ils servent encore (18/12/2026)', () async {
    root.createSync(recursive: true);
    File voice(String name) =>
        File('${root.path}/.notium_voice/2026/11/01/$name')
          ..createSync(recursive: true)
          ..writeAsStringSync(name);
    final alone = voice('seul.ogg');
    final shared = voice('commun.ogg');
    trashed(
      'a.md',
      '{{Voice}}({{notium_voice}}/2026/11/01/seul.ogg)\n'
          '{{Voice}}({{notium_voice}}/2026/11/01/commun.ogg)\n',
      deletedAt,
    );
    trashed(
      'b.md',
      '{{Voice}}({{notium_voice}}/2026/11/01/commun.ogg)\n',
      deletedAt.add(const Duration(days: 20)),
    );
    now = deletedAt.add(const Duration(days: 31));
    await launch();
    expect(alone.existsSync(), isFalse);
    expect(shared.existsSync(), isTrue);
    expect(git.commits.single, contains('.notium_voice/2026/11/01/seul.ogg'));
  });
  test('purge du 19/12/2026 : la transcription de Notium BG part avec son '
      'enregistrement, dans le même commit, et reste s\'il sert encore', () async {
    root.createSync(recursive: true);
    File file(String name) =>
        File('${root.path}/.notium_voice/2026/11/01/$name')
          ..createSync(recursive: true)
          ..writeAsStringSync(name);
    final alone = file('20261101_120000_000001.ogg');
    final aloneText = file('20261101_120000_000001.transcript.json');
    final shared = file('20261101_120000_000002.ogg');
    final sharedText = file('20261101_120000_000002.transcript.json');
    // Enregistrement purgé sans transcription : rien de plus dans le commit.
    file('20261101_120000_000003.ogg');
    trashed(
      'a.md',
      '{{Voice}}({{notium_voice}}/2026/11/01/20261101_120000_000001.ogg)\n'
          '> Texte transcrit\n'
          '{{Voice}}({{notium_voice}}/2026/11/01/20261101_120000_000002.ogg)\n'
          '{{Voice}}({{notium_voice}}/2026/11/01/20261101_120000_000003.ogg)\n',
      deletedAt,
    );
    trashed(
      'b.md',
      '{{Voice}}({{notium_voice}}/2026/11/01/20261101_120000_000002.ogg)\n',
      deletedAt.add(const Duration(days: 20)),
    );
    now = deletedAt.add(const Duration(days: 31));
    await launch();
    expect(alone.existsSync(), isFalse);
    expect(aloneText.existsSync(), isFalse);
    expect(shared.existsSync(), isTrue);
    expect(sharedText.existsSync(), isTrue);
    expect(git.commits, hasLength(1));
    expect(git.commits.single.toSet(), {
      'a.md',
      '.trash/a.md',
      '.notium_voice/2026/11/01/20261101_120000_000001.ogg',
      '.notium_voice/2026/11/01/20261101_120000_000001.transcript.json',
      '.notium_voice/2026/11/01/20261101_120000_000003.ogg',
    });
  });
}
