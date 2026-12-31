import 'dart:typed_data';

import 'package:markdown/markdown.dart' as md;
import 'package:path/path.dart' as p;
import 'package:pdf/pdf.dart';
// Objets PDF bruts (dictionnaires, flux) : le paquet ne sait joindre que du
// texte, il faut écrire nous-mêmes la pièce jointe d'un enregistrement.
// ignore: implementation_imports
import 'package:pdf/src/priv.dart';
import 'package:pdf/widgets.dart' as pw;

import '../notes/note_images.dart';
import '../notes/note_voices.dart';

/// Polices embarquées dans le PDF : celles de l'application (§5.4).
class NotePdfFonts {
  const NotePdfFonts({
    required this.text,
    required this.italic,
    required this.code,
  });

  final ByteData text;
  final ByteData italic;
  final ByteData code;
}

/// Un fichier de la note joint au PDF (enregistrement vocal).
class NotePdfFile {
  const NotePdfFile(this.name, this.bytes);

  final String name;
  final Uint8List bytes;

  /// Type MIME, d'après l'extension.
  String get mimeType => switch (p.extension(name).toLowerCase()) {
    '.ogg' || '.opus' || '.oga' => 'audio/ogg',
    '.m4a' || '.mp4' || '.aac' => 'audio/mp4',
    '.mp3' => 'audio/mpeg',
    '.wav' => 'audio/wav',
    '.webm' => 'audio/webm',
    _ => 'application/octet-stream',
  };
}

/// Textes écrits dans le PDF, dans la langue de l'application.
class NotePdfLabels {
  const NotePdfLabels({
    required this.voice,
    required this.missingImage,
    required this.missingVoice,
  });

  /// Devant le nom d'un enregistrement joint (« Message vocal »).
  final String voice;
  final String missingImage;
  final String missingVoice;
}

/// Clé d'une image dans `images` de [buildNotePdf] : sa source décodée, que
/// le Markdown l'écrive encodée (`%20`) ou non.
String notePdfImageKey(String src) {
  try {
    return Uri.decodeFull(src);
  } on ArgumentError {
    return src;
  }
}

/// Couleurs du papier.
const _ink = PdfColor.fromInt(0xFF1A1A1A);
const _muted = PdfColor.fromInt(0xFF666666);
const _accent = PdfColor.fromInt(0xFFD9A33A);
const _shade = PdfColor.fromInt(0xFFF0F0F0);
const _rule = PdfColor.fromInt(0xFFBBBBBB);

/// Taille du texte courant, en points.
const _body = 11.0;
const _headingSizes = [20.0, 17.0, 15.0, 13.0, 12.0, 11.0];

/// Écrit le PDF d'une note : du vrai texte (sélectionnable, polices de
/// l'application embarquées), mis en pages A4 (demande de Bertrand du
/// 19/12/2026).
///
/// [body] est le Markdown de la note, sans en-tête YAML. Les images sont
/// prises dans [images] et les enregistrements vocaux dans [voices], par
/// leur source telle qu'elle est écrite dans la note ; chaque
/// enregistrement est joint au PDF, à l'endroit où il est dans la note.
Future<Uint8List> buildNotePdf({
  required String body,
  required NotePdfFonts fonts,
  required NotePdfLabels labels,
  String title = '',
  Map<String, Uint8List> images = const {},
  Map<String, NotePdfFile> voices = const {},
  // Faux dans les tests : le PDF se relit en clair.
  bool compress = true,
}) async {
  final text = pw.Font.ttf(fonts.text);
  final italic = pw.Font.ttf(fonts.italic);
  final theme = pw.ThemeData.withFont(
    base: text,
    italic: italic,
    // Pas de graisse grasse parmi les polices : le gras est simulé par un
    // contour (_Bold).
    bold: text,
    boldItalic: italic,
  );
  final doc = pw.Document(
    compress: compress,
    title: title.isEmpty ? null : title,
    creator: 'Notium',
    producer: 'Notium',
    theme: theme.copyWith(
      defaultTextStyle: theme.defaultTextStyle.copyWith(
        fontSize: _body,
        color: _ink,
        lineSpacing: 2,
      ),
    ),
  );
  final parser = TtfParser(fonts.text);
  final builder = _Builder(
    code: pw.Font.ttf(fonts.code),
    descent: parser.descent / parser.unitsPerEm,
    labels: labels,
    images: images,
    voices: voices,
  );
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4.copyWith(
        marginLeft: 2 * PdfPageFormat.cm,
        marginRight: 2 * PdfPageFormat.cm,
        marginTop: 2 * PdfPageFormat.cm,
        marginBottom: 2 * PdfPageFormat.cm,
      ),
      maxPages: 1000,
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          '${context.pageNumber} / ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 8, color: _muted),
        ),
      ),
      build: (_) {
        final blocks = builder.note(body);
        return blocks.isEmpty ? [pw.SizedBox()] : blocks;
      },
    ),
  );
  return doc.save();
}

