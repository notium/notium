// Résumé des notes sur les cartes (S05) : texte sans images, et source de la
// première image pour l'aperçu, demandé par Bertrand le 18/12/2026.
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/note_preview.dart';

void main() {
  test('bug du 31/12/2026 : image dont le nom a des espaces ou des '
      'parenthèses', () {
    for (final name in const ['Screenshot From 13-33-41.png', 'p (1).png']) {
      final source = '{{notium_img}}/2026/12/31/$name';
      final text = 'Avant\n![Image]($source)\nAprès';
      expect(firstImageSource(text), source);
      expect(notePreview(text), isNot(contains('png')));
    }
  });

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

  test('aperçu par morceaux, dans l\'ordre de la note (18/12/2026)', () {
    const text =
        '---\ntags: [a]\n---\n# Titre\n\n'
        '{{Voice}}({{notium_voice}}/2026/12/18/a.ogg)\n\n'
        'Entre **deux**\n'
        '![Image]({{notium_img}}/2026/12/18/p.png)\n'
        '{{Voice}}({{notium_voice}}/2026/12/18/b.ogg)\nFin\n';
    expect(notePreviewParts(text).map((p) => '$p'), [
      'texte: Titre',
      'voix: {{notium_voice}}/2026/12/18/a.ogg',
      'texte: Entre deux',
      'image: {{notium_img}}/2026/12/18/p.png',
      'voix: {{notium_voice}}/2026/12/18/b.ogg',
      'texte: Fin',
    ]);
    expect(notePreviewParts('Seul texte'), hasLength(1));
    expect(notePreviewParts(''), isEmpty);
  });

  group('listes et tâches dans l\'aperçu (demande du 22/12/2026) :', () {
    List<String> parts(String text) => [
      for (final part in notePreviewParts(text)) '$part',
    ];

    test('puces, quel que soit le caractère, et texte autour', () {
      expect(parts('Courses :\n- **Pain**\n* Lait\n+ Œufs\n\nFin'), [
        'texte: Courses :',
        'liste: • Pain | • Lait | • Œufs',
        'texte: Fin',
      ]);
    });

    test('numéros calculés comme dans l\'éditeur', () {
      expect(parts('1. un\n1. deux\n\n1. trois\n\nTexte\n4) quatre\n4) cinq'), [
        'liste: 1. un | 2. deux | 3. trois',
        'texte: Texte',
        'liste: 4) quatre | 5) cinq',
      ]);
    });

    test('tâches d\'une note ordinaire', () {
      expect(parts('- [ ] à faire\n- [x] fait\n* [X] fait aussi\n- [ ]'), [
        'liste: ☐ à faire | ☑ fait | ☑ fait aussi | ☐ ',
      ]);
    });

    test('niveaux, avec espaces ou tabulations', () {
      expect(parts('1. a\n   - b\n   - c\n     - [ ] d\n2. e\n\t- f'), [
        'liste: 1. a |   • b |   • c |     ☐ d | 2. e |   • f',
      ]);
    });

    test('suite d\'un élément sur la ligne suivante', () {
      expect(parts('- a\n  suite\n- b'), ['liste: • a\nsuite | • b']);
    });

    test('fins de ligne Windows et citation', () {
      expect(parts('Titre\r\n- [x] a\r\n- b\r\n'), [
        'texte: Titre',
        'liste: ☑ a | • b',
      ]);
      expect(parts('> - a\n> - b'), ['liste: • a | • b']);
    });

    test('ce qui n\'est pas une liste reste du texte', () {
      expect(parts('-5 degrés\n*italique* seul\n1.5 litre'), [
        'texte: -5 degrés\nitalique seul\n1.5 litre',
      ]);
      expect(parts('- - -'), ['texte: - - -']);
      expect(parts('```\n- a\n1. b\n```\n- c'), [
        'texte: - a\n1. b',
        'liste: • c',
      ]);
    });

    test('image et vocal entre les éléments', () {
      expect(
        parts(
          '- a\n![Image](p.png)\n- b\n'
          '{{Voice}}({{notium_voice}}/2026/12/22/v.ogg)\n1. c\n'
          '![Image](q.png)\n1. d',
        ),
        [
          'liste: • a',
          'image: p.png',
          'liste: • b',
          'voix: {{notium_voice}}/2026/12/22/v.ogg',
          'liste: 1. c',
          'image: q.png',
          'liste: 1. d',
        ],
      );
      expect(parts('- a ![Image](p.png) - b\n- c'), [
        'liste: • a',
        'image: p.png',
        'texte: - b',
        'liste: • c',
      ]);
    });

    test('note de type liste : titre puis tâches, ancien format compris', () {
      expect(
        parts(
          '---\ntype: Checklist\ntitle: Courses\n---\n'
          '- [ ] Pain\n[x] Lait\n- [ ] 2 * 3 œufs\n',
        ),
        ['texte: Courses', 'liste: ☐ Pain | ☑ Lait | ☐ 2 * 3 œufs'],
      );
    });
  });
}
