// Rendu Markdown en direct de l'éditeur, façon Typora (demande de Bertrand
// du 19/12/2026) : découpage du texte en morceaux.
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/live_markdown.dart';

/// Morceaux de [text] : (texte, style, marque ?, objet inséré).
List<(String, String, bool, LiveEmbed?)> _runs(String text) => [
  for (final r in LiveMarkdown.parse(text).runs)
    (text.substring(r.start, r.end), '${r.style}', r.syntax, r.embed),
];

void main() {
  test('les morceaux couvrent tout le texte, sans trou ni chevauchement', () {
    const text =
        '# Titre\n\nDu **gras** et `code`\n- un\n- [x] fait\n> cité\n'
        '```\nbloc\n```\n![Image]({{notium_img}}/a.png)\n---\nFin';
    final runs = LiveMarkdown.parse(text).runs;
    var at = 0;
    for (final r in runs) {
      expect(r.start, at);
      expect(r.end, greaterThan(r.start));
      at = r.end;
    }
    expect(at, text.length);
  });

  test('titre : marque masquable, texte en style de titre', () {
    expect(_runs('## Sous-titre'), [
      ('## ', 'h2', true, null),
      ('Sous-titre', 'h2', false, null),
    ]);
  });

  test('gras, italique, barré, code et lien', () {
    expect(_runs('a **b** *c* ~~d~~ `e` [f](g)'), [
      ('a ', 'plain', false, null),
      ('**', 'bold', true, null),
      ('b', 'bold', false, null),
      ('**', 'bold', true, null),
      (' ', 'plain', false, null),
      ('*', 'italic', true, null),
      ('c', 'italic', false, null),
      ('*', 'italic', true, null),
      (' ', 'plain', false, null),
      ('~~', 'strike', true, null),
      ('d', 'strike', false, null),
      ('~~', 'strike', true, null),
      (' ', 'plain', false, null),
      ('`', 'code', true, null),
      ('e', 'code', false, null),
      ('`', 'code', true, null),
      (' ', 'plain', false, null),
      ('[', 'link', true, null),
      ('f', 'link', false, null),
      ('](g)', 'link', true, null),
    ]);
  });

  test('gras et italique imbriqués, et ***les deux***', () {
    expect(_runs('**a *b* c**'), [
      ('**', 'bold', true, null),
      ('a ', 'bold', false, null),
      ('*', 'bold+italic', true, null),
      ('b', 'bold+italic', false, null),
      ('*', 'bold+italic', true, null),
      (' c', 'bold', false, null),
      ('**', 'bold', true, null),
    ]);
    expect(_runs('***x***').map((r) => r.$2).toSet(), {'bold+italic'});
  });

  test('pas de Markdown dans le code ni dans un mot_avec_soulignés', () {
    expect(_runs('`**a**`')[1], ('**a**', 'code', false, null));
    expect(_runs('nom_de_fichier'), [('nom_de_fichier', 'plain', false, null)]);
    expect(_runs(r'\*pas italique\*'), [
      (r'\', 'plain', true, null),
      ('*pas italique', 'plain', false, null),
      (r'\', 'plain', true, null),
      ('*', 'plain', false, null),
    ]);
  });

  test('listes : puce, case de tâche ; numéros gardés', () {
    final bullet = LiveMarkdown.parse('- un').runs.first;
    expect(bullet.display, '•');
    expect(_runs('- [ ] a').map((r) => r.$4), [
      null,
      const LiveCheckbox(false),
      null,
      null,
    ]);
    expect(_runs('- [x] a')[1].$4, const LiveCheckbox(true));
    expect(_runs('1. un'), [
      ('1.', 'plain', false, null),
      (' un', 'plain', false, null),
    ]);
  });

  test('citation : barre à la place du >', () {
    expect(_runs('> cité'), [
      ('>', 'quote', false, const LiveQuoteBar()),
      (' cité', 'quote', false, null),
    ]);
  });

  test('bloc de code : clôtures masquables, contenu brut', () {
    expect(_runs('```\n**a**\n```\nb'), [
      ('```\n', 'codeBlock', true, null),
      ('**a**\n', 'codeBlock', false, null),
      ('```\n', 'codeBlock', true, null),
      ('b', 'plain', false, null),
    ]);
  });

  test('bug signalé le 19/12/2026 : le texte collé à l\'ouverture d\'un bloc '
      'de code (```du code) était masqué avec elle', () {
    expect(_runs('```du code\nsuite```\nb'), [
      ('```', 'codeBlock', true, null),
      ('du code\n', 'codeBlock', false, null),
      ('suite', 'codeBlock', false, null),
      ('```', 'codeBlock', true, null),
      ('\n', 'codeBlock', false, null),
      ('b', 'plain', false, null),
    ]);
  });

  test('image, enregistrement vocal et filet : objets insérés', () {
    expect(_runs('![Image]({{notium_img}}/2026/12/a.png)'), [
      (
        '![Image]({{notium_img}}/2026/12/a.png)',
        'plain',
        false,
        const LiveImage('{{notium_img}}/2026/12/a.png', 'Image'),
      ),
    ]);
    expect(
      _runs('{{Voice}}({{notium_voice}}/2026/12/18/a.ogg)').single.$4,
      const LiveVoice('{{notium_voice}}/2026/12/18/a.ogg'),
    );
    expect(_runs('---').single.$4, const LiveRule());
  });

  test('bug du 31/12/2026 : une image dont le nom a des espaces ou des '
      'parenthèses est un objet inséré', () {
    for (final name in const [
      'Screenshot From 2026-12-31 13-33-41.png',
      'photo (1).png',
      'photo(1).png',
      'a(1.png',
    ]) {
      final source = '{{notium_img}}/2026/12/31/$name';
      for (final line in [
        '![Image]($source)',
        '![Image](<$source>)',
        '![Image]($source "titre")',
      ]) {
        expect(_runs(line).single.$4, LiveImage(source, 'Image'), reason: line);
      }
    }
    // Le texte qui suit l'image n'en fait pas partie.
    expect(
      _runs('![Image]({{notium_img}}/a b.png) (voir ici)').first.$4,
      const LiveImage('{{notium_img}}/a b.png', 'Image'),
    );
  });

  group('bug signalé le 19/12/2026 : numéros des listes écrits en dur', () {
    /// Numéros affichés des éléments numérotés de [text].
    List<String> numbers(String text) => [
      for (final r in LiveMarkdown.parse(text).runs)
        if (r.display != null && RegExp(r'^\d').hasMatch(r.display!))
          r.display!
        else if (r.embed case LiveNumber(:final label))
          label,
    ];

    test('les éléments sont numérotés à la suite du premier, quel que '
        'soit le chiffre saisi', () {
      expect(numbers('1. a\n2. b\n2. inséré\n3. c'), ['1.', '2.', '3.', '4.']);
      expect(numbers('1. a\n1. b\n1. c'), ['1.', '2.', '3.']);
      expect(numbers('3) a\n1) b'), ['3)', '4)']);
    });

    test('un numéro plus long que le chiffre saisi est un objet inséré', () {
      final text = List.generate(10, (i) => '1. e$i').join('\n');
      expect(numbers(text).last, '10.');
      final last = LiveMarkdown.parse(text).runs
          .lastWhere((r) => r.embed != null);
      expect(text.substring(last.start, last.end), '1.');
    });

    test('listes imbriquées, lignes vides, puces et paragraphes', () {
      expect(numbers('1. a\n    1. a1\n    5. a2\n1. b\n\n1. c'), [
        '1.',
        '1.',
        '2.',
        '2.',
        '3.',
      ]);
      expect(numbers('1. a\ntexte\n1. b'), ['1.', '1.']);
      expect(numbers('1. a\n- puce\n1. b'), ['1.', '1.']);
      expect(numbers('1. a\n  suite de a\n1. b'), ['1.', '2.']);
    });
  });

  test('lignes de la sélection', () {
    final doc = LiveMarkdown.parse('un\ndeux\ntrois');
    expect(doc.linesBetween(0, 0), {0});
    expect(doc.linesBetween(4, 4), {1});
    expect(doc.linesBetween(1, 9), {0, 1, 2});
    expect(doc.linesBetween(-1, -1), isEmpty);
    // Fin de ligne : le curseur après « un » est encore sur la ligne 0.
    expect(doc.linesBetween(2, 2), {0});
  });

  test('une note de 2 000 lignes est découpée rapidement', () {
    final text = List.filled(
      2000,
      'Du **gras**, de l\'*italique* et un [lien](https://ex.org).',
    ).join('\n');
    final watch = Stopwatch()..start();
    LiveMarkdown.parse(text);
    expect(watch.elapsedMilliseconds, lessThan(500));
  });
}
