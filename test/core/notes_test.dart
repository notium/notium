import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/note_filename.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/notes/tags.dart';

void main() {
  group('NoteFilename', () {
    final fixed = DateTime.parse('2026-12-17T01:02:03+05:00');

    test('CA-8.4-1 and CA-8.4-3: follows the format, in UTC', () {
      final name = NoteFilename(now: () => fixed).next(exists: (_) => false);
      expect(name, matches(NoteFilename.pattern));
      expect(name, startsWith('20261216_200203_'));
    });

    test('draws the random part again when the name is taken', () {
      final taken = NoteFilename(
        now: () => fixed,
        random: Random(1),
      ).next(exists: (_) => false);
      final name = NoteFilename(
        now: () => fixed,
        random: Random(1),
      ).next(exists: (n) => n == taken);
      expect(name, isNot(taken));
      expect(name, matches(NoteFilename.pattern));
    });
  });

  group('extractTags (CA-S09-1)', () {
    const cases = <String, Set<String>>{
      'a #Courses b #courses': {'courses'},
      '#été-2026 #a_b #l\'été': {'été-2026', 'a_b', 'l\'été'},
      'fini #urgent! #quoi? #bien.': {'urgent', 'quoi', 'bien'},
      '#a#b': {'a', 'b'},
      '# Titre\n## Autre': {},
      'https://example.org/page#ancre': {},
      'moi@example.org et @mot': {},
      'ligne\n#debut': {'debut'},
    };
    cases.forEach((text, tags) {
      test(text.replaceAll('\n', r'\n'), () => expect(extractTags(text), tags));
    });
  });

  group('bug du 18/12/2026 : tags de l\'en-tête YAML (notes v1)', () {
    test('liste YAML', () {
      expect(
        noteTags(
          '---\ncreated: 2020-10-01\ntags: [Courses, urgent]\n---\n'
          'Pain #maison',
        ),
        {'courses', 'urgent', 'maison'},
      );
    });

    test('liste YAML sur plusieurs lignes, avec #', () {
      expect(noteTags('---\ntags:\n  - "#idée"\n  - projet\n---\nTexte'), {
        'idée',
        'projet',
      });
    });

    test('texte séparé par des virgules', () {
      expect(noteTags('---\ntags: a, B\n---\n'), {'a', 'b'});
    });

    test('sans en-tête, seuls les #tags du texte comptent', () {
      expect(noteTags('tags: [faux]\n#vrai'), {'vrai'});
    });

    test('en-tête illisible : seuls les #tags du texte comptent', () {
      expect(noteTags('---\ntags: [a\n---\n#b'), {'b'});
    });
  });

  group('NoteStore', () {
    late Directory root;
    late NoteStore store;
    setUp(() {
      root = Directory.systemTemp.createTempSync('notium_store');
      store = NoteStore(root);
    });
    tearDown(() => root.deleteSync(recursive: true));

    test('CA-S03-7: an empty note is not created', () async {
      expect(await store.create(' \n'), isNull);
      expect(root.listSync(), isEmpty);
    });

    test(
      'creates, updates and reads without leaving a temporary file',
      () async {
        final path = (await store.create('un', folder: 'idées/2026'))!;
        await store.update(path, 'deux');
        expect(await store.read(path), 'deux');
        expect(Directory('${root.path}/idées/2026').listSync(), hasLength(1));
      },
    );

    test(
      'CA-S05-1: lists notes from newest to oldest, hiding the rest',
      () async {
        void write(String path, int year) => File('${root.path}/$path')
          ..createSync(recursive: true)
          ..writeAsStringSync(path)
          ..setLastModifiedSync(DateTime(year));
        write('ancien nom.md', 2020);
        write('dossier/b.md', 2022);
        write('c.txt', 2023);
        write('.trash/d.md', 2024);
        expect((await store.list()).map((n) => n.path), [
          'dossier/b.md',
          'ancien nom.md',
        ]);
      },
    );

    test('bug 2026-12-17: the trash lists deleted notes with their original '
        'path and deletion time', () async {
      final path = (await store.create('à jeter', folder: 'idées'))!;
      final deleted = DateTime(2026, 12, 17, 21, 30);
      final trashed = await store.moveToTrash(path, now: deleted);
      expect(trashed, '.trash/$path');
      expect(await store.list(), isEmpty);
      final trash = await store.listTrash();
      expect(trash.map((n) => n.path), [path]);
      expect(trash.single.text, 'à jeter');
      expect(trash.single.modified, deleted);
    });

    test('an empty trash lists nothing', () async {
      expect(await store.listTrash(), isEmpty);
    });

    test('refuses a path outside the notes folder', () {
      expect(() => store.update('../x.md', 'x'), throwsArgumentError);
    });
  });
}