/// Image de Notium, dont le chemin peut contenir des espaces et des
/// parenthèses (voir [NoteImages.target]). Les autres images sont lues par le
/// paquet markdown.
class _NoteImageSyntax extends md.InlineSyntax {
  _NoteImageSyntax()
    : super(
        r'!\[([^\]]*)\]\(\s*'
        '(?=<?${RegExp.escape(NoteImages.keyword)})${NoteImages.target}'
        r'''(?:\s+(?:"[^"]*"|'[^']*'))?\s*\)''',
      );

  @override
  bool onMatch(md.InlineParser parser, Match match) {
    parser.addNode(
      md.Element.empty('img')
        ..attributes['src'] = match[2] ?? match[3]!
        ..attributes['alt'] = match[1]!,
    );
    return true;
  }
}

/// Traduit le Markdown en widgets du paquet pdf, bloc par bloc. Les blocs
/// sont mis à plat (une liste, une citation donnent un widget par
/// paragraphe), pour que la mise en pages puisse couper entre deux.
class _Builder {
  _Builder({
    required this.code,
    required this.descent,
    required this.labels,
    required this.images,
    required this.voices,
  });

  final pw.Font code;

  /// Jambage du texte, en fraction de la taille (négatif).
  final double descent;
  final NotePdfLabels labels;
  final Map<String, Uint8List> images;
  final Map<String, NotePdfFile> voices;

  /// Les blocs de la note, avec un bloc pour chaque `{{Voice}}(…)`.
  List<pw.Widget> note(String body) {
    final out = <pw.Widget>[];
    var start = 0;
    for (final m in NoteVoices.link.allMatches(body)) {
      out.addAll(markdown(body.substring(start, m.start)));
      out.add(_voice(m[1]!));
      start = m.end;
    }
    out.addAll(markdown(body.substring(start)));
    return out;
  }

  List<pw.Widget> markdown(String text) {
    if (text.trim().isEmpty) return const [];
    final nodes = md.Document(
      extensionSet: md.ExtensionSet.gitHubFlavored,
      encodeHtml: false,
      inlineSyntaxes: [_NoteImageSyntax()],
    ).parse(text);
    final out = <pw.Widget>[];
    for (final node in nodes) {
      _block(node, out, const _Indent());
    }
    return out;
  }

