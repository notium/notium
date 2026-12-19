// Partage d'une note en PDF (demande de Bertrand du 19/12/2026) : écriture
// du PDF et choix des coupures de page.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/pdf/image_pdf.dart';

PdfImagePage _page(int width, int height, {int value = 255}) => PdfImagePage(
  width: width,
  height: height,
  rgb: Uint8List(width * height * 3)..fillRange(0, width * height * 3, value),
  drawWidth: width.toDouble(),
  drawHeight: height.toDouble(),
);

/// Image RGBA blanche de [width] × [height], avec de l'encre (noir) sur les
/// lignes de [ink].
Uint8List _rgba(int width, int height, Iterable<int> ink) {
  final data = Uint8List(width * height * 4)
    ..fillRange(0, width * height * 4, 255);
  for (final row in ink) {
    for (var x = 0; x < width; x++) {
      final i = (row * width + x) * 4;
      data[i] = data[i + 1] = data[i + 2] = 0;
    }
  }
  return data;
}

void main() {
  group('buildImagePdf', () {
    test('demande du 19/12/2026 : un PDF lisible, une page par image', () {
      final pdf = buildImagePdf([
        _page(4, 3),
        _page(2, 2, value: 0),
      ], title: 'Courses à faire');
      final text = latin1.decode(pdf);
      expect(text, startsWith('%PDF-1.4\n'));
      expect(text.trimRight(), endsWith('%%EOF'));
      expect(text, contains('/Type /Pages /Kids [4 0 R 7 0 R] /Count 2'));
      expect(RegExp(r'/Type /Page\b(?!s)').allMatches(text), hasLength(2));
      expect(text, contains('/MediaBox [0 0 595.28 841.89]'));
      expect(text, contains('/Width 4 /Height 3 /ColorSpace /DeviceRGB'));
      // Titre en UTF-16BE : les accents passent.
      final hex = StringBuffer('FEFF');
      for (final unit in 'Courses à faire'.codeUnits) {
        hex.write(unit.toRadixString(16).padLeft(4, '0').toUpperCase());
      }
      expect(text, contains('/Title <$hex>'));
    });

    test('la table des références pointe sur chaque objet', () {
      final pdf = buildImagePdf([_page(3, 3), _page(3, 3)]);
      final text = latin1.decode(pdf);
      final startxref = int.parse(
        RegExp(r'startxref\n(\d+)\n').firstMatch(text)![1]!,
      );
      expect(text.substring(startxref), startsWith('xref\n0 10\n'));
      final entries = RegExp(
        r'^(\d{10}) 00000 n $',
        multiLine: true,
      ).allMatches(text.substring(startxref)).toList();
      expect(entries, hasLength(9));
      for (var i = 0; i < entries.length; i++) {
        final offset = int.parse(entries[i][1]!);
        expect(text.substring(offset), startsWith('${i + 1} 0 obj\n'));
      }
    });

    test('les pixels sont compressés (FlateDecode) et se relisent', () {
      final page = _page(5, 4, value: 200);
      final pdf = buildImagePdf([page]);
      final text = latin1.decode(pdf);
      final m = RegExp(r'/Filter /FlateDecode /Length (\d+) >>\nstream\n')
          .firstMatch(text)!;
      final length = int.parse(m[1]!);
      final data = pdf.sublist(m.end, m.end + length);
      expect(ZLibCodec().decode(data), page.rgb);
    });

    test('l\'image est en haut de la page, dans la marge, centrée', () {
      final pdf = buildImagePdf([
        PdfImagePage(
          width: 1,
          height: 1,
          rgb: Uint8List(3),
          drawWidth: 500,
          drawHeight: 100,
        ),
      ], margin: 40);
      expect(
        latin1.decode(pdf),
        contains('q 500 0 0 100 47.64 701.89 cm /Im0 Do Q'),
      );
    });

    test('sans page, pas de PDF', () {
      expect(() => buildImagePdf([]), throwsArgumentError);
    });
  });

  group('findPageBreak', () {
    test('demande du 19/12/2026 : la page est coupée entre deux lignes de '
        'texte, jamais au milieu', () {
      // Lignes de texte sur 0–19, 26–45, 52–71 et 78–99 (la dernière
      // déborde du bas de la page).
      final ink = [
        for (final start in [0, 26, 52, 78])
          for (var r = start; r < start + 20 && r < 100; r++) r,
      ];
      final cut = findPageBreak(_rgba(10, 100, ink), 10, 100, minRow: 40);
      // Milieu de la bande blanche 72–77.
      expect(cut, 75);
      expect(ink, isNot(contains(cut)));
    });

    test('une bande trop fine (un « = ») n\'est pas une coupure', () {
      final ink = [for (var r = 0; r < 100; r++) r]..remove(90);
      expect(findPageBreak(_rgba(10, 100, ink), 10, 100, minRow: 50), 100);
    });

    test('sans bande blanche (grande image), coupe en bas de page', () {
      final ink = [for (var r = 0; r < 100; r++) r];
      expect(findPageBreak(_rgba(10, 100, ink), 10, 100, minRow: 50), 100);
    });

    test('ne remonte pas au-dessus de minRow', () {
      final ink = [for (var r = 30; r < 100; r++) r];
      expect(findPageBreak(_rgba(10, 100, ink), 10, 100, minRow: 50), 100);
    });
  });

  test('rgbaToRgb garde les premières lignes, sans l\'alpha', () {
    final rgba = Uint8List.fromList([1, 2, 3, 255, 4, 5, 6, 255, 7, 8, 9, 0]);
    expect(rgbaToRgb(rgba, 1, 2), [1, 2, 3, 4, 5, 6]);
  });
}
