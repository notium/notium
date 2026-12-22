// Dossiers (S07), demandés par Bertrand le 18/12/2026 : la couche des notes.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/notes/note_store.dart';

import '../fakes.dart';

void main() {
  late Directory root;
  late NoteStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync('notium_folders');
    store = NoteStore(root);
  });
  tearDown(() => root.deleteSync(recursive: true));

  File file(String path) => File('${root.path}/$path');
  void write(String path, String text) => file(path)
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(text);

  group('listFolders', () {
    test('liste l\'arbre, un dossier avant ses sous-dossiers, sans les '
        'dossiers cachés', () async {
      write('Travail/b.md', 'b');
      write('Travail/Projets/c.md', 'c');
      write('perso/d.md', 'd');
      write('.trash/Corbeille/e.md', 'e');
      write('.notium_img/2026/12/i.png', 'i');
      Directory('${root.path}/.git/objects').createSync(recursive: true);
      Directory('${root.path}/Vide').createSync();

      expect(await store.listFolders(), [
        'perso',
        'Travail',
        'Travail/Projets',
        'Vide',
      ]);
    });

    test('sans dossier, la liste est vide', () async {
      expect(await store.listFolders(), isEmpty);
    });
  });

  group('createFolder', () {
    test('crée un fichier marqueur, pour que Git suive le dossier', () async {
      expect(await store.createFolder('Travail'), 'Travail/.gitignore');
      expect(file('Travail/.gitignore').existsSync(), isTrue);
      expect(await store.listFolders(), ['Travail']);
      expect(
        await store.list(),
        isEmpty,
        reason:
            'le marqueur n\'est pas une '
            'note',
      );
    });

    test('crée un sous-dossier', () async {
      await store.createFolder('Travail');
      expect(
        await store.createFolder('Travail/Projets'),
        'Travail/Projets/.gitignore',
      );
      expect(await store.listFolders(), ['Travail', 'Travail/Projets']);
    });

    test('refuse un dossier qui existe déjà', () async {
      await store.createFolder('Travail');
      await expectLater(
        store.createFolder('Travail'),
        throwsA(isA<FileSystemException>()),
      );
    });

    for (final name in ['', ' ', '.cache', 'a/.trash', 'a:b', 'a//b', '../x']) {
      test('refuse le nom « $name »', () async {
        await expectLater(store.createFolder(name), throwsArgumentError);
      });
    }
  });

  group('renameFolder', () {
    test(
      'déplace tout le contenu et rend les anciens et nouveaux chemins',
      () async {
        await store.createFolder('Travail');
        write('Travail/a.md', 'a');
        write('Travail/Projets/b.md', 'b');

        final touched = await store.renameFolder('Travail', 'Boulot');

        expect(touched.toSet(), {
          'Travail/.gitignore',
          'Boulot/.gitignore',
          'Travail/a.md',
          'Boulot/a.md',
          'Travail/Projets/b.md',
          'Boulot/Projets/b.md',
        });
        expect(await store.listFolders(), ['Boulot', 'Boulot/Projets']);
        expect(file('Boulot/Projets/b.md').readAsStringSync(), 'b');
      },
    );

    test(
      'refuse un nom déjà pris, et de mettre un dossier dans lui-même',
      () async {
        await store.createFolder('A');
        await store.createFolder('B');
        await expectLater(
          store.renameFolder('A', 'B'),
          throwsA(isA<FileSystemException>()),
        );
        await expectLater(store.renameFolder('A', 'A/C'), throwsArgumentError);
        expect(await store.listFolders(), ['A', 'B']);
      },
    );
  });

  group('deleteFolder', () {
    test('CA-S07-2 : le contenu part dans la corbeille au lieu d\'être '
        'détruit, sous-dossiers compris', () async {
      await store.createFolder('Travail');
      write('Travail/a.md', 'a');
      write('Travail/Projets/b.md', 'b');
      write('Autre/c.md', 'c');

      final touched = await store.deleteFolder('Travail');

      expect(touched.toSet(), {
        'Travail/.gitignore',
        'Travail/a.md',
        '.trash/Travail/a.md',
        'Travail/Projets/b.md',
        '.trash/Travail/Projets/b.md',
      });
      expect(Directory('${root.path}/Travail').existsSync(), isFalse);
      expect(await store.listFolders(), ['Autre']);
      expect((await store.listTrash()).map((n) => n.path).toSet(), {
        'Travail/a.md',
        'Travail/Projets/b.md',
      });
      expect(file('.trash/Travail/Projets/b.md').readAsStringSync(), 'b');
    });

    test(
      'une note du dossier supprimé se restaure et recrée le dossier',
      () async {
        write('Travail/a.md', 'a');
        await store.deleteFolder('Travail');
        await store.restore('Travail/a.md');
        expect(file('Travail/a.md').readAsStringSync(), 'a');
        expect(await store.listFolders(), ['Travail']);
      },
    );

    test('refuse la racine et les dossiers cachés', () async {
      await expectLater(store.deleteFolder(''), throwsArgumentError);
      await expectLater(store.deleteFolder('.trash'), throwsArgumentError);
    });
  });

  group('moveNote', () {
    test('déplace une note dans un dossier, puis à la racine', () async {
      write('a.md', 'a');
      expect(await store.moveNote('a.md', 'Travail'), 'Travail/a.md');
      expect(file('a.md').existsSync(), isFalse);
      expect(await store.moveNote('Travail/a.md', ''), 'a.md');
      expect(file('a.md').readAsStringSync(), 'a');
    });

    test('D-15 : un nom pris reçoit un suffixe numérique', () async {
      write('a.md', 'racine');
      write('Travail/a.md', 'dossier');
      write('Travail/a_1.md', 'dossier 1');
      expect(await store.moveNote('a.md', 'Travail'), 'Travail/a_2.md');
      expect(file('Travail/a.md').readAsStringSync(), 'dossier');
      expect(file('Travail/a_2.md').readAsStringSync(), 'racine');
    });

    test('déplacer dans son propre dossier ne change rien', () async {
      write('Travail/a.md', 'a');
      expect(await store.moveNote('Travail/a.md', 'Travail'), 'Travail/a.md');
      expect(file('Travail/a.md').readAsStringSync(), 'a');
    });
  });

  group('NotesController', () {
    late FakeGit git;
    late NotesController notes;

    setUp(() async {
      git = FakeGit();
      notes = NotesController(
        store: store,
        git: git,
        keys: MemoryKeyStore(),
        settings: await AppSettings.load(MemoryPreferencesStore()),
      );
      await notes.start();
    });

    test('CA-S07-1 : créer, renommer, supprimer un dossier produit chacun un '
        'commit distinct', () async {
      await notes.createFolder('Travail');
      expect(notes.folders, ['Travail']);
      final path = (await notes.save('a', folder: 'Travail'))!;
      expect(path, startsWith('Travail/'));
      git.commits.clear();
      git.messages.clear();

      await notes.renameFolder('Travail', 'Boulot');
      expect(notes.folders, ['Boulot']);
      final moved = path.replaceFirst('Travail/', 'Boulot/');
      expect(notes.notes.single.path, moved);

      await notes.deleteFolders(['Boulot']);
      expect(notes.folders, isEmpty);
      expect(notes.notes, isEmpty);
      expect(notes.trash.single.path, moved);

      expect(git.messages, [
        'Renommage du dossier : Travail → Boulot',
        'Suppression du dossier : Boulot',
      ]);
      expect(git.commits[0].toSet(), {
        'Travail/.gitignore',
        'Boulot/.gitignore',
        path,
        moved,
      });
      expect(git.commits[1].toSet(), {
        'Boulot/.gitignore',
        moved,
        '.trash/$moved',
      });
    });

    test('créer un dossier fait un commit de son fichier marqueur', () async {
      await notes.createFolder('Travail');
      expect(git.commits, [
        ['Travail/.gitignore'],
      ]);
      expect(git.messages, ['Création du dossier : Travail']);
    });

    test('D-29 : supprimer plusieurs dossiers fait un seul commit, un '
        'sous-dossier de la liste n\'est traité qu\'une fois', () async {
      await notes.createFolder('A');
      await notes.createFolder('A/B');
      await notes.createFolder('C');
      git.commits.clear();
      git.messages.clear();

      await notes.deleteFolders(['A/B', 'A', 'C']);

      expect(notes.folders, isEmpty);
      expect(git.messages, ['Suppression du dossier : A, C']);
      expect(git.commits.single.toSet(), {
        'A/.gitignore',
        'A/B/.gitignore',
        'C/.gitignore',
      });
    });

    test('un échec ne fait pas de commit et la liste reste juste', () async {
      await notes.createFolder('A');
      git.commits.clear();
      await expectLater(
        notes.createFolder('A'),
        throwsA(isA<FileSystemException>()),
      );
      await expectLater(notes.renameFolder('A', 'A/B'), throwsArgumentError);
      expect(git.commits, isEmpty);
      expect(notes.folders, ['A']);
    });

    test('déplacer une note fait un commit avec ses deux chemins', () async {
      final path = (await notes.save('a'))!;
      git.commits.clear();
      git.messages.clear();

      final moved = await notes.moveNote(path, 'Travail');

      expect(moved, 'Travail/$path');
      expect(notes.notes.single.path, moved);
      expect(notes.folders, ['Travail']);
      expect(git.commits, [
        [path, moved],
      ]);
      expect(git.messages, ['Déplacement : $path → $moved']);
    });

    test('déplacer une note dans son dossier ne fait pas de commit', () async {
      final path = (await notes.save('a', folder: 'Travail'))!;
      git.commits.clear();
      expect(await notes.moveNote(path, 'Travail'), path);
      expect(git.commits, isEmpty);
    });

    test('D-29 : déplacer plusieurs notes fait un seul commit', () async {
      final a = (await notes.save('secret A'))!;
      final b = (await notes.save('secret B', folder: 'Perso'))!;
      final c = (await notes.save('secret C', folder: 'Travail'))!;
      final d = (await notes.save('secret D'))!;
      git.commits.clear();
      git.messages.clear();

      // La note déjà dans le dossier choisi n'est pas touchée.
      await notes.moveNotes([a, b, c], 'Travail');

      final movedB = 'Travail/${b.split('/').last}';
      expect(git.commits, [
        [a, 'Travail/$a', b, movedB],
      ]);
      expect(git.messages, ['Déplacement vers Travail : $a, $b']);
      expect(
        {for (final n in notes.notes) n.path: n.text},
        {
          'Travail/$a': 'secret A',
          movedB: 'secret B',
          c: 'secret C',
          d: 'secret D',
        },
      );
    });

    test('déplacer plusieurs notes à la racine', () async {
      final a = (await notes.save('a', folder: 'Travail'))!;
      final b = (await notes.save('b', folder: 'Perso'))!;
      git.messages.clear();

      await notes.moveNotes([a, b], '');

      expect(notes.notes.map((n) => n.path).toSet(), {
        a.split('/').last,
        b.split('/').last,
      });
      expect(git.messages, ['Déplacement vers la racine : $a, $b']);
    });

    test('déplacer des notes de même nom n\'en écrase aucune', () async {
      for (final folder in ['A', 'B']) {
        Directory('${store.root.path}/$folder').createSync();
        File('${store.root.path}/$folder/n.md')
            .writeAsStringSync('note de $folder');
      }

      await notes.moveNotes(['A/n.md', 'B/n.md'], 'C');

      expect(
        {for (final n in notes.notes) n.path: n.text},
        {'C/n.md': 'note de A', 'C/n_1.md': 'note de B'},
      );
    });

    test('déplacer des notes déjà dans le dossier : pas de commit', () async {
      final path = (await notes.save('a', folder: 'Travail'))!;
      git.commits.clear();
      await notes.moveNotes([path], 'Travail');
      expect(git.commits, isEmpty);
    });

    test('si une note échoue, celles déjà déplacées sont commitées', () async {
      final a = (await notes.save('a'))!;
      final b = (await notes.save('b'))!;
      git.commits.clear();

      await expectLater(
        notes.moveNotes([a, 'absente.md', b], 'Travail'),
        throwsA(isA<FileSystemException>()),
      );

      expect(git.commits, [
        [a, 'Travail/$a'],
      ]);
      expect(notes.notes.map((n) => n.path).toSet(), {'Travail/$a', b});
    });
  });
}