  pw.Widget _voice(String src) {
    final file = voices[src];
    final name = file?.name ?? p.basename(Uri.decodeFull(src));
    final row = pw.Row(
      children: [
        pw.SizedBox(width: 14, height: 14),
        pw.SizedBox(width: 6),
        pw.Expanded(
          child: pw.Text(
            file == null
                ? '${labels.missingVoice} ($name)'
                : '${labels.voice} : $name',
            style: pw.TextStyle(color: _muted, fontStyle: pw.FontStyle.italic),
          ),
        ),
      ],
    );
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: file == null
          ? row
          : pw.Stack(
              children: [
                row,
                pw.Positioned(
                  left: 0,
                  top: 0,
                  child: pw.Annotation(
                    builder: _Attachment(file, '${labels.voice} : $name'),
                    child: pw.SizedBox(width: 14, height: 14),
                  ),
                ),
              ],
            ),
    );
  }

  void _block(md.Node node, List<pw.Widget> out, _Indent indent) {
    if (node is md.Text) {
      if (node.text.trim().isNotEmpty) {
        _paragraph([node], out, indent, const _Style());
      }
      return;
    }
    if (node is! md.Element) return;
    final children = node.children ?? const <md.Node>[];
    switch (node.tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        final level = int.parse(node.tag.substring(1));
        _paragraph(
          children,
          out,
          indent,
          _Style(bold: true, size: _headingSizes[level - 1]),
          top: level <= 2 ? 10 : 6,
        );
      case 'p':
        _paragraph(children, out, indent, const _Style());
      case 'blockquote':
        for (final child in children) {
          _block(child, out, indent.quoted());
        }
      case 'ul' || 'ol':
        var number = int.tryParse(node.attributes['start'] ?? '') ?? 1;
        for (final item in children) {
          if (item is! md.Element || item.tag != 'li') continue;
          _item(item, out, indent, node.tag == 'ol' ? '${number++}.' : null);
        }
      case 'pre':
        final source = node.textContent.replaceFirst(RegExp(r'\n$'), '');
        final lines = source.split('\n');
        for (var i = 0; i < lines.length; i++) {
          out.add(
            indent.wrap(
              pw.Container(
                color: _shade,
                padding: pw.EdgeInsets.fromLTRB(
                  6,
                  i == 0 ? 6 : 0,
                  6,
                  i == lines.length - 1 ? 6 : 0,
                ),
                margin: pw.EdgeInsets.only(
                  top: i == 0 ? 4 : 0,
                  bottom: i == lines.length - 1 ? 4 : 0,
                ),
                child: pw.Text(
                  lines[i].isEmpty ? ' ' : lines[i],
                  style: pw.TextStyle(font: code, fontSize: _body - 1),
                ),
              ),
            ),
          );
        }
      case 'hr':
        out.add(
          indent.wrap(
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 8),
              child: pw.Divider(color: _rule, thickness: 0.5, height: 1),
            ),
          ),
        );
      case 'table':
        out.add(indent.wrap(_table(node)));
      case 'img':
        out.add(indent.wrap(_image(node)));
      default:
        // Balise inconnue (HTML brut…) : son texte.
        if (node.textContent.trim().isNotEmpty) {
          _paragraph(children, out, indent, const _Style());
        }
    }
  }

  /// Un élément de liste : sa puce (ou son numéro, ou sa case), puis ses
  /// blocs, décalés.
  void _item(md.Element item, List<pw.Widget> out, _Indent indent, String? n) {
    var children = item.children ?? const <md.Node>[];
    bool? checked;
    if (children.firstOrNull case md.Element(tag: 'input', :final attributes)) {
      checked = attributes['checked'] == 'true';
      children = children.skip(1).toList();
    }
    final pw.Widget marker = switch ((checked, n)) {
      (final bool checked, _) => pw.Align(
        alignment: pw.Alignment.topLeft,
        child: _Checkbox(checked: checked),
      ),
      (null, final String n) => pw.Text(n),
      _ => pw.Text('•'),
    };
    final inner = indent.listed(marker);
    // Texte direct (liste serrée) et blocs (liste aérée, sous-listes).
    final inline = <md.Node>[];
    void flush() {
      if (inline.isEmpty) return;
      _paragraph(List.of(inline), out, inner, const _Style());
      inline.clear();
    }

    for (final child in children) {
      if (child is md.Element && _isBlock(child.tag)) {
        flush();
        _block(child, out, inner);
      } else {
        inline.add(child);
      }
    }
    flush();
    // Élément vide : la puce seule.
    if (!inner.markerUsed) out.add(inner.wrap(pw.Text(' ')));
  }

  static bool _isBlock(String tag) => const {
    'p',
    'ul',
    'ol',
    'pre',
    'blockquote',
    'table',
    'hr',
    'h1',
    'h2',
    'h3',
    'h4',
    'h5',
    'h6',
  }.contains(tag);

  /// Un paragraphe ; une image au milieu du texte le coupe en deux.
  void _paragraph(
    List<md.Node> nodes,
    List<pw.Widget> out,
    _Indent indent,
    _Style style, {
    double top = 0,
  }) {
    final spans = <pw.InlineSpan>[];
    void flush() {
      // Retours à la ligne en bord de paragraphe : sans effet à l'écran.
      while (spans.isNotEmpty &&
          spans.last is pw.TextSpan &&
          (spans.last as pw.TextSpan).text == '\n') {
        spans.removeLast();
      }
      if (spans.isEmpty) return;
      out.add(
        indent.wrap(
          pw.Padding(
            padding: pw.EdgeInsets.only(top: top, bottom: 4),
            child: pw.RichText(text: pw.TextSpan(children: List.of(spans))),
          ),
        ),
      );
      spans.clear();
    }

    for (final node in nodes) {
      if (node is md.Element && node.tag == 'img') {
        flush();
        out.add(indent.wrap(_image(node)));
      } else {
        spans.addAll(_inline(node, style));
      }
    }
    flush();
  }

  List<pw.InlineSpan> _inline(md.Node node, _Style s) {
    if (node is md.Text) {
      // Un retour à la ligne simple est une espace, comme à l'écran.
      return _words(node.text.replaceAll('\n', ' '), s);
    }
    if (node is! md.Element) return const [];
    final children = node.children ?? const <md.Node>[];
    List<pw.InlineSpan> all(_Style style) => [
      for (final child in children) ..._inline(child, style),
    ];
    return switch (node.tag) {
      'strong' => all(s.copy(bold: true)),
      'em' => all(s.copy(italic: true)),
      'del' => all(s.copy(strike: true)),
      'code' => _words(node.textContent, s.copy(code: true)),
      'br' => [const pw.TextSpan(text: '\n')],
      'a' => [
        pw.TextSpan(
          children: all(s.copy(link: true)),
          annotation: node.attributes['href'] == null
              ? null
              : pw.AnnotationUrl(node.attributes['href']!),
        ),
      ],
      // Une image dans un lien ou un titre : son texte.
      'img' => _words(node.attributes['alt'] ?? '', s),
      _ => all(s),
    };
  }

  /// Le texte d'un morceau. En gras, chaque mot est une boîte à part : le
  /// paquet pdf ne remet pas le mode « rempli » après un mot contourné, la
  /// boîte le rétablit (q … Q) pour la suite du paragraphe.
  List<pw.InlineSpan> _words(String text, _Style s) {
    final style = s.text(code);
    if (!s.bold || s.code) return [pw.TextSpan(text: text, style: style)];
    final size = s.size ?? _body;
    return [
      for (final part in RegExp(r'\s+|\S+').allMatches(text))
        if (part[0]!.trim().isEmpty)
          pw.TextSpan(text: part[0], style: style)
        else
          pw.WidgetSpan(
            baseline: descent * size,
            child: _Bold(
              stroke: size * 0.04,
              child: pw.Text(part[0]!, style: style),
            ),
          ),
    ];
  }

  pw.Widget _image(md.Element node) {
    final src = node.attributes['src'] ?? '';
    final bytes = images[notePdfImageKey(src)];
    pw.ImageProvider? image;
    if (bytes != null) {
      try {
        image = pw.MemoryImage(bytes);
      } catch (_) {
        image = null;
      }
    }
    if (image == null) {
      return pw.Padding(
        padding: const pw.EdgeInsets.symmetric(vertical: 4),
        child: pw.Text(
          labels.missingImage,
          style: pw.TextStyle(color: _muted, fontStyle: pw.FontStyle.italic),
        ),
      );
    }
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 6),
      child: pw.Align(
        alignment: pw.Alignment.centerLeft,
        child: pw.ConstrainedBox(
          // Taille de l'écran (un pixel de l'image ≈ 0,75 point), jamais
          // plus haute qu'une page.
          constraints: pw.BoxConstraints(
            maxWidth: (image.width ?? 600) * 0.75,
            maxHeight: 600,
          ),
          child: pw.Image(image, fit: pw.BoxFit.contain),
        ),
      ),
    );
  }

  pw.Widget _table(md.Element table) {
    final rows = <pw.TableRow>[];
    for (final section in table.children ?? const <md.Node>[]) {
      if (section is! md.Element) continue;
      for (final row in section.children ?? const <md.Node>[]) {
        if (row is! md.Element || row.tag != 'tr') continue;
        final header = section.tag == 'thead';
        rows.add(
          pw.TableRow(
            decoration: header ? const pw.BoxDecoration(color: _shade) : null,
            children: [
              for (final cell in row.children ?? const <md.Node>[])
                if (cell is md.Element)
                  pw.Padding(
                    padding: const pw.EdgeInsets.all(4),
                    child: pw.RichText(
                      text: pw.TextSpan(
                        children: [
                          for (final n in cell.children ?? const <md.Node>[])
                            ..._inline(n, _Style(bold: header)),
                        ],
                      ),
                    ),
                  ),
            ],
          ),
        );
      }
    }
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Table(
        border: pw.TableBorder.all(color: _rule, width: 0.5),
        children: rows,
      ),
    );
  }
}

