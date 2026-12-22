// Images et enregistrements qu'une note utilise (bug et demande du
// 22/12/2026) : un fichier utilisé ne doit jamais être supprimé.
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/note_files.dart';

void main() {
  test('fichiers référencés : images et enregistrements, jamais hors de '
      'leurs dossiers', () {
    expect(
      NoteFiles.referencedIn(
        '![Image]({{notium_img}}/2026/12/18/a.jpg)\n'
        '{{Voice}}({{notium_voice}}/2026/12/18/v.ogg)\n'
        '![x]({{notium_img}}/../note.md)\n'
        '{{Voice}}({{notium_voice}}/../note.md)\n',
      ),
      {'.notium_img/2026/12/18/a.jpg', '.notium_voice/2026/12/18/v.ogg'},
    );
  });

  group('isReferenced', () {
    bool uses(String text, [String name = 'ma photo (1) été.jpg']) =>
        NoteFiles.isReferenced(text, '.notium_img/2026/12/18/$name');

    test('nom avec espaces, parenthèses et accents', () {
      expect(
        uses('![Image]({{notium_img}}/2026/12/18/ma photo (1) été.jpg)'),
        isTrue,
      );
    });

    test('chemin encodé, même avec un « % » ordinaire dans la note', () {
      expect(
        uses(
          'Sûr à 100 %, 50% !\n![Image]'
          '({{notium_img}}/2026/12/18/ma%20photo%20(1)%20%C3%A9t%C3%A9.jpg)',
        ),
        isTrue,
      );
    });

    test('chemin sans le mot-clé', () {
      expect(uses('![x](../.notium_img/2026/12/18/a.jpg)', 'a.jpg'), isTrue);
    });

    test('même nom à une autre date, ou autre nom : non', () {
      expect(uses('![x]({{notium_img}}/2026/12/17/a.jpg)', 'a.jpg'), isFalse);
      expect(uses('![x]({{notium_img}}/2026/12/18/b.jpg)', 'a.jpg'), isFalse);
      expect(uses('Texte', 'a.jpg'), isFalse);
    });
  });
}
