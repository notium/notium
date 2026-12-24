import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/notes/live_markdown.dart';

/// Construit l'objet affiché à la place d'une image ou d'un enregistrement
/// vocal de la note.
typedef LiveEmbedBuilder = Widget Function(
  BuildContext context,
  LiveEmbed embed,
);

/// Texte de l'éditeur de note, rendu en Markdown pendant la saisie, façon
/// Typora (demande de Bertrand du 19/12/2026) : il n'y a plus de mode
/// lecture séparé.
///
/// Le champ garde le Markdown source, caractère pour caractère ; seul son
/// affichage change. Les marques (`**`, `# `, `](adresse)`…) sont masquées,
/// sauf sur les lignes où se trouve le curseur ou la sélection, où elles
/// apparaissent estompées pour être modifiées. Images, enregistrements
/// vocaux et filets s'affichent à la place de leur ligne Markdown dans les
/// mêmes conditions.
class LiveMarkdownController extends TextEditingController {
  LiveMarkdownController({super.text, this.embedBuilder});

  /// Image et lecteur des enregistrements ; sans lui, leur Markdown reste
  /// visible.
  LiveEmbedBuilder? embedBuilder;

  /// Taille des caractères masqués : presque rien, mais pas zéro, pour que
  /// le moteur de texte garde leur position.
  static const hiddenFontSize = 0.01;

  /// Agrandissement des titres, du niveau 1 au niveau 6.
  static const headingScales = [1.6, 1.4, 1.25, 1.1, 1.0, 1.0];

  /// Couleur des marques montrées sur la ligne du curseur.
  static const syntaxColor = Color(0x8AFFFFFF);

  /// Vrai tant qu'un bouton d'un lecteur d'enregistrement est appuyé : le
  /// curseur ne bouge pas. Sur PC, le champ le place dès que l'appui dure ;
  /// le Markdown remplaçait alors le lecteur sous le bouton (bug du
  /// 24/12/2026).
  bool embedPressed = false;

  LiveDocument? _document;

  /// Note analysée, gardée tant que le texte ne change pas (le curseur seul
  /// qui bouge ne relance pas l'analyse).
  LiveDocument get document {
    final cached = _document;
    if (cached != null && identical(cached.text, text)) return cached;
    return _document = LiveMarkdown.parse(text);
  }

  /// Lignes dont le Markdown est montré tel quel : celles de la sélection,
  /// quand le champ a le focus.
  Set<int> activeLines({required bool focused}) {
    if (!focused || !selection.isValid) return const {};
    return document.linesBetween(selection.start, selection.end);
  }

  /// Un tap sur une image ou un lecteur d'enregistrement place le curseur
  /// en fin de sa ligne, quel que soit l'endroit touché (demande de
  /// Bertrand du 19/12/2026). Seulement quand le curseur arrive sur la ligne
  /// depuis une autre : une fois son Markdown montré, il s'y déplace
  /// librement.
  @override
  set value(TextEditingValue newValue) {
    if (embedPressed && newValue.text == text) return;
    super.value = _snapToEmbedLineEnd(value, newValue);
  }

