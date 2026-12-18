// Enregistrements vocaux (demande de Bertrand du 18/12/2026) : dossier,
// nom daté UTC, ligne `{{Voice}}(…)` qui n'est pas un lien Markdown.
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/note_filename.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/notes/note_voices.dart';

void main() {
  test('dossier .notium_voice/AAAA/MM/JJ', () {
    expect(
      NoteVoices.dayFolder(DateTime(2026, 3, 7)),
      '.notium_voice/2026/03/07',
    );
  });

  test('ligne écrite dans la note', () {
    const path = '.notium_voice/2026/12/18/20261218_204517_123456.ogg';
    expect(
      NoteVoices.markdownLine(NoteVoices.keywordPath(path)),
      '{{Voice}}({{notium_voice}}/2026/12/18/20261218_204517_123456.ogg)\n',
    );
    expect(() => NoteVoices.keywordPath('a.ogg'), throwsArgumentError);
  });

  test('seule la forme {{Voice}}(…) est reconnue, pas un lien Markdown', () {
    const text =
        'Texte\n'
        '[Voice]({{notium_voice}}/2026/12/18/lien.ogg)\n'
        '{{Voice}}({{notium_voice}}/2026/12/18/a.ogg)\n'
        '{{Voice}}(https://exemple.org/b.opus)\n';
    expect(NoteVoices.referencedIn(text), {'.notium_voice/2026/12/18/a.ogg'});
  });

  test('un chemin qui sortirait du dossier est refusé', () {
    expect(
      NoteVoices.resolve('{{notium_voice}}/../secret.md', root: '/depot'),
      isNull,
    );
    expect(
      NoteVoices.resolve(
        '{{notium_voice}}/2026/12/18/a.ogg',
        root: '/depot',
      )!.path,
      '/depot/.notium_voice/2026/12/18/a.ogg',
    );
  });

  test('nom daté UTC avec suffixe à 6 chiffres, comme les notes', () async {
    final temp = Directory.systemTemp.createTempSync('notium_voice');
    addTearDown(() => temp.deleteSync(recursive: true));
    final store = NoteStore(
      temp,
      filenames: NoteFilename(
        now: () => DateTime.utc(2026, 12, 18, 20, 45, 17),
        random: Random(1),
      ),
    );
    final path = await store.newVoicePath(
      '.ogg',
      now: DateTime(2026, 12, 18, 21, 45),
    );
    expect(
      path,
      matches(
        RegExp(r'^\.notium_voice/2026/12/18/20261218_204517_\d{6}\.ogg$'),
      ),
    );
    expect(
      Directory('${temp.path}/.notium_voice/2026/12/18').existsSync(),
      isTrue,
    );
  });
}
