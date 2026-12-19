import 'dart:async';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../core/notes/note_voices.dart';
import '../core/pdf/image_pdf.dart';
import 'widgets/note_markdown.dart';

/// Largeur du texte dans le PDF, en pixels logiques : proche de celle de
/// l'éditeur sur grand écran (720), pour un rendu semblable à l'écran.
const notePdfContentWidth = 640.0;

/// Marge du PDF autour du texte, en points.
const notePdfMargin = 40.0;

/// Densité du rendu : 2 pixels par pixel logique, soit environ 180 points par
/// pouce sur A4, net à l'impression et léger.
const notePdfPixelRatio = 2.0;

/// Fond des pages.
const _paper = Color(0xFFFFFFFF);

/// Sources des images d'une note Markdown, dans l'ordre.
List<String> markdownImageSources(String text) => [
  for (final m in RegExp(
    r'!\[[^\]]*\]\(\s*(?:<([^>]*)>|([^)\s]*))',
  ).allMatches(text))
    m[1] ?? m[2]!,
];

/// La note telle qu'elle est lue (S03), sur papier : texte sombre sur fond
/// blanc, images, et une ligne à la place de chaque message vocal.
class NotePaper extends StatelessWidget {
  const NotePaper({
    super.key,
    required this.text,
    required this.imageFile,
    required this.voiceLabel,
    required this.missingImageLabel,
  });

  /// Corps Markdown de la note, sans en-tête YAML.
  final String text;

  /// Fichier local d'une image de la note, ou null.
  final File? Function(String src) imageFile;

  /// Texte qui remplace un message vocal (« Message vocal »).
  final String voiceLabel;

  /// Texte d'une image introuvable.
  final String missingImageLabel;

  @override
  Widget build(BuildContext context) {
    final parts = <Widget>[];
    var start = 0;
    void markdown(String chunk) {
      if (chunk.trim().isEmpty) return;
      parts.add(
        NoteMarkdown(text: chunk, paper: true, imageBuilder: _buildImage),
      );
    }

    for (final m in NoteVoices.link.allMatches(text)) {
      markdown(text.substring(start, m.start));
      parts.add(
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.mic_none, color: NoteMarkdown.paperText),
              const SizedBox(width: 8),
              Text(
                voiceLabel,
                style: NoteMarkdown.paperBody.copyWith(
                  fontStyle: FontStyle.italic,
                ),
              ),
            ],
          ),
        ),
      );
      start = m.end;
    }
    markdown(text.substring(start));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: parts,
    );
  }

  Widget _buildImage(Uri uri, String? alt) {
    final file = imageFile(uri.toString());
    final missing = Text(
      missingImageLabel,
      style: NoteMarkdown.paperBody.copyWith(fontStyle: FontStyle.italic),
    );
    if (file == null || !file.existsSync()) return missing;
    return Image.file(file, errorBuilder: (_, _, _) => missing);
  }
}

/// Rend [content] hors de l'écran, sur [notePdfContentWidth] pixels logiques
/// de large, et le met en pages A4 dans un PDF.
///
/// Les pages sont coupées entre deux lignes de texte (une bande blanche),
/// jamais au milieu d'une ligne. Les images de [images] sont chargées avant
/// le rendu : le rendu hors écran n'attend pas les images.
Future<Uint8List> renderPdf({
  required ui.FlutterView view,
  required Widget content,
  Iterable<ImageProvider> images = const [],
  String? title,
}) async {
  final loading = [for (final image in images) _LoadedImage(image)];
  try {
    await Future.wait(loading.map((l) => l.loaded));
    return await _render(view, content, title);
  } finally {
    for (final l in loading) {
      l.release();
    }
  }
}

Future<Uint8List> _render(
  ui.FlutterView view,
  Widget content,
  String? title,
) async {
  const scale = (a4Width - 2 * notePdfMargin) / notePdfContentWidth;
  const pageHeight = (a4Height - 2 * notePdfMargin) / scale;
  const ratio = notePdfPixelRatio;
  final widthPx = (notePdfContentWidth * ratio).round();

  final boundary = _Boundary();
  final renderView = RenderView(
    view: view,
    child: boundary,
    configuration: const ViewConfiguration(
      logicalConstraints: BoxConstraints(
        minWidth: notePdfContentWidth,
        maxWidth: notePdfContentWidth,
      ),
    ),
  );
  final pipeline = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();
  final focus = FocusManager();
  final build = BuildOwner(focusManager: focus);
  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.noScaling),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: ColoredBox(color: _paper, child: content),
      ),
    ),
  ).attachToRenderTree(build);
  try {
    // Deux passes : une image déjà en cache peut se signaler pendant la
    // première construction.
    for (var pass = 0; pass < 2; pass++) {
      build.buildScope(root);
      build.finalizeTree();
      pipeline.flushLayout();
      pipeline.flushCompositingBits();
      pipeline.flushPaint();
    }

    final total = boundary.size.height;
    final pages = <PdfImagePage>[];
    var top = 0.0;
    while (top < total - 0.5 || pages.isEmpty) {
      final height = (total - top).clamp(1.0, pageHeight);
      final image = await boundary.capture(
        Rect.fromLTWH(0, top, notePdfContentWidth, height),
        ratio,
      );
      final heightPx = image.height;
      final data = await image.toByteData();
      image.dispose();
      final rgba = data!.buffer.asUint8List();
      // Dernière page : tout ce qui reste ; sinon, coupe entre deux lignes,
      // dans le dernier quart de la page au plus haut.
      final rows = top + height >= total
          ? heightPx
          : findPageBreak(
              rgba,
              widthPx,
              heightPx,
              minRow: (heightPx * 0.75).round(),
              minGap: (2 * ratio).round(),
            );
      pages.add(
        PdfImagePage(
          width: widthPx,
          height: rows,
          rgb: rgbaToRgb(rgba, widthPx, rows),
          drawWidth: notePdfContentWidth * scale,
          drawHeight: rows / ratio * scale,
        ),
      );
      top += rows / ratio;
    }
    return buildImagePdf(pages, title: title, margin: notePdfMargin);
  } finally {
    root.update(RenderObjectToWidgetAdapter<RenderBox>(container: boundary));
    build.finalizeTree();
    focus.dispose();
    renderView.child = null;
    pipeline.rootNode = null;
    pipeline.dispose();
    boundary.dispose();
    renderView.dispose();
  }
}

/// Limite de dessin dont on capture une partie (une page) à la fois.
class _Boundary extends RenderRepaintBoundary {
  Future<ui.Image> capture(Rect bounds, double pixelRatio) =>
      (layer! as OffsetLayer).toImage(bounds, pixelRatio: pixelRatio);
}

/// Garde une image chargée, et dans le cache, jusqu'à [release].
class _LoadedImage {
  _LoadedImage(ImageProvider provider)
    : _stream = provider.resolve(ImageConfiguration.empty) {
    _listener = ImageStreamListener(
      (_, _) => _done(),
      onError: (_, _) => _done(),
    );
    _stream.addListener(_listener);
  }

  final ImageStream _stream;
  late final ImageStreamListener _listener;
  final _completer = Completer<void>();

  Future<void> get loaded => _completer.future;

  void _done() {
    if (!_completer.isCompleted) _completer.complete();
  }

  void release() => _stream.removeListener(_listener);
}