  TextEditingValue _snapToEmbedLineEnd(
    TextEditingValue old,
    TextEditingValue next,
  ) {
    final selection = next.selection;
    if (next.text != old.text ||
        !selection.isValid ||
        !selection.isCollapsed ||
        !next.composing.isCollapsed) {
      return next;
    }
    final doc = document;
    final lines = doc.linesBetween(selection.baseOffset, selection.baseOffset);
    if (lines.length != 1) return next;
    final line = doc.lines[lines.single];
    if (selection.baseOffset == line.end) return next;
    final wasOnLine =
        old.selection.isValid &&
        doc
            .linesBetween(old.selection.start, old.selection.end)
            .contains(line.index);
    if (wasOnLine) return next;
    final hasEmbed = doc.runs.any(
      (r) =>
          r.line == line.index &&
          (r.embed is LiveImage || r.embed is LiveVoice),
    );
    if (!hasEmbed) return next;
    return next.copyWith(selection: TextSelection.collapsed(offset: line.end));
  }

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final base = style ?? const TextStyle();
    final doc = document;
    // Le champ a le focus quand le texte en cours de composition est
    // souligné (EditableText le demande alors).
    final active = activeLines(focused: withComposing);
    final composing = withComposing && value.isComposingRangeValid
        ? value.composing
        : TextRange.empty;
    final children = <InlineSpan>[];
    for (final run in doc.runs) {
      final shown = active.contains(run.line);
      final runStyle = _style(base, run.style);
      if (!shown && run.embed != null && _canEmbed(run.embed!)) {
        children.add(_embed(context, run, base));
        continue;
      }
      final TextStyle textStyle;
      String content = text.substring(run.start, run.end);
      if (run.syntax || (run.embed != null && shown)) {
        textStyle = shown
            ? runStyle.copyWith(
                color: syntaxColor,
                decoration: TextDecoration.none,
                backgroundColor: run.style.code || run.style.codeBlock
                    ? runStyle.backgroundColor
                    : null,
              )
            : _hidden(runStyle);
      } else {
        textStyle = runStyle;
        if (!shown && run.display != null) content = run.display!;
      }
      _addText(children, content, run.start, textStyle, composing);
    }
    return TextSpan(style: base, children: children);
  }

  /// Morceau de texte, souligné dans sa partie en cours de composition
  /// (clavier Android), comme le fait le champ par défaut.
  void _addText(
    List<InlineSpan> children,
    String content,
    int start,
    TextStyle style,
    TextRange composing,
  ) {
    final end = start + content.length;
    if (composing.isCollapsed ||
        composing.end <= start ||
        composing.start >= end) {
      children.add(TextSpan(text: content, style: style));
      return;
    }
    final from = (composing.start - start).clamp(0, content.length);
    final to = (composing.end - start).clamp(0, content.length);
    if (from > 0) {
      children.add(TextSpan(text: content.substring(0, from), style: style));
    }
    children.add(
      TextSpan(
        text: content.substring(from, to),
        style: style.copyWith(decoration: TextDecoration.underline),
      ),
    );
    if (to < content.length) {
      children.add(TextSpan(text: content.substring(to), style: style));
    }
  }

  /// Objet inséré : il prend la place du premier caractère de son Markdown,
  /// les suivants sont masqués. Le texte garde ainsi sa longueur.
  InlineSpan _embed(BuildContext context, LiveRun run, TextStyle base) {
    final source = text.substring(run.start, run.end);
    final embed = run.embed!;
    final Widget child = switch (embed) {
      LiveRule() => const _Rule(),
      LiveCheckbox(:final done) => TaskCheckbox(done: done, style: base),
      LiveQuoteBar() => _QuoteBar(style: base),
      LiveNumber(:final label) => Text(label, style: _style(base, run.style)),
      LiveImage() || LiveVoice() => embedBuilder!(context, embed),
    };
    return TextSpan(
      children: [
        WidgetSpan(
          // Un numéro reste sur la ligne de base du texte qui le suit.
          alignment: embed is LiveNumber
              ? PlaceholderAlignment.baseline
              : PlaceholderAlignment.middle,
          baseline: TextBaseline.alphabetic,
          child: KeyedSubtree(
            key: ValueKey('live-embed-${run.start}'),
            child: child,
          ),
        ),
        if (source.length > 1)
          TextSpan(text: source.substring(1), style: _hidden(base)),
      ],
    );
  }

  /// Les images et enregistrements demandent [embedBuilder] ; le reste est
  /// dessiné ici.
  bool _canEmbed(LiveEmbed embed) => switch (embed) {
    LiveImage() || LiveVoice() => embedBuilder != null,
    _ => true,
  };

  static TextStyle _hidden(TextStyle style) => style.copyWith(
    fontSize: hiddenFontSize,
    color: const Color(0x00000000),
    backgroundColor: const Color(0x00000000),
    decoration: TextDecoration.none,
    letterSpacing: 0,
    wordSpacing: 0,
  );

  static TextStyle _style(TextStyle base, LiveStyle style) {
    var result = base;
    final size = base.fontSize ?? 16;
    if (style.heading > 0) {
      result = result.copyWith(
        fontSize: size * headingScales[style.heading - 1],
        fontWeight: FontWeight.bold,
        height: 1.3,
      );
    }
    if (style.bold) result = result.copyWith(fontWeight: FontWeight.bold);
    if (style.italic) result = result.copyWith(fontStyle: FontStyle.italic);
    if (style.quote) {
      result = result.copyWith(color: Colors.white70);
    }
    final decorations = [
      if (style.strike) TextDecoration.lineThrough,
      if (style.link) TextDecoration.underline,
    ];
    if (decorations.isNotEmpty) {
      result = result.copyWith(decoration: TextDecoration.combine(decorations));
    }
    if (style.code || style.codeBlock) {
      result = result.copyWith(
        fontFamily: NotiumFonts.code,
        backgroundColor: NotiumColors.selection,
        fontSize: size * 0.9,
      );
    }
    if (style.table) {
      result = result.copyWith(fontFamily: NotiumFonts.code);
    }
    return result;
  }
}

/// Case d'une tâche, à la taille du texte. Montrée aussi dans l'aperçu des
/// cartes de la liste des notes.
class TaskCheckbox extends StatelessWidget {
  const TaskCheckbox({super.key, required this.done, required this.style});

  final bool done;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final size = (style.fontSize ?? 16) * 1.2;
    return Icon(
      done ? Icons.check_box_outlined : Icons.check_box_outline_blank,
      size: size,
      color: done ? Colors.white54 : style.color,
    );
  }
}

/// Barre verticale d'une citation, à la hauteur de la ligne.
class _QuoteBar extends StatelessWidget {
  const _QuoteBar({required this.style});

  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: (style.fontSize ?? 16) * 1.4,
      color: NotiumColors.accent,
    );
  }
}

/// Filet horizontal, sur toute la largeur du texte.
class _Rule extends StatelessWidget {
  const _Rule();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(
      width: double.infinity,
      height: 24,
      child: Center(
        child: Divider(height: 1, thickness: 1, color: Colors.white38),
      ),
    );
  }
}
