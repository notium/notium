// Filtre et tri des noms de tags et de dossiers, demandés par Bertrand le
// 22/12/2026.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/names.dart';
import 'package:notium/core/notes/note_store.dart';

void main() {
  group('filterByName', () {
    List<String> filter(String query) =>
        filterByName(['École', 'Maison', 'œuvres'], query, (name) => name);

    test('dès le premier caractère, sans casse ni accents', () {
      expect(filter('e'), ['École', 'œuvres']);
      expect(filter('ECOLE'), ['École']);
      expect(filter('écol'), ['École']);
      expect(filter('oeu'), ['œuvres']);
    });

    test('au milieu du nom, et sans tenir compte des espaces autour', () {
      expect(filter(' iso '), ['Maison']);
    });

    test('sans terme, tout est gardé ; sans correspondance, rien', () {
      expect(filter(''), ['École', 'Maison', 'œuvres']);
      expect(filter('zzz'), isEmpty);
    });
  });

  test('compareNames : ordre d\'un dictionnaire, toujours le même', () {
    final names = ['voyage', 'école', 'Zoo', 'cuisine', 'ecole', 'Achats'];
    expect(names..sort(compareNames), [
      'Achats',
      'cuisine',
      'ecole',
      'école',
      'voyage',
      'Zoo',
    ]);
    expect(names.reversed.toList()..sort(compareNames), names);
  });

  test('bug du 22/12/2026 : CA-S07-4, un dossier accentué est trié après « Zoo », et ses '
      'sous-dossiers restent sous lui', () async {
    final root = Directory.systemTemp.createTempSync('notium-names');
    addTearDown(() => root.deleteSync(recursive: true));
    for (final folder in [
      'Zoo',
      'travail',
      'École/Été',
      'École/devoirs',
      'ecole/a',
      'achats',
      'Maison',
    ]) {
      Directory('${root.path}/$folder').createSync(recursive: true);
    }
    expect(await NoteStore(root).listFolders(), [
      'achats',
      'ecole',
      'ecole/a',
      'École',
      'École/devoirs',
      'École/Été',
      'Maison',
      'travail',
      'Zoo',
    ]);
  });
}
