// Corbeille (S16, §8.1) : restaurer et supprimer définitivement, une note ou
// plusieurs, demandé par Bertrand le 18/12/2026.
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
  late NoteStore store;
  late NotesController notes;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('notium_trash');
    root = notesDirectory(temp);
    git = FakeGit();
    store = NoteStore(root);
    notes = NotesController(
      store: store,
      git: git,
      keys: MemoryKeyStore(),
      settings: await AppSettings.load(MemoryPreferencesStore()),
    );
    await notes.start();
  });
  tearDown(() => temp.deleteSync(recursive: true));

  File file(String path) => File('${root.path}/$path');

  test(
    'CA-8.1-1 : supprimer puis restaurer redonne une note identique',
    () async {
      const text = '---\ntype: Checklist\n---\r\n- [x] é\n\n  ';
      final path = (await notes.save(text))!;
      final bytes = file(path).readAsBytesSync();
      await notes.moveToTrash(path);
      expect(notes.trash.single.path, path);

      await notes.restore([path]);
      expect(file(path).readAsBytesSync(), bytes);
      expect(notes.notes.single.path, path);
      expect(notes.trash, isEmpty);
      expect(git.commits.last, ['.trash/$path', path]);
    },
  );

  test('restaurer recrée le dossier d\'origine disparu', () async {
    final path = (await store.create('dans un dossier', folder: 'a/b'))!;
    await store.moveToTrash(path);
    Directory('${root.path}/a').deleteSync(recursive: true);
    await notes.restore([path]);
    expect(file(path).readAsStringSync(), 'dans un dossier');
  });

  test('restaurer n\'écrase jamais une note présente', () async {
    final path = (await store.create('ancienne'))!;
    await store.moveToTrash(path);
    file(path).writeAsStringSync('nouvelle');
    await expectLater(
      notes.restore([path]),
      throwsA(isA<FileSystemException>()),
    );
    expect(file(path).readAsStringSync(), 'nouvelle');
    expect(file('.trash/$path').readAsStringSync(), 'ancienne');
  });

  test(
    'D-29 : restaurer plusieurs notes fait un seul commit, sans leur texte',
    () async {
      final a = (await notes.save('secret A'))!;
      final b = (await notes.save('secret B'))!;
      await notes.moveToTrash(a);
      await notes.moveToTrash(b);
      final before = git.commits.length;

      await notes.restore([a, b]);
      expect(git.commits.length, before + 1);
      expect(git.commits.last.toSet(), {a, b, '.trash/$a', '.trash/$b'});
      expect(git.messages.last, 'Restauration depuis la corbeille : $a, $b');
      expect(notes.notes.map((n) => n.path).toSet(), {a, b});
    },
  );

  test(
    'D-29 : mettre plusieurs notes à la corbeille fait un seul commit',
    () async {
      final a = (await notes.save('secret A'))!;
      final b = (await notes.save('secret B'))!;
      final c = (await notes.save('C'))!;
      final before = git.commits.length;

      await notes.moveAllToTrash([a, b]);
      expect(git.commits.length, before + 1);
      expect(git.commits.last.toSet(), {a, b, '.trash/$a', '.trash/$b'});
      expect(git.messages.last, 'Déplacement vers la corbeille : $a, $b');
      expect(notes.notes.single.path, c);
      expect(notes.trash.map((n) => n.path).toSet(), {a, b});
    },
  );

  test(
    'D-29 : supprimer définitivement plusieurs notes fait un seul commit',
    () async {
      final a = (await notes.save('A'))!;
      final b = (await notes.save('B'))!;
      final c = (await notes.save('C'))!;
      for (final path in [a, b, c]) {
        await notes.moveToTrash(path);
      }
      final before = git.commits.length;

      await notes.deleteForever([a, c]);
      expect(git.commits.length, before + 1);
      expect(git.messages.last, 'Suppression définitive : $a, $c');
      expect(file('.trash/$a').existsSync(), isFalse);
      expect(file('.trash/$c').existsSync(), isFalse);
      expect(notes.trash.single.path, b);
    },
  );

  test(
    'si une note échoue, celles déjà traitées sont tout de même commitées',
    () async {
      final a = (await notes.save('A'))!;
      await notes.moveToTrash(a);
      final before = git.commits.length;

      await expectLater(
        notes.deleteForever([a, 'absente.md']),
        throwsA(isA<FileSystemException>()),
      );
      expect(git.commits.length, before + 1);
      expect(git.commits.last, ['.trash/$a', a]);
      expect(notes.trash, isEmpty);
    },
  );

  test('§8.1 : les images d\'une note supprimée définitivement partent avec '
      'elle, dans le même commit, sauf celles d\'une autre note', () async {
    File image(String name) => File('${root.path}/.notium_img/2026/12/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync(name);
    image('seule.jpg');
    image('partagee.jpg');
    image('garde.jpg');
    const seule = '![Image]({{notium_img}}/2026/12/seule.jpg)';
    const partagee = '![Image]({{notium_img}}/2026/12/partagee.jpg)';
    const garde = '![Image]({{notium_img}}/2026/12/garde.jpg)';
    final a = (await notes.save('A\n$seule\n$partagee\n'))!;
    await notes.save('B\n$partagee\n');
    final c = (await notes.save('C\n$garde\n'))!;
    await notes.moveToTrash(a);
    await notes.moveToTrash(c);

    // Dans la corbeille, les images restent.
    expect(file('.notium_img/2026/12/seule.jpg').existsSync(), isTrue);

    await notes.deleteForever([a]);
    expect(git.commits.last.toSet(), {
      '.trash/$a',
      a,
      '.notium_img/2026/12/seule.jpg',
    });
    expect(file('.notium_img/2026/12/seule.jpg').existsSync(), isFalse);
    expect(file('.notium_img/2026/12/partagee.jpg').existsSync(), isTrue);
    // L'image d'une note encore dans la corbeille reste.
    expect(file('.notium_img/2026/12/garde.jpg').existsSync(), isTrue);
  });

  test('une liste vide ne fait rien', () async {
    final before = git.commits.length;
    await notes.restore(const []);
    await notes.deleteForever(const []);
    expect(git.commits.length, before);
  });
  test('19/12/2026 : supprimer définitivement une note retire aussi la '
      'transcription de Notium BG de ses enregistrements', () async {
    File voice(String name) => file('.notium_voice/2026/12/18/$name')
      ..createSync(recursive: true)
      ..writeAsStringSync(name);
    voice('20261218_204517_123456.ogg');
    voice('20261218_204517_123456.transcript.json');
    final a = (await notes.save(
      'A\n{{Voice}}({{notium_voice}}/2026/12/18/20261218_204517_123456.ogg)\n',
    ))!;
    await notes.moveToTrash(a);
    expect(
      file('.notium_voice/2026/12/18/20261218_204517_123456.transcript.json')
          .existsSync(),
      isTrue,
      reason: 'dans la corbeille, la transcription reste',
    );

    await notes.deleteForever([a]);
    expect(git.commits.last.toSet(), {
      '.trash/$a',
      a,
      '.notium_voice/2026/12/18/20261218_204517_123456.ogg',
      '.notium_voice/2026/12/18/20261218_204517_123456.transcript.json',
    });
    expect(
      file('.notium_voice/2026/12/18/20261218_204517_123456.transcript.json')
          .existsSync(),
      isFalse,
    );
  });
}
