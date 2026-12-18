// Réglages demandés par Bertrand le 18/12/2026 : auteur des commits
// (CA-S11-2) et dissociation du service distant (CA-S12-3), sur un vrai dépôt.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:git2dart/git2dart.dart';
import 'package:notium/core/git/git2dart_engine.dart';
import 'package:notium/core/git/git_engine.dart';

void main() {
  late Directory temp;

  setUp(() => temp = Directory.systemTemp.createTempSync('notium_git'));
  tearDown(() => temp.deleteSync(recursive: true));

  Signature headAuthor() {
    final repo = Repository.open(temp.path);
    try {
      return Commit.lookup(repo: repo, oid: repo.head.target).author;
    } finally {
      repo.free();
    }
  }

  test('CA-S11-2 : sans réglage, l\'auteur est « Notium »', () async {
    final engine = Git2dartEngine(temp.path);
    await engine.init();
    File('${temp.path}/a.md').writeAsStringSync('a');
    await engine.commit(['a.md'], message: 'Ajout');
    expect(headAuthor().name, 'Notium');
    expect(headAuthor().email, 'notium@notium.org');
  });

  test('CA-S11-2 : un auteur changé s\'applique au commit suivant', () async {
    var author = const GitAuthor();
    final engine = Git2dartEngine(temp.path, author: () => author);
    await engine.init();
    File('${temp.path}/a.md').writeAsStringSync('a');
    await engine.commit(['a.md'], message: 'Ajout');

    author = const GitAuthor(name: 'Bertrand', email: 'b@example.org');
    File('${temp.path}/a.md').writeAsStringSync('b');
    await engine.commit(['a.md'], message: 'Mise à jour');

    expect(headAuthor().name, 'Bertrand');
    expect(headAuthor().email, 'b@example.org');
  });

  test(
    'CA-S12-3 : retirer le distant garde les notes et l\'historique',
    () async {
      final engine = Git2dartEngine(temp.path);
      await engine.init();
      File('${temp.path}/a.md').writeAsStringSync('a');
      await engine.commit(['a.md'], message: 'Ajout');
      final repo = Repository.open(temp.path);
      Remote.create(repo: repo, name: 'origin', url: 'git@example.org:a/b.git');
      final head = repo.head.target;
      repo.free();

      await engine.removeRemote();
      // Sans distant, l'appel ne fait rien.
      await engine.removeRemote();

      final after = Repository.open(temp.path);
      addTearDown(after.free);
      expect(after.remotes, isEmpty);
      expect(after.head.target, head);
      expect(File('${temp.path}/a.md').readAsStringSync(), 'a');
    },
  );
}
