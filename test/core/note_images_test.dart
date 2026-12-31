// Images des notes (spec §8.3), au format de notium-v1.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/notes/note_images.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/notes/note_voices.dart';

import '../fakes.dart';

void main() {
  late Directory temp;
  late Directory root;
  late NoteStore store;
  late File photo;
  final december = DateTime(2026, 12, 18);

  setUp(() {
    temp = Directory.systemTemp.createTempSync('notium_images');
    root = Directory('${temp.path}/notes')..createSync();
    store = NoteStore(root);
    photo = File('${temp.path}/IMG_1234.jpg')
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 0xE1, 1, 2, 3, 0xFF, 0xD9]);
  });
  tearDown(() => temp.deleteSync(recursive: true));

  test('format de notium-v1 : mot-clé et ligne Markdown', () {
    expect(NoteImages.folder, '.notium_img');
    expect(NoteImages.keyword, '{{notium_img}}');
    expect(
      NoteImages.keywordPath('.notium_img/2026/12/a.jpg'),
      '{{notium_img}}/2026/12/a.jpg',
    );
    expect(
      NoteImages.markdownLine('{{notium_img}}/2026/12/a.jpg'),
      '![Image]({{notium_img}}/2026/12/a.jpg)\n',
    );
  });

  test('CA-8.3-1 : copie sans transformation sous .notium_img/année/mois/jour '
      '(rangement par jour demandé par Bertrand le 18/12/2026)', () async {
    final path = await store.addImage(photo, now: DateTime(2026, 3, 5));
    expect(path, '.notium_img/2026/03/05/IMG_1234.jpg');
    expect(
      File('${root.path}/$path').readAsBytesSync(),
      photo.readAsBytesSync(),
    );
    expect(photo.existsSync(), isTrue, reason: 'l\'original reste en place');
  });

  test('même rangement que les enregistrements vocaux', () {
    final day = DateTime(2026, 3, 5, 23, 59);
    expect(NoteImages.dayFolder(day), '.notium_img/2026/03/05');
    expect(
      NoteImages.dayFolder(day).substring(NoteImages.folder.length),
      NoteVoices.dayFolder(day).substring(NoteVoices.folder.length),
    );
  });

  test('deux jours différents : deux dossiers, même nom gardé', () async {
    final first = await store.addImage(photo, now: DateTime(2026, 12, 18));
    final second = await store.addImage(photo, now: DateTime(2026, 12, 19));
    expect(first, '.notium_img/2026/12/18/IMG_1234.jpg');
    expect(second, '.notium_img/2026/12/19/IMG_1234.jpg');
  });

  test('les images rangées par mois (notium-v1, Notium 0.4) se retrouvent '
      'toujours', () {
    final old = File('${root.path}/.notium_img/2026/3/ancienne.jpg')
      ..createSync(recursive: true);
    expect(
      NoteImages.resolve(
        '{{notium_img}}/2026/3/ancienne.jpg',
        root: root.path,
        notePath: 'dossier/n.md',
      )?.path,
      old.path,
    );
    expect(
      NoteImages.referencedIn(
        '![Image]({{notium_img}}/2026/3/ancienne.jpg)\n'
        '![Image]({{notium_img}}/2026/12/18/nouvelle.jpg)\n',
      ),
      {
        '.notium_img/2026/3/ancienne.jpg',
        '.notium_img/2026/12/18/nouvelle.jpg',
      },
    );
  });

  test('CA-8.3-5 : même nom le même jour → nom_1, le premier intact', () async {
    final first = await store.addImage(photo, now: december);
    final firstBytes = File('${root.path}/$first').readAsBytesSync();
    photo.writeAsBytesSync([9, 9, 9]);
    final second = await store.addImage(photo, now: december);
    final third = await store.addImage(photo, now: december);
    expect(first, '.notium_img/2026/12/18/IMG_1234.jpg');
    expect(second, '.notium_img/2026/12/18/IMG_1234_1.jpg');
    expect(third, '.notium_img/2026/12/18/IMG_1234_2.jpg');
    expect(File('${root.path}/$first').readAsBytesSync(), firstBytes);
  });

  group('CA-8.3-19 (demande du 31/12/2026) : image renommée à l\'ajout', () {
    test('caractères problématiques remplacés par « _ », le reste gardé', () {
      const names = {
        'Screenshot From 2026-12-31 13-33-41.png':
            'Screenshot_From_2026-12-31_13-33-41.png',
        'photo (1).png': 'photo_1.png',
        'a).png': 'a.png',
        'Été à la plage.JPG': 'Été_à_la_plage.JPG',
        '100% [x] <y> #2 & "z".png': '100_x_y_2_z.png',
        'v1.2 final.tar.png': 'v1.2_final.tar.png',
        '(!).png': 'image.png',
        '_DSC1234-a__b.jpg': '_DSC1234-a__b.jpg',
        'IMG_1234.jpg': 'IMG_1234.jpg',
        'e\u0301te\u0301 1.png': 'e\u0301te\u0301_1.png',
        'Cœur ❤️ 😀.png': 'Cœur.png',
        '写真 1.png': '写真_1.png',
        'a\u00A0b\u200Bc\nd.png': 'a_b_c_d.png',
        'con.png': 'image_con.png',
        'AUX.jpg': 'image_AUX.jpg',
        'console.png': 'console.png',
      };
      names.forEach((name, expected) {
        expect(NoteImages.safeName(name), expected, reason: name);
      });
    });

    test('aucun signe du clavier ne reste, et l\'image se retrouve', () {
      for (var c = 0; c < 256; c++) {
        final char = String.fromCharCode(c);
        final name = NoteImages.safeName('a${char}b.png');
        expect(name, matches(RegExp(r'^[a-zA-Z0-9À-ÿªµº²³¹¼½¾._-]+$')));
        final path = '.notium_img/2026/12/31/$name';
        final line = NoteImages.markdownLine(NoteImages.keywordPath(path));
        expect(NoteImages.referencedIn(line), {path}, reason: 'signe $c');
      }
    });

    test('copie sous le nouveau nom, sans rien écraser ; l\'original garde '
        'le sien', () async {
      final spaced = photo.copySync('${temp.path}/photo (1).jpg');
      final first = await store.addImage(spaced, now: december);
      expect(first, '.notium_img/2026/12/18/photo_1.jpg');
      expect(spaced.existsSync(), isTrue);
      final other = photo.copySync('${temp.path}/photo 1.jpg');
      final second = await store.addImage(other, now: december);
      expect(second, '.notium_img/2026/12/18/photo_1_1.jpg');
      expect(File('${root.path}/$first').existsSync(), isTrue);
    });
  });

  group('CA-8.3-2 : résolution, quel que soit le dossier de la note', () {
    String? resolve(String src, [String? note]) =>
        NoteImages.resolve(src, root: root.path, notePath: note)?.path;

    test('avec le mot-clé : depuis la racine', () {
      final expected = '${root.path}/.notium_img/2026/12/a.jpg';
      expect(resolve('{{notium_img}}/2026/12/a.jpg', 'a.md'), expected);
      expect(resolve('{{notium_img}}/2026/12/a.jpg', 'x/y/b.md'), expected);
      expect(
        resolve('%7B%7Bnotium_img%7D%7D/2026/12/a.jpg', 'x/b.md'),
        expected,
        reason: 'adresse encodée par l\'analyseur Markdown',
      );
    });

    test('sans le mot-clé : relatif au dossier de la note', () {
      expect(resolve('img/a.png', 'x/b.md'), '${root.path}/x/img/a.png');
      expect(resolve('a.png', 'b.md'), '${root.path}/a.png');
    });

    test('ni adresse web, ni sortie du dépôt', () {
      expect(resolve('https://example.org/a.png', 'b.md'), isNull);
      expect(resolve('file:///etc/passwd', 'b.md'), isNull);
      expect(resolve('../../a.png', 'x/b.md'), isNull);
      expect(resolve('{{notium_img}}/../../a.png', 'b.md'), isNull);
    });
  });

  test('images référencées par une note (pour la purge)', () {
    expect(
      NoteImages.referencedIn(
        'Texte\n![Image]({{notium_img}}/2026/12/a.jpg)\n'
        '![x](autre.png) ![Image]({{notium_img}}/2026/3/b_1.png)',
      ),
      {'.notium_img/2026/12/a.jpg', '.notium_img/2026/3/b_1.png'},
    );
  });

  test('bug du 31/12/2026 : images référencées dont le nom a des espaces ou '
      'des parenthèses', () {
    expect(
      NoteImages.referencedIn(
        '![Image]({{notium_img}}/2026/12/31/Screenshot From 13-33-41.png)\n'
        '![Image]({{notium_img}}/2026/12/31/photo (1).png) (texte)\n'
        '![x](<{{notium_img}}/2026/12/31/c d.png> "titre")\n',
      ),
      {
        '.notium_img/2026/12/31/Screenshot From 13-33-41.png',
        '.notium_img/2026/12/31/photo (1).png',
        '.notium_img/2026/12/31/c d.png',
      },
    );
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

    test('la note et son image entrent dans le même commit', () async {
      final image = await notes.addImage(photo);
      final line = NoteImages.markdownLine(NoteImages.keywordPath(image));
      final path = (await notes.save('Photo\n$line', images: [image]))!;
      expect(git.commits, [
        [path, image],
      ]);
      expect(File('${root.path}/$image').existsSync(), isTrue);
    });

    test('une image abandonnée est retirée', () async {
      final image = await notes.addImage(photo);
      await notes.discardImages([image]);
      expect(File('${root.path}/$image').existsSync(), isFalse);
      expect(git.commits, isEmpty);
    });

    group('CA-8.3-16 (demande du 22/12/2026) : fichier retiré d\'une note enregistrée', () {
      const voice = '.notium_voice/2026/12/18/20261218_204517_123456.ogg';
      const transcript =
          '.notium_voice/2026/12/18/20261218_204517_123456.transcript.json';
      late String image;
      late String path;
      File file(String name) => File('${root.path}/$name');
      String line(String image) =>
          NoteImages.markdownLine(NoteImages.keywordPath(image));

      setUp(() async {
        image = await notes.addImage(photo);
        for (final name in [voice, transcript]) {
          file(name)
            ..createSync(recursive: true)
            ..writeAsStringSync(name);
        }
        path = (await notes.save(
          'A\n${line(image)}'
          '${NoteVoices.markdownLine(NoteVoices.keywordPath(voice))}',
          images: [image, voice],
        ))!;
      });

      test('image, vocal et transcription partent dans le commit de la note, '
          'dont le message ne nomme que la note', () async {
        await notes.save('A', path: path, removed: [image, voice]);
        expect(git.commits.last, [path, image, voice, transcript]);
        expect(git.messages.last, 'Mise à jour : $path');
        for (final name in [image, voice, transcript]) {
          expect(file(name).existsSync(), isFalse, reason: name);
        }
      });

      test('après coup : un commit à part, et rien s\'il n\'y a rien à '
          'supprimer', () async {
        await notes.deleteUnusedFiles([image]);
        expect(git.commits, hasLength(1), reason: 'la note l\'utilise encore');
        await notes.save('A', path: path);
        await notes.deleteUnusedFiles([image]);
        expect(git.commits.last, [image]);
        expect(file(image).existsSync(), isFalse);
        expect(file(voice).existsSync(), isTrue);
      });

      test('gardé si une autre note l\'utilise', () async {
        await notes.save('B\n${line(image)}');
        await notes.save('A', path: path, removed: [image]);
        expect(git.commits.last, [path]);
        expect(file(image).existsSync(), isTrue);
      });

      test('gardé si une note de la corbeille l\'utilise', () async {
        final other = (await notes.save('B\n${line(image)}'))!;
        await notes.moveToTrash(other);
        await notes.save('A', path: path, removed: [image]);
        expect(file(image).existsSync(), isTrue);
      });

      test('gardé si une version en conflit l\'utilise', () async {
        notes.conflicts = [
          SyncConflict(path, local: 'A', remote: 'B\n${line(image)}'),
        ];
        await notes.save('A', path: path, removed: [image]);
        expect(file(image).existsSync(), isTrue);
      });
    });

    group('CA-8.3-18, bug du 22/12/2026 : application arrêtée avant la '
        'fermeture de la note', () {
      late MemoryPreferencesStore preferences;

      /// Démarre Notium sur les mêmes notes et les mêmes réglages.
      Future<NotesController> launch({bool start = true}) async {
        final controller = NotesController(
          store: store,
          git: git,
          keys: MemoryKeyStore(),
          settings: await AppSettings.load(preferences),
        );
        if (start) await controller.start();
        return controller;
      }

      String line(String image) =>
          NoteImages.markdownLine(NoteImages.keywordPath(image));
      bool exists(String path) => File('${root.path}/$path').existsSync();

      setUp(() => preferences = MemoryPreferencesStore());

      test('le fichier retiré est supprimé au démarrage suivant, dans un '
          'commit', () async {
        final before = await launch();
        final image = await before.addImage(photo);
        final path = (await before.save(line(image), images: [image]))!;
        await before.rememberRemovedFiles([image]);
        await before.save('A', path: path);
        expect(exists(image), isTrue, reason: 'la note est ouverte');

        await launch();
        expect(exists(image), isFalse);
        expect(git.commits.last, [image]);
        final commits = git.commits.length;
        await launch();
        expect(git.commits, hasLength(commits), reason: 'une seule fois');
      });

      test('gardé si une note l\'utilise encore', () async {
        final before = await launch();
        final image = await before.addImage(photo);
        await before.save(line(image), images: [image]);
        // Arrêt entre la mise de côté et l'enregistrement du nouveau texte.
        await before.rememberRemovedFiles([image]);
        final commits = git.commits.length;

        await launch();
        expect(exists(image), isTrue);
        expect(git.commits, hasLength(commits));
        expect(preferences.values['filesToDelete'], isNull);
      });

      test('une note enregistrée pendant le démarrage ne fait pas oublier les '
          'fichiers de la session précédente', () async {
        final before = await launch();
        final old = await before.addImage(photo);
        await before.rememberRemovedFiles([old]);

        final after = await launch(start: false);
        final recent = await after.addImage(photo);
        await after.rememberRemovedFiles([recent]);
        expect(preferences.values['filesToDelete'], [old, recent]);
        await after.start();
        expect(exists(old), isFalse);
        expect(exists(recent), isTrue, reason: 'la note est ouverte');
        expect(preferences.values['filesToDelete'], [recent]);
      });
    });

    test(
      'l\'image se retrouve depuis une note rangée dans un dossier',
      () async {
        final image = await notes.addImage(photo);
        expect(
          notes
              .imageFile(NoteImages.keywordPath(image), notePath: 'a/b/c.md')!
              .existsSync(),
          isTrue,
        );
      },
    );
  });
}