/// Style d'un morceau de texte.
class _Style {
  const _Style({
    this.bold = false,
    this.italic = false,
    this.strike = false,
    this.code = false,
    this.link = false,
    this.size,
  });

  /// Taille du texte (titres) ; null pour le texte courant.
  final double? size;
  final bool bold;
  final bool italic;
  final bool strike;
  final bool code;
  final bool link;

  _Style copy({
    bool? bold,
    bool? italic,
    bool? strike,
    bool? code,
    bool? link,
  }) => _Style(
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    strike: strike ?? this.strike,
    code: code ?? this.code,
    link: link ?? this.link,
    size: size,
  );

  pw.TextStyle text(pw.Font codeFont) => pw.TextStyle(
    font: code ? codeFont : null,
    fontSize: code ? (size ?? _body) - 1 : size ?? _body,
    fontStyle: italic ? pw.FontStyle.italic : null,
    background: code ? const pw.BoxDecoration(color: _shade) : null,
    renderingMode: bold ? PdfTextRenderingMode.fillAndStroke : null,
    decoration: switch ((strike, link)) {
      (true, true) => pw.TextDecoration.combine([
        pw.TextDecoration.lineThrough,
        pw.TextDecoration.underline,
      ]),
      (true, false) => pw.TextDecoration.lineThrough,
      (false, true) => pw.TextDecoration.underline,
      _ => null,
    },
    decorationThickness: 0.5,
  );
}

