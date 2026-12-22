// Bug du 22/12/2026 : images et vocaux arrivaient toujours en fin de note au
// lieu de l'emplacement du curseur (§8.3).
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/embed_insertion.dart';

const _image = '![Image]({{notium_img}}/2026/12/22/a.png)\n';

/// Ajoute l'image à [marked], où `|` est le curseur. Dans le résultat, `IMG`
/// tient lieu de la ligne de l'image et `|` marque le nouveau curseur.
String _insert(String marked) {
  final offset = marked.indexOf('|');
  final body = marked.replaceFirst('|', '');
  final result = EmbedInsertion.insert(body, _image, offset: offset);
  return result.text
      .replaceRange(result.cursor, result.cursor, '|')
      .replaceFirst(_image, 'IMG\n');
}

void main() {
  test('note vide : la ligne seule', () {
    expect(_insert('|'), 'IMG\n|');
  });

  test('sans curseur : en fin de note', () {
    final result = EmbedInsertion.insert('Texte', _image, offset: -1);
    expect(result.text, 'Texte\n$_image');
    expect(result.cursor, result.text.length);
  });

  group('CA-8.3-1 : à l\'emplacement du curseur', () {
    const cases = {
      'fin de note': ('Texte|', 'Texte\nIMG\n|'),
      'fin de note, sur une ligne vide': ('Texte\n|', 'Texte\nIMG\n|'),
      'début de note': ('|Texte', 'IMG\n|Texte'),
      'début de ligne': ('Un\n|Deux', 'Un\nIMG\n|Deux'),
      'fin de ligne': ('Un|\nDeux', 'Un\nIMG\n|Deux'),
      'ligne vide': ('Un\n\n|\n\nDeux', 'Un\n\nIMG\n|\nDeux'),
      'après une autre image': (
        '![a](b.png)|\nSuite',
        '![a](b.png)\nIMG\n|Suite',
      ),
    };
    for (final MapEntry(key: name, value: (before, after)) in cases.entries) {
      test(name, () => expect(_insert(before), after));
    }
  });

  group('CA-8.3-14 : ni un mot ni un élément Markdown n\'est coupé', () {
    const cases = {
      'milieu d\'un mot': ('Bon|jour', 'Bonjour\nIMG\n|'),
      'milieu d\'un mot suivi d\'un autre': (
        'Bon|jour Bertrand',
        'Bonjour \nIMG\n|Bertrand',
      ),
      'milieu du dernier mot d\'une ligne': (
        'Bon|jour\nBertrand',
        'Bonjour\nIMG\n|Bertrand',
      ),
      'la ponctuation reste avec son mot': (
        'Bon|jour, vous',
        'Bonjour, \nIMG\n|vous',
      ),
      'fin d\'un mot': ('un| deux', 'un \nIMG\n|deux'),
      'mot collé à du gras': (
        'm|ot**gras fort** a',
        'mot**gras fort** \nIMG\n|a',
      ),
      'gras collé à un mot': ('**a|b**c d', '**ab**c \nIMG\n|d'),
      'entre deux mots': ('un |deux', 'un \nIMG\n|deux'),
      'milieu d\'un élément de liste': (
        '- un d|eux\n- trois',
        '- un deux\nIMG\n|- trois',
      ),
      'dans du gras': ('a **b|c** d', 'a **bc** \nIMG\n|d'),
      'gras et italique imbriqués': (
        '**a *b|c* d** e',
        '**a *bc* d** \nIMG\n|e',
      ),
      'juste avant du gras': ('a |**b**', 'a \nIMG\n|**b**'),
      'juste après du gras': ('**a**| b', '**a** \nIMG\n|b'),
      'dans un lien': ('[a](http|://b.fr) c', '[a](http://b.fr) \nIMG\n|c'),
      'dans une adresse': ('https://a|.fr', 'https://a.fr\nIMG\n|'),
      'dans du code': ('`a|b` c', '`ab` \nIMG\n|c'),
      'dans une image': ('![a](b|.png)\nc', '![a](b.png)\nIMG\n|c'),
      'dans un vocal': (
        '{{Voice}}({{notium_voice}}/a|.ogg)',
        '{{Voice}}({{notium_voice}}/a.ogg)\nIMG\n|',
      ),
      'dans un filet': ('--|-\na', '---\nIMG\n|a'),
      'dans un bloc de code': (
        '```\na|b\n\nc\n```\n**d**',
        '```\nab\n\nc\n```\nIMG\n|**d**',
      ),
      'après la puce': ('a\n- |b', 'a\nIMG\n|- b'),
      'dans la case d\'une tâche': ('- [|x] a', 'IMG\n|- [x] a'),
      'après le numéro': ('1. |a', 'IMG\n|1. a'),
      'après la marque de titre': ('## |a', 'IMG\n|## a'),
      'après la marque de citation': ('> |a', 'IMG\n|> a'),
      'dans le retrait': ('- a\n  |- b', '- a\nIMG\n|  - b'),
    };
    for (final MapEntry(key: name, value: (before, after)) in cases.entries) {
      test(name, () => expect(_insert(before), after));
    }

    test('dans un tableau', () {
      const table = '| a | b |\n| - | - |\n| c | d |\n';
      for (var offset = 1; offset < table.length; offset++) {
        expect(
          EmbedInsertion.insert('${table}fin', _image, offset: offset).text,
          '$table${_image}fin',
          reason: 'curseur en $offset',
        );
      }
    });
  });

  test('aucun caractère de la note n\'est perdu, où que soit le curseur', () {
    const body =
        '# Titre\n\nUn **mot** et `du code`.\n- [ ] tâche\n1. [lien](a.md)\n'
        '\n```\ncode\n```\n| a |\n| - |\n![x](y.png)\n> cité\n---\nfin 🎉\n';
    for (var offset = -1; offset <= body.length; offset++) {
      final result = EmbedInsertion.insert(body, _image, offset: offset);
      final lines = result.text.split('\n');
      expect(
        result.text.replaceFirst(_image, ' ').trim().split(RegExp(r'\s+')),
        body.trim().split(RegExp(r'\s+')),
        reason: 'aucun mot coupé, curseur en $offset',
      );
      expect(lines.where((l) => '$l\n' == _image), hasLength(1));
      expect(
        result.text.replaceFirst(_image, '').replaceAll('\n', ''),
        body.replaceAll('\n', ''),
        reason: 'curseur en $offset',
      );
      expect(
        '\n'.allMatches(result.text).length,
        greaterThanOrEqualTo('\n'.allMatches(body).length),
        reason: 'curseur en $offset',
      );
      expect(result.text.substring(0, result.cursor), endsWith(_image));
    }
  });
}
