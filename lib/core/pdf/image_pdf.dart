import 'dart:convert';
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

/// Format A4, en points PDF (1/72 de pouce).
const a4Width = 595.28;
const a4Height = 841.89;

/// Une page du PDF : une image RGB (3 octets par pixel, ligne après ligne)
/// posée en haut de la page, sur [drawWidth] × [drawHeight] points.
class PdfImagePage {
  PdfImagePage({
    required this.width,
    required this.height,
    required this.rgb,
    required this.drawWidth,
    required this.drawHeight,
  }) : assert(rgb.length == width * height * 3);

  /// Taille de l'image, en pixels.
  final int width;
  final int height;
  final Uint8List rgb;

  /// Taille de l'image sur la page, en points.
  final double drawWidth;
  final double drawHeight;
}

/// Écrit un PDF dont chaque page montre une image : le rendu de la note,
/// tel qu'il est affiché (demande de Bertrand du 19/12/2026). Écrit à la
/// main, sans dépendance : catalogue, pages, une image compressée par page
/// (FlateDecode), table des références.
///
/// Chaque image est centrée horizontalement et commence à [margin] points du
/// haut de la page.
Uint8List buildImagePdf(
  List<PdfImagePage> pages, {
  String? title,
  double pageWidth = a4Width,
  double pageHeight = a4Height,
  double margin = 40,
}) {
  if (pages.isEmpty) throw ArgumentError.value(pages, 'pages', 'vide');
  final out = BytesBuilder(copy: false);
  final offsets = <int>[];

  void write(String s) => out.add(latin1.encode(s));
  void object(int id, String body, [Uint8List? stream]) {
    offsets.add(out.length);
    assert(offsets.length == id);
    write('$id 0 obj\n$body\n');
    if (stream != null) {
      write('stream\n');
      out.add(stream);
      write('\nendstream\n');
    }
    write('endobj\n');
  }

  // 1 : catalogue, 2 : arbre des pages, 3 : informations, puis trois objets
  // par page (page, contenu, image).
  const firstPage = 4;
  int pageId(int i) => firstPage + i * 3;

  // En-tête, suivi d'un commentaire binaire (recommandé par la norme).
  write('%PDF-1.4\n%\u00e2\u00e3\u00cf\u00d3\n');
  object(1, '<< /Type /Catalog /Pages 2 0 R >>');
  final kids = [for (var i = 0; i < pages.length; i++) '${pageId(i)} 0 R'];
  object(
    2,
    '<< /Type /Pages /Kids [${kids.join(' ')}] /Count ${pages.length} >>',
  );
  object(
    3,
    '<< /Producer ${_text('Notium')}'
    '${title == null || title.isEmpty ? '' : ' /Title ${_text(title)}'} >>',
  );

  final zlib = ZLibCodec(level: 6);
  for (var i = 0; i < pages.length; i++) {
    final page = pages[i];
    final id = pageId(i);
    final x = (pageWidth - page.drawWidth) / 2;
    final y = pageHeight - margin - page.drawHeight;
    object(
      id,
      '<< /Type /Page /Parent 2 0 R '
      '/MediaBox [0 0 ${_num(pageWidth)} ${_num(pageHeight)}] '
      '/Resources << /XObject << /Im0 ${id + 2} 0 R >> >> '
      '/Contents ${id + 1} 0 R >>',
    );
    final content = latin1.encode(
      'q ${_num(page.drawWidth)} 0 0 ${_num(page.drawHeight)} '
      '${_num(x)} ${_num(y)} cm /Im0 Do Q',
    );
    object(id + 1, '<< /Length ${content.length} >>', content);
    final pixels = Uint8List.fromList(zlib.encode(page.rgb));
    object(
      id + 2,
      '<< /Type /XObject /Subtype /Image /Width ${page.width} '
      '/Height ${page.height} /ColorSpace /DeviceRGB /BitsPerComponent 8 '
      '/Filter /FlateDecode /Length ${pixels.length} >>',
      pixels,
    );
  }

  final xref = out.length;
  final size = offsets.length + 1;
  write('xref\n0 $size\n0000000000 65535 f \n');
  for (final offset in offsets) {
    write('${offset.toString().padLeft(10, '0')} 00000 n \n');
  }
  write(
    'trailer\n<< /Size $size /Root 1 0 R /Info 3 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return out.takeBytes();
}

/// Nombre écrit sans exposant, avec deux décimales au plus.
String _num(double v) {
  final s = v.toStringAsFixed(2);
  return s.contains('.') ? s.replaceFirst(RegExp(r'\.?0+$'), '') : s;
}

/// Chaîne de texte PDF : UTF-16BE avec marque d'ordre, en hexadécimal, ce
/// qui accepte les accents sans échappement.
String _text(String s) {
  final hex = StringBuffer('<FEFF');
  for (final unit in s.codeUnits) {
    hex.write(unit.toRadixString(16).padLeft(4, '0').toUpperCase());
  }
  hex.write('>');
  return hex.toString();
}

/// Ligne où couper une page de [height] lignes de pixels RGBA pour ne
/// trancher aucune ligne de texte : le milieu de la plus basse bande d'au
/// moins [minGap] lignes entièrement de la couleur du fond, au-dessous de
/// [minRow]. Sans bande blanche (grande image), la page est coupée en bas.
int findPageBreak(
  Uint8List rgba,
  int width,
  int height, {
  required int minRow,
  int minGap = 4,
  int background = 0xFFFFFFFF,
}) {
  final r = background >> 16 & 0xFF;
  final g = background >> 8 & 0xFF;
  final b = background & 0xFF;
  bool blank(int row) {
    final start = row * width * 4;
    for (var i = start; i < start + width * 4; i += 4) {
      if (rgba[i] != r || rgba[i + 1] != g || rgba[i + 2] != b) return false;
    }
    return true;
  }

  var run = 0;
  for (var row = height - 1; row >= minRow; row--) {
    if (blank(row)) {
      run++;
    } else {
      if (run >= minGap) return row + 1 + run ~/ 2;
      run = 0;
    }
  }
  // Bande blanche qui descend jusqu'au bas de la page ou remonte jusqu'à
  // minRow : on coupe en son milieu aussi.
  if (run >= minGap) return minRow + run ~/ 2;
  return height;
}

/// Les [rows] premières lignes d'une image RGBA, en RGB.
Uint8List rgbaToRgb(Uint8List rgba, int width, int rows) {
  final rgb = Uint8List(width * rows * 3);
  var j = 0;
  for (var i = 0; i < width * rows * 4; i += 4) {
    rgb[j++] = rgba[i];
    rgb[j++] = rgba[i + 1];
    rgb[j++] = rgba[i + 2];
  }
  return rgb;
}