/// Retrait d'un bloc : niveaux de liste et de citation, du plus extérieur
/// au plus intérieur. Un niveau de liste pose sa puce devant le premier bloc
/// de son élément, puis décale les suivants.
class _Indent {
  const _Indent([this.levels = const []]);

  final List<_Level> levels;

  _Indent quoted() => _Indent([...levels, _Level(quote: true)]);

  _Indent listed(pw.Widget marker) =>
      _Indent([...levels, _Level(marker: marker)]);

  /// La puce du niveau le plus intérieur est déjà posée.
  bool get markerUsed => levels.lastOrNull?.used ?? false;

  pw.Widget wrap(pw.Widget child) {
    var result = child;
    for (final level in levels.reversed) {
      if (level.quote) {
        result = pw.Container(
          padding: const pw.EdgeInsets.only(left: 10),
          decoration: const pw.BoxDecoration(
            border: pw.Border(left: pw.BorderSide(color: _accent, width: 2)),
          ),
          child: result,
        );
      } else if (level.marker case final marker? when !level.used) {
        level.used = true;
        result = pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 18,
              child: pw.Padding(
                padding: const pw.EdgeInsets.only(top: 1.5),
                child: marker,
              ),
            ),
            pw.Expanded(child: result),
          ],
        );
      } else {
        result = pw.Padding(
          padding: const pw.EdgeInsets.only(left: 18),
          child: result,
        );
      }
    }
    return result;
  }
}

