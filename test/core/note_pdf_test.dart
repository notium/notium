// Partage d'une note en PDF texte, avec ses images et ses enregistrements
// vocaux joints (demandes de Bertrand du 19/12/2026).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/pdf/note_pdf.dart';

final _fonts = NotePdfFonts(
  text: _font('fonts/text/app-text-regular.ttf'),
  italic: _font('fonts/text/app-text-italic.ttf'),
  code: _font('fonts/code/app-code-regular.ttf'),
);

ByteData _font(String path) =>
    ByteData.sublistView(File(path).readAsBytesSync());

const _labels = NotePdfLabels(
  voice: 'Message vocal',
  missingImage: 'Image introuvable',
  missingVoice: 'Message vocal introuvable',
);

/// PNG rouge de 4 × 3 pixels.
final _png = base64.decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAQAAAADCAIAAAA7ljmRAAAAFElEQVR4nGM8ISfHAANMDEgA'
  'hQMAJtoBCkAAOw8AAAAASUVORK5CYII=',
);

/// Le PDF, non compressé pour se relire.
Future<String> _pdf(
  String body, {
  String title = '',
  Map<String, Uint8List> images = const {},
  Map<String, NotePdfFile> voices = const {},
}) async => latin1.decode(
  await buildNotePdf(
    body: body,
    title: title,
    fonts: _fonts,
    labels: _labels,
    images: images,
    voices: voices,
    compress: false,
  ),
);

int _pages(String pdf) =>
    RegExp(r'/Type\s*/Page\b(?!s)').allMatches(pdf).length;

void main() {
  test('demande du 19/12/2026 : un PDF texte, avec les polices de '
      'l\'application embarquées', () async {
    final pdf = await _pdf(
      '# Courses\n\nDu **pain**, *frais*, ~~pas~~ de `code`.\n\n'
      '- [ ] lait\n- [x] œufs\n  - bio\n\n1. un\n2. deux\n\n'
      '> une citation\n\n```\nbloc\n```\n\n---\n\n|a|b|\n|-|-|\n|1|2|\n\n'
      '[un lien](https://example.org)',
      title: 'Courses',
    );
    expect(pdf, startsWith('%PDF-'));
    expect(_pages(pdf), 1);
    // Du texte, pas une image du rendu.
    expect(pdf, contains('/FontFile2'));
    expect(pdf, contains('/ToUnicode'));
    expect(pdf, isNot(contains('/Subtype/Image')));
    expect(pdf, contains('IBMPlexSans'));
    expect(pdf, contains('IBMPlexMono'));
    expect(pdf, contains('/URI(https://example.org)'));
  });

  test('une longue note tient sur plusieurs pages', () async {
    final body = List.generate(
      200,
      (i) => 'Paragraphe $i : une ligne de texte assez longue pour la page.',
    ).join('\n\n');
    expect(_pages(await _pdf(body)), greaterThan(3));
  });

  test('un long bloc de code ou une longue liste passe d\'une page à '
      'l\'autre', () async {
    final code =
        '```\n${List.generate(150, (i) => 'ligne $i').join('\n')}\n```';
    expect(_pages(await _pdf(code)), greaterThan(1));
    final list = List.generate(150, (i) => '- [ ] tâche $i').join('\n');
    expect(_pages(await _pdf(list)), greaterThan(1));
  });

  test('une note vide donne une page blanche', () async {
    final pdf = await _pdf('');
    expect(pdf, startsWith('%PDF-'));
    expect(_pages(pdf), 1);
  });

  test(
    'demande du 19/12/2026 : les images de la note sont dans le PDF',
    () async {
      final pdf = await _pdf(
        'Avant\n\n![Image]({{notium_img}}/2026/a%20b.png)\n\nAprès',
        images: {notePdfImageKey('{{notium_img}}/2026/a b.png'): _png},
      );
      // L'image, et son masque de transparence.
      expect(pdf, contains('/Subtype/Image/Width 4/Height 3'));
    },
  );

  test('bug du 31/12/2026 : image dont le nom a des espaces ou des '
      'parenthèses dans le PDF', () async {
    for (final name in const ['Screenshot From 13-33-41.png', 'p (1).png']) {
      final source = '{{notium_img}}/2026/12/31/$name';
      final pdf = await _pdf(
        'Avant\n![Image]($source)\nAprès',
        images: {notePdfImageKey(source): _png},
      );
      expect(pdf, contains('/Subtype/Image/Width 4/Height 3'), reason: name);
    }
  });

  test('image absente ou illisible : une mention, pas d\'échec', () async {
    final pdf = await _pdf(
      '![x](absente.png) ![y](cassee.png)',
      images: {
        'cassee.png': Uint8List.fromList([1, 2, 3]),
      },
    );
    expect(pdf, startsWith('%PDF-'));
    expect(pdf, isNot(contains('/Subtype/Image')));
  });

  test('demande du 19/12/2026 : chaque enregistrement vocal est joint au '
      'PDF, à sa place dans la note', () async {
    final audio = Uint8List.fromList(latin1.encode('OggS-enregistrement-test'));
    const src = '{{notium_voice}}/2026/12/19/20261219_100000_123456.ogg';
    final pdf = await _pdf(
      'Avant\n\n{{Voice}}($src)\n\nAprès',
      voices: {src: NotePdfFile('20261219_100000_123456.ogg', audio)},
    );
    expect(pdf, contains('/Subtype/FileAttachment'));
    expect(pdf, contains('/Name/Paperclip'));
    expect(pdf, contains('/Type/EmbeddedFile/Subtype/audio#2fogg'));
    expect(pdf, contains('/Params<</Size ${audio.length}>>'));
    expect(pdf, contains('/F(20261219_100000_123456.ogg)'));
    // Le fichier tel quel : il se réécoute une fois extrait.
    expect(pdf, contains('stream\nOggS-enregistrement-test\nendstream'));
  });

  test(
    'enregistrement introuvable : une mention, pas de pièce jointe',
    () async {
      final pdf = await _pdf('{{Voice}}({{notium_voice}}/absent.ogg)');
      expect(pdf, startsWith('%PDF-'));
      expect(pdf, isNot(contains('/FileAttachment')));
    },
  );

  test('type MIME des enregistrements', () {
    NotePdfFile f(String name) => NotePdfFile(name, Uint8List(0));
    expect(f('a.ogg').mimeType, 'audio/ogg');
    expect(f('a.M4A').mimeType, 'audio/mp4');
    expect(f('a.mp3').mimeType, 'audio/mpeg');
    expect(f('a.bin').mimeType, 'application/octet-stream');
  });

  test('clé d\'une image : encodée ou non, la même', () {
    expect(notePdfImageKey('a%20b.png'), 'a b.png');
    expect(notePdfImageKey('a b.png'), 'a b.png');
    expect(notePdfImageKey('100%.png'), '100%.png');
  });
}
