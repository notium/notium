// Index de recherche (D-39, §10), demandé par Bertrand le 18/12/2026 :
// toutes les notes (D-44), 1 ou 2 caractères sur titres et extraits (D-45).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/index/note_index.dart';
import 'package:notium/core/index/note_search.dart';
import 'package:notium/core/index/sqlite_note_index.dart';
import 'package:notium/core/log/app_log.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:sqlite3/sqlite3.dart';

import '../fakes.dart';

Note _note(String path, String text, [int second = 0]) => Note(
  path: path,
  modified: DateTime(2026, 12, 18, 10, 0, second),
  text: text,
);

class _BrokenIndex implements NoteIndex {
  @override
  Future<void> update(List<Note> notes) async => throw StateError('cassé');

  @override
  Future<Set<String>> search(String query) async => throw StateError('cassé');

  @override
  Future<void> close() async {}
}

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('notium_index'));
  tearDown(() => temp.deleteSync(recursive: true));

  File dbFile() => File('${temp.path}/index/notes.sqlite');

  group('SqliteNoteIndex', () {
    late SqliteNoteIndex index;
    final notes = [
      _note('a.md', 'Courses : xAbCx et pain'),
      _note('Travail/b.md', 'Un été à Paris'),
      _note('Travail/Projets/c.md', 'Citation "entre guillemets" ici'),
    ];

    setUp(() async {
      index = SqliteNoteIndex(dbFile());
      addTearDown(() => index.close());
      await index.update(notes);
    });

    test('CA-S06-1 : « abc » trouve « xAbCx »', () async {
      expect(await index.search('abc'), {'a.md'});
    });

    test(
      'ni les accents ni la casse ne comptent, dans les deux sens',
      () async {
        expect(await index.search('ete a paris'), {'Travail/b.md'});
        expect(await index.search('ÉTÉ'), {'Travail/b.md'});
      },
    );

    test('le chemin de la note est cherché aussi', () async {
      expect(await index.search('projets'), {'Travail/Projets/c.md'});
    });

    test('un terme avec guillemets ou opérateurs reste une simple suite de '
        'caractères', () async {
      expect(await index.search('"entre'), {'Travail/Projets/c.md'});
      expect(await index.search('pain OR paris'), isEmpty);
      expect(await index.search('xab*'), isEmpty);
    });

    test(
      'CA-10-2 : une note modifiée, ajoutée ou disparue est réindexée',
      () async {
        await index.update([
          _note('a.md', 'Liste sans le terme', 5),
          _note('d.md', 'Nouvelle note avec xAbCx'),
          notes[2],
        ]);
        expect(await index.search('abc'), {'d.md'});
        expect(await index.search('paris'), isEmpty);
        expect(await index.search('liste sans'), {'a.md'});
      },
    );

    test(
      'une modification de même date mais de longueur différente est vue',
      () async {
        await index.update([
          _note('a.md', 'Autre texte, plus long que avant'),
          ...notes.skip(1),
        ]);
        expect(await index.search('plus long'), {'a.md'});
      },
    );

    test('CA-10-1 : supprimer l\'index puis le reconstruire redonne les '
        'mêmes résultats', () async {
      final before = [
        for (final q in ['abc', 'paris', 'guillemets', 'travail'])
          await index.search(q),
      ];
      await index.close();
      dbFile().deleteSync();

      final rebuilt = SqliteNoteIndex(dbFile());
      await rebuilt.update(notes);
      final after = [
        for (final q in ['abc', 'paris', 'guillemets', 'travail'])
          await rebuilt.search(q),
      ];
      expect(after, before);
    });

    test(
      'un index d\'une autre structure est supprimé et reconstruit',
      () async {
        await index.close();
        final db = sqlite3.open(dbFile().path);
        db.execute('PRAGMA user_version = 99');
        db.close();

        final rebuilt = SqliteNoteIndex(dbFile());
        await rebuilt.update(notes);
        expect(await rebuilt.search('abc'), {'a.md'});
      },
    );

    test('l\'index est hors du dépôt des notes', () {
      final repo = notesDirectory(temp);
      expect(dbFile().path.startsWith(repo.path), isFalse);
    });

    // Banc d'essai indicatif (§3) : 100 000 notes de 60 mots. La
    // construction se fait une seule fois, en arrière-plan ; c'est la
    // recherche qui doit répondre en moins de 500 ms.
    test(
      'CA-S06-2 : sur 100 000 notes, la recherche répond en moins de 500 ms',
      () async {
        const words = ['pain', 'lait', 'réunion', 'projet', 'idée', 'jardin'];
        const count = 100000;
        final notes = [
          for (var i = 0; i < count; i++)
            Note(
              path: 'n$i.md',
              modified: DateTime(2026, 12, 18),
              text: [
                for (var w = 0; w < 60; w++) words[(i * 7 + w * 13) % 6],
                if (i == count - 1) 'xyzzy',
              ].join(' '),
            ),
        ];
        final watch = Stopwatch()..start();
        await index.update(notes);
        final build = watch.elapsedMilliseconds;

        watch.reset();
        final found = await index.search('xyzzy');
        final search = watch.elapsedMilliseconds;

        watch.reset();
        await index.update(notes);
        final unchanged = watch.elapsedMilliseconds;

        printOnFailure(
          'construction $build ms, recherche $search ms, '
          'mise à jour sans changement $unchanged ms',
        );
        expect(found, {'n${count - 1}.md'});
        expect(search, lessThan(500));
      },
      timeout: const Timeout(Duration(minutes: 2)),
    );
  });

  group('D-45 : recherche courte', () {
    final long = 'Titre court\n${'remplissage ' * 40}\nfin zq';

    test('CA-S06-4 : 2 caractères trouvent le titre ou l\'extrait, pas la '
        'suite du texte', () {
      final notes = [
        _note('a.md', '# Été au jardin\ntexte'),
        _note('b.md', long),
        _note('c.md', 'Rien\nmais zq dans l\'extrait'),
      ];
      expect(searchSummaries(notes, 'ét').map((n) => n.path), ['a.md']);
      expect(searchSummaries(notes, 'zq').map((n) => n.path), ['c.md']);
      expect(searchFullText(notes, 'fin zq').map((n) => n.path), ['b.md']);
    });

    test('le titre est la première ligne, sans en-tête YAML ni marques', () {
      final summary = noteSummary('---\ntags: [a]\n---\n\n## **Titre**\nsuite');
      expect(summary.title, 'Titre');
      expect(summary.excerpt, startsWith('Titre'));
      expect(noteSummary('x' * 1000).excerpt.length, excerptLength);
    });
  });

  group('NotesController.search', () {
    late NotesController notes;
    late MemoryAppLog log;

    Future<NotesController> controller(
      NoteIndex index, {
      String name = 'a',
    }) async {
      log = MemoryAppLog();
      final c = NotesController(
        store: NoteStore(notesDirectory(Directory('${temp.path}/$name'))),
        git: FakeGit(),
        keys: MemoryKeyStore(),
        settings: await AppSettings.load(MemoryPreferencesStore()),
        log: log,
        index: index,
      );
      await c.start();
      // La mise à jour de l'index peut encore tourner : on l'attend avant de
      // supprimer le dossier temporaire.
      addTearDown(index.close);
      return c;
    }

    setUp(() async {
      notes = await controller(SqliteNoteIndex(dbFile()));
      await notes.save('Courses : pain et xAbCx', folder: 'Maison');
      await notes.save('Réunion du lundi', folder: 'Travail/Projets');
      await notes.save('# Idées\nrien de spécial');
    });

    test('CA-S06-3 : toutes les notes, quel que soit le dossier', () async {
      final found = await notes.search('abc');
      expect(found.map((n) => n.path).single, startsWith('Maison/'));
      expect(
        (await notes.search('réunion')).single.path,
        startsWith('Travail/Projets/'),
      );
    });

    test('dans l\'ordre de la liste, et tout si le terme est vide', () async {
      expect(await notes.search('  '), notes.notes);
      final all = await notes.search('e');
      expect(all.map((n) => n.path), [
        for (final n in notes.notes)
          if (all.contains(n)) n.path,
      ]);
    });

    test('1 ou 2 caractères : titres et extraits seulement', () async {
      expect((await notes.search('id')).single.text, startsWith('# Idées'));
    });

    test('une note modifiée est retrouvée par son nouveau texte', () async {
      final path = notes.notes.firstWhere((n) => n.text.startsWith('Réunion'));
      await notes.save('Réunion déplacée à mardi', path: path.path);
      expect((await notes.search('mardi')).single.path, path.path);
      expect(await notes.search('lundi'), isEmpty);
    });

    test(
      'index en panne : la recherche reste juste, et c\'est journalisé',
      () async {
        final broken = await controller(_BrokenIndex(), name: 'b');
        await broken.save('Une note avec xAbCx');
        expect((await broken.search('abc')).single.text, contains('xAbCx'));
        expect(log.entries.map((e) => e.event), contains('index'));
      },
    );
  });
}