class _Level {
  _Level({this.quote = false, this.marker});

  final bool quote;
  final pw.Widget? marker;
  bool used = false;
}

/// Case d'une liste de tâches, dessinée (les polices n'ont pas de ☐ ni ☑).
class _Checkbox extends pw.StatelessWidget {
  _Checkbox({required this.checked});

  final bool checked;

  @override
  pw.Widget build(pw.Context context) => pw.SizedBox(
    width: 9,
    height: 9,
    child: pw.CustomPaint(
      painter: (canvas, size) {
        canvas
          ..setStrokeColor(_accent)
          ..setLineWidth(0.8)
          ..drawRect(0, 0, size.x, size.y)
          ..strokePath();
        if (checked) {
          canvas
            ..setLineWidth(1.2)
            ..moveTo(size.x * 0.2, size.y * 0.5)
            ..lineTo(size.x * 0.42, size.y * 0.25)
            ..lineTo(size.x * 0.82, size.y * 0.8)
            ..strokePath();
        }
      },
    ),
  );
}

/// Mot en gras simulé (rempli et contouré, contour fin de la couleur de
/// l'encre), peint entre q et Q : le mode de rendu ne déborde pas sur la
/// suite.
class _Bold extends pw.SingleChildWidget {
  _Bold({required this.stroke, required pw.Widget child}) : super(child: child);

  /// Épaisseur du contour, en points : proportionnelle à la taille.
  final double stroke;

  @override
  void paint(pw.Context context) {
    super.paint(context);
    context.canvas
      ..saveContext()
      ..setStrokeColor(_ink)
      ..setLineWidth(stroke);
    paintChild(context);
    context.canvas.restoreContext();
  }
}

/// Joint un fichier au PDF, sous une icône de trombone que les lecteurs
/// ouvrent d'un clic (annotation /FileAttachment).
class _Attachment extends pw.AnnotationBuilder {
  _Attachment(this.file, this.description);

  final NotePdfFile file;
  final String description;

  @override
  PdfAnnot build(pw.Context context, PdfRect? box) {
    final document = context.document;
    final data = PdfObject<PdfDictStream>(
      document,
      params: PdfDictStream(
        values: {
          '/Type': const PdfName('/EmbeddedFile'),
          '/Subtype': PdfName('/${file.mimeType}'),
          '/Params': PdfDict({'/Size': PdfNum(file.bytes.length)}),
        },
        data: file.bytes,
        // Son déjà compressé : écrit tel quel, ni compressé ni converti en
        // ASCII85 (un quart plus gros).
        compress: false,
      ),
    );
    final spec = PdfObject<PdfDict>(
      document,
      params: PdfDict({
        '/Type': const PdfName('/Filespec'),
        '/F': PdfString.fromString(file.name),
        '/UF': PdfString.fromString(file.name),
        '/Desc': PdfString.fromString(description),
        '/EF': PdfDict({'/F': data.ref(), '/UF': data.ref()}),
      }),
    );
    return PdfAnnot(
      context.page,
      _FileAttachmentAnnot(
        rect: context.localToGlobal(box!),
        spec: spec,
        content: description,
      ),
    );
  }
}

class _FileAttachmentAnnot extends PdfAnnotBase {
  _FileAttachmentAnnot({
    required super.rect,
    required this.spec,
    required String content,
  }) : super(subtype: '/FileAttachment', content: content, color: _accent);

  final PdfObject<PdfDict> spec;

  @override
  void build(PdfPage page, PdfObject object, PdfDict params) {
    super.build(page, object, params);
    params['/FS'] = spec.ref();
    params['/Name'] = const PdfName('/Paperclip');
  }
}
