// Résumé des notes sur les cartes (S05) : texte sans images, et source de la
// première image pour l'aperçu, demandé par Bertrand le 18/12/2026.
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/note_preview.dart';

void main() {
  test('la première image est trouvée, au format de notium-v1 ou non', () {
    expect(
      firstImageSource('Texte\n![Image]({{notium_img}}/2026/12/a.jpg)\n'),
      '{{notium_img}}/2026/12/a.jpg',
    );
    expect(
      firstImageSource('![x](img/b.png "titre") ![y](c.png)'),
      'img/b.png',
    );
    expect(firstImageSource('![x](<dossier/d e.png>)'), 'dossier/d e.png');
    expect(firstImageSource('Pas d\'image, juste [un lien](a.md)'), isNull);
    expect(firstImageSource('![vide]()'), isNull);
  });

  test('l\'image de l\'en-tête YAML ne compte pas', () {
    expect(firstImageSource('---\ncover: "![x](a.png)"\n---\nTexte'), isNull);
  });

  test('le résumé ne montre pas les images en clair', () {
    expect(
      notePreview('Avant\n\n![Image]({{notium_img}}/2026/12/a.jpg)\n\nAprès'),
      'Avant\n\nAprès',
    );
    expect(notePreview('![Image](a.jpg)\n'), isEmpty);
  });

  test('enregistrements vocaux : la carte montre un lecteur, pas la ligne '
      '(18/12/2026)', () {
    const text =
        'Mémo\n\n{{Voice}}({{notium_voice}}/2026/12/18/a.ogg)\n\nSuite\n'
        '{{Voice}}({{notium_voice}}/2026/12/18/b.ogg)\n';
    expect(firstVoiceSource(text), '{{notium_voice}}/2026/12/18/a.ogg');
    expect(notePreview(text), 'Mémo\n\nSuite');
    expect(firstVoiceSource('[Voice]({{notium_voice}}/a.ogg)'), isNull);
    expect(firstVoiceSource('Sans voix'), isNull);
  });
}
