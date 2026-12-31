import 'note_images.dart';
import 'note_voices.dart';

/// Analyse du Markdown d'une note pour le rendu en direct de l'éditeur
/// (façon Typora, demande de Bertrand du 19/12/2026).
///
/// Le texte est découpé en morceaux contigus ([LiveRun]) qui le couvrent
/// entièrement, sans rien retirer ni ajouter : l'éditeur reste un champ de
/// texte, le curseur, la sélection, le copier-coller et l'annulation
/// travaillent sur le Markdown source. Chaque morceau dit comment s'afficher :
/// son style (titre, gras, code…), s'il est une marque de syntaxe (`**`,
/// `# `, `](adresse)`…) à masquer hors de la ligne du curseur, un texte de
/// même longueur à montrer à sa place (puce `•`), ou un objet inséré (image,
/// enregistrement vocal, filet, case de tâche, barre de citation).
///
/// Logique pure, sans Flutter, pour être testée isolément.
abstract final class LiveMarkdown {
  /// Découpe [text] en morceaux, ligne par ligne.
  static LiveDocument parse(String text) {
    final runs = <LiveRun>[];
    final lines = <LiveLine>[];
    _Fence? fence;
    final numbering = ListNumbering();
    var start = 0;
    var index = 0;
    while (start <= text.length) {
      final newline = text.indexOf('\n', start);
      final end = newline < 0 ? text.length : newline;
      final line = text.substring(start, end);
      final out = _LineBuilder(runs, start, index);
      fence = _parseLine(out, line, fence, numbering);
      if (newline >= 0) {
        // Le saut de ligne prend le style de sa ligne : la hauteur d'une
        // ligne masquée (clôture de bloc de code) tombe alors à presque rien.
        out.add(1, out.lineStyle, syntax: out.lineHidden);
      }
      lines.add(LiveLine(start, end, index));
      if (newline < 0) break;
      start = newline + 1;
      index++;
    }
    return LiveDocument(
      text,
      List.unmodifiable(runs),
      List.unmodifiable(lines),
    );
  }

  static final _fenceOpen = RegExp(r'^ {0,3}(`{3,}|~{3,})');
  static final _fenceClose = RegExp(r'^(.*\S.*?)(`{3,}|~{3,}) *$');
  static final _rule = RegExp(r'^ {0,3}([-*_])(?: *\1){2,} *$');
  static final _heading = RegExp(r'^ {0,3}(#{1,6})(?: +|$)');
  static final _quote = RegExp(r'^ {0,3}> ?');
  static final _task = RegExp(r'^( *)([-*+]) \[([ xX])\]( +|$)');
  static final _bullet = RegExp(r'^( *)([-*+])( +)');
  static final _ordered = RegExp(r'^( *)(\d{1,9}[.)])( +)');
  static final _table = RegExp(r'^ {0,3}\|.*\| *$');

  static _Fence? _parseLine(
    _LineBuilder out,
    String line,
    _Fence? fence,
    ListNumbering numbering,
  ) {
    if (fence != null) {
      final close = _fenceOpen.firstMatch(line);
      if (close != null &&
          close[1]![0] == fence.char &&
          close[1]!.length >= fence.length &&
          line.substring(close.end).trim().isEmpty) {
        out.hideLine(line.length, LiveStyle.block);
        return null;
      }
      // Texte puis clôture sur la même ligne (« fin du code``` ») : le
      // texte reste visible, seule la clôture est masquée (bug signalé par
      // Bertrand le 19/12/2026).
      final trailing = _fenceClose.firstMatch(line);
      if (trailing != null &&
          trailing[2]![0] == fence.char &&
          trailing[2]!.length >= fence.length) {
        out.lineStyle = LiveStyle.block;
        out.add(trailing[1]!.length, LiveStyle.block);
        out.add(
          line.length - trailing[1]!.length,
          LiveStyle.block,
          syntax: true,
        );
        return null;
      }
      out.lineStyle = LiveStyle.block;
      out.add(line.length, LiveStyle.block);
      return fence;
    }
    final open = _fenceOpen.firstMatch(line);
    if (open != null &&
        !(open[1]![0] == '`' && line.substring(open.end).contains('`'))) {
      final rest = line.substring(open.end);
      if (rest.trim().isEmpty) {
        out.hideLine(line.length, LiveStyle.block);
      } else {
        // Texte après l'ouverture (« ```du code ») : visible, en code ; seule
        // la marque est masquée (bug signalé par Bertrand le 19/12/2026 : la
        // ligne entière disparaissait).
        out.lineStyle = LiveStyle.block;
        out.add(open.end, LiveStyle.block, syntax: true);
        out.add(rest.length, LiveStyle.block);
      }
      numbering.clear();
      return _Fence(open[1]![0], open[1]!.length);
    }
    if (line.trim().isNotEmpty && !line.startsWith('  ')) {
      // Une ligne qui n'est pas en retrait coupe les listes en cours ; un
      // élément de liste les reprend plus bas.
      if (!_task.hasMatch(line) &&
          !_bullet.hasMatch(line) &&
          !_ordered.hasMatch(line)) {
        numbering.clear();
      }
    }
    if (_rule.hasMatch(line)) {
      out.add(line.length, LiveStyle.plain, embed: const LiveRule());
      return null;
    }
    if (_table.hasMatch(line)) {
      out.lineStyle = LiveStyle.tableRow;
      out.add(line.length, LiveStyle.tableRow);
      return null;
    }
    if (_heading.firstMatch(line) case final m?) {
      final style = LiveStyle(heading: m[1]!.length);
      out.lineStyle = style;
      out.add(m.end, style, syntax: true);
      _inline(out, line.substring(m.end), style);
      return null;
    }
    var rest = line;
    var style = LiveStyle.plain;
    // Citations, éventuellement imbriquées : le `>` devient une barre.
    for (
      var m = _quote.firstMatch(rest);
      m != null;
      m = _quote.firstMatch(rest)
    ) {
      style = style.copyWith(quote: true);
      final marker = m[0]!;
      final bar = marker.indexOf('>');
      out.add(bar, style, syntax: true);
      out.add(1, style, embed: const LiveQuoteBar());
      out.add(marker.length - bar - 1, style);
      rest = rest.substring(marker.length);
    }
    out.lineStyle = style;
    if (_task.firstMatch(rest) case final m?) {
      final indent = m[1]!.length;
      final done = m[3] != ' ';
      numbering.endFrom(indent);
      out.add(indent, style);
      out.add(2, style, syntax: true); // « - »
      out.add(1, style, embed: LiveCheckbox(done)); // « [ »
      out.add(2, style, syntax: true); // « x] »
      out.add(m[4]!.length, style);
      _inline(out, rest.substring(m.end), style);
      return null;
    }
    if (_bullet.firstMatch(rest) case final m?) {
      numbering.endFrom(m[1]!.length);
      out.add(m[1]!.length, style);
      out.add(1, style, display: '•');
      out.add(m[3]!.length, style);
      _inline(out, rest.substring(m.end), style);
      return null;
    }
    if (_ordered.firstMatch(rest) case final m?) {
      // Numéro calculé à l'affichage, comme en Markdown : le premier élément
      // donne le départ, les suivants comptent à partir de lui, quel que
      // soit le chiffre saisi (demande de Bertrand du 19/12/2026).
      final indent = m[1]!.length;
      final marker = m[2]!;
      final separator = marker[marker.length - 1];
      final number = numbering.next(
        indent,
        separator,
        int.parse(marker.substring(0, marker.length - 1)),
      );
      final label = '$number$separator';
      out.add(indent, style);
      if (label.length == marker.length) {
        out.add(marker.length, style, display: label);
      } else {
        out.add(marker.length, style, embed: LiveNumber(label));
      }
      out.add(m[3]!.length, style);
      _inline(out, rest.substring(m.end), style);
      return null;
    }
    _inline(out, rest, style);
    return null;
  }

  // Éléments en ligne, par ordre de priorité à position égale.
  static final _escape = RegExp(r'\\([!-/:-@\[-`{-~])');
  static final _code = RegExp(r'(`+)(?!`)(.+?)(?<!`)\1(?!`)');
  static final _image = RegExp(
    r'!\[([^\]]*)\]\(\s*' + NoteImages.target + r'(?:\s+"[^"]*")?\s*\)',
  );
  static final _link = RegExp(r'\[([^\]]+)\]\(([^)]*)\)');
  static final _autolink = RegExp(r'<((?:https?|mailto):[^>\s]+)>');
  static final _url = RegExp(r'https?://[^\s<>()]+[^\s<>().,;:!?"]');
  static final _boldItalic = RegExp(r'\*\*\*(?=\S)(.+?)(?<=\S)\*\*\*');
  static final _bold = RegExp(
    r'\*\*(?=\S)(.+?)(?<=\S)\*\*|(?<!\w)__(?=\S)(.+?)(?<=\S)__(?!\w)',
  );
  static final _strike = RegExp(r'~~(?=\S)(.+?)(?<=\S)~~');
  static final _italic = RegExp(
    r'\*(?=[^\s*])(.+?)(?<=[^\s*])\*(?!\*)|(?<!\w)_(?=[^\s_])(.+?)(?<=[^\s_])_(?!\w)',
  );

  static final _patterns = [
    _escape,
    _code,
    NoteVoices.link,
    _image,
    _link,
    _autolink,
    _url,
    _boldItalic,
    _bold,
    _strike,
    _italic,
  ];

  static void _inline(_LineBuilder out, String text, LiveStyle style) {
    var pos = 0;
    final next = List<RegExpMatch?>.filled(_patterns.length, null);
    final searched = List<bool>.filled(_patterns.length, false);
    while (pos < text.length) {
      RegExpMatch? best;
      var bestIndex = -1;
      for (var i = 0; i < _patterns.length; i++) {
        var m = next[i];
        // Recherche refaite seulement si la précédente est dépassée.
        if (!searched[i] || (m != null && m.start < pos)) {
          m = next[i] = _firstFrom(_patterns[i], text, pos);
          searched[i] = true;
        }
        if (m != null && (best == null || m.start < best.start)) {
          best = m;
          bestIndex = i;
        }
      }
      if (best == null) break;
      out.add(best.start - pos, style);
      _token(out, best, _patterns[bestIndex], style);
      pos = best.end;
    }
    out.add(text.length - pos, style);
  }

  static RegExpMatch? _firstFrom(RegExp pattern, String text, int pos) {
    for (final m in pattern.allMatches(text, pos)) {
      return m;
    }
    return null;
  }

  static void _token(
    _LineBuilder out,
    RegExpMatch m,
    RegExp pattern,
    LiveStyle style,
  ) {
    final source = m[0]!;
    if (identical(pattern, _escape)) {
      out.add(1, style, syntax: true);
      out.add(1, style);
    } else if (identical(pattern, _code)) {
      final fence = m[1]!.length;
      final code = style.copyWith(code: true);
      out.add(fence, code, syntax: true);
      out.add(source.length - 2 * fence, code);
      out.add(fence, code, syntax: true);
    } else if (identical(pattern, NoteVoices.link)) {
      out.add(source.length, style, embed: LiveVoice(m[1]!));
    } else if (identical(pattern, _image)) {
      out.add(source.length, style, embed: LiveImage(m[2] ?? m[3]!, m[1]!));
    } else if (identical(pattern, _link)) {
      final label = m[1]!;
      final link = style.copyWith(link: true);
      out.add(1, link, syntax: true);
      _inline(out, label, link);
      out.add(source.length - 1 - label.length, link, syntax: true);
    } else if (identical(pattern, _autolink)) {
      final link = style.copyWith(link: true);
      out.add(1, link, syntax: true);
      out.add(source.length - 2, link);
      out.add(1, link, syntax: true);
    } else if (identical(pattern, _url)) {
      out.add(source.length, style.copyWith(link: true));
    } else {
      final (marker, inner) = switch (pattern) {
        _ when identical(pattern, _boldItalic) => (
          3,
          style.copyWith(bold: true, italic: true),
        ),
        _ when identical(pattern, _bold) => (2, style.copyWith(bold: true)),
        _ when identical(pattern, _strike) => (2, style.copyWith(strike: true)),
        _ => (1, style.copyWith(italic: true)),
      };
      out.add(marker, inner, syntax: true);
      _inline(out, source.substring(marker, source.length - marker), inner);
      out.add(marker, inner, syntax: true);
    }
  }
}

/// Note découpée : ses morceaux, dans l'ordre, et ses lignes.
class LiveDocument {
  const LiveDocument(this.text, this.runs, this.lines);

  final String text;
  final List<LiveRun> runs;
  final List<LiveLine> lines;

  /// Numéros des lignes touchées par la sélection [start]–[end] : leur
  /// Markdown est montré tel quel, comme dans Typora.
  Set<int> linesBetween(int start, int end) {
    if (start < 0 || end < 0) return const {};
    final (from, to) = start <= end ? (start, end) : (end, start);
    return {
      for (final line in lines)
        if (line.end >= from && line.start <= to) line.index,
    };
  }
}

/// Ligne de la note : [start] inclus, [end] exclu, sans le saut de ligne.
class LiveLine {
  const LiveLine(this.start, this.end, this.index);

  final int start;
  final int end;
  final int index;
}

/// Morceau de texte, de [start] inclus à [end] exclu, sur la ligne [line].
class LiveRun {
  const LiveRun({
    required this.start,
    required this.end,
    required this.line,
    required this.style,
    this.syntax = false,
    this.display,
    this.embed,
  });

  final int start;
  final int end;
  final int line;
  final LiveStyle style;

  /// Marque de syntaxe : masquée hors de la ligne du curseur, estompée sur
  /// elle.
  final bool syntax;

  /// Texte de même longueur montré hors de la ligne du curseur (puce).
  final String? display;

  /// Objet montré à la place du morceau hors de la ligne du curseur.
  final LiveEmbed? embed;

  int get length => end - start;

  @override
  String toString() =>
      'LiveRun($start-$end, $style${syntax ? ', syntax' : ''}'
      '${display == null ? '' : ', display: $display'}'
      '${embed == null ? '' : ', $embed'})';
}

/// Style d'un morceau.
class LiveStyle {
  const LiveStyle({
    this.heading = 0,
    this.bold = false,
    this.italic = false,
    this.strike = false,
    this.code = false,
    this.link = false,
    this.quote = false,
    this.codeBlock = false,
    this.table = false,
  });

  static const plain = LiveStyle();
  static const block = LiveStyle(codeBlock: true);
  static const tableRow = LiveStyle(table: true);

  /// Niveau de titre, de 1 à 6 ; 0 hors titre.
  final int heading;
  final bool bold;
  final bool italic;
  final bool strike;
  final bool code;
  final bool link;
  final bool quote;
  final bool codeBlock;
  final bool table;

  LiveStyle copyWith({
    bool? bold,
    bool? italic,
    bool? strike,
    bool? code,
    bool? link,
    bool? quote,
  }) => LiveStyle(
    heading: heading,
    bold: bold ?? this.bold,
    italic: italic ?? this.italic,
    strike: strike ?? this.strike,
    code: code ?? this.code,
    link: link ?? this.link,
    quote: quote ?? this.quote,
    codeBlock: codeBlock,
    table: table,
  );

  @override
  bool operator ==(Object other) =>
      other is LiveStyle &&
      other.heading == heading &&
      other.bold == bold &&
      other.italic == italic &&
      other.strike == strike &&
      other.code == code &&
      other.link == link &&
      other.quote == quote &&
      other.codeBlock == codeBlock &&
      other.table == table;

  @override
  int get hashCode => Object.hash(
    heading,
    bold,
    italic,
    strike,
    code,
    link,
    quote,
    codeBlock,
    table,
  );

  @override
  String toString() => [
    if (heading > 0) 'h$heading',
    if (bold) 'bold',
    if (italic) 'italic',
    if (strike) 'strike',
    if (code) 'code',
    if (link) 'link',
    if (quote) 'quote',
    if (codeBlock) 'codeBlock',
    if (table) 'table',
  ].join('+').ifEmpty('plain');
}

extension on String {
  String ifEmpty(String other) => isEmpty ? other : this;
}

/// Objet inséré dans la note.
sealed class LiveEmbed {
  const LiveEmbed();
}

/// Image `![alt](source)`.
class LiveImage extends LiveEmbed {
  const LiveImage(this.source, this.alt);

  final String source;
  final String alt;

  @override
  bool operator ==(Object other) =>
      other is LiveImage && other.source == source && other.alt == alt;

  @override
  int get hashCode => Object.hash(source, alt);

  @override
  String toString() => 'LiveImage($source)';
}

/// Enregistrement vocal `{{Voice}}(source)`.
class LiveVoice extends LiveEmbed {
  const LiveVoice(this.source);

  final String source;

  @override
  bool operator ==(Object other) =>
      other is LiveVoice && other.source == source;

  @override
  int get hashCode => source.hashCode;

  @override
  String toString() => 'LiveVoice($source)';
}

/// Case d'une tâche (`- [ ]`, `- [x]`), à la place du `[`.
class LiveCheckbox extends LiveEmbed {
  const LiveCheckbox(this.done);

  final bool done;

  @override
  bool operator ==(Object other) => other is LiveCheckbox && other.done == done;

  @override
  int get hashCode => done.hashCode;

  @override
  String toString() => 'LiveCheckbox(${done ? 'x' : ' '})';
}

/// Barre d'une citation, à la place du `>`.
class LiveQuoteBar extends LiveEmbed {
  const LiveQuoteBar();

  @override
  bool operator ==(Object other) => other is LiveQuoteBar;

  @override
  int get hashCode => 1;

  @override
  String toString() => 'LiveQuoteBar';
}

/// Filet horizontal (`---`).
class LiveRule extends LiveEmbed {
  const LiveRule();

  @override
  bool operator ==(Object other) => other is LiveRule;

  @override
  int get hashCode => 0;

  @override
  String toString() => 'LiveRule';
}

/// Numéro d'un élément de liste numérotée dont le texte n'a pas la même
/// longueur que le numéro saisi (« 1. » affiché « 10. »).
class LiveNumber extends LiveEmbed {
  const LiveNumber(this.label);

  final String label;

  @override
  bool operator ==(Object other) => other is LiveNumber && other.label == label;

  @override
  int get hashCode => label.hashCode;

  @override
  String toString() => 'LiveNumber($label)';
}

/// Compteurs des listes numérotées en cours, par retrait. Partagés avec
/// l'aperçu des cartes (note_preview.dart), pour que les numéros y soient les
/// mêmes que dans l'éditeur.
class ListNumbering {
  final _counters = <int, ({String separator, int next})>{};

  /// Numéro de l'élément au retrait [indent] : la suite de la liste en
  /// cours, ou [start] pour une nouvelle liste. Les listes plus en retrait
  /// sont terminées.
  int next(int indent, String separator, int start) {
    _counters.removeWhere((key, _) => key > indent);
    final current = _counters[indent];
    final number = current != null && current.separator == separator
        ? current.next
        : start;
    _counters[indent] = (separator: separator, next: number + 1);
    return number;
  }

  /// Une puce au retrait [indent] termine les listes numérotées de ce
  /// retrait et au-delà.
  void endFrom(int indent) => _counters.removeWhere((key, _) => key >= indent);

  void clear() => _counters.clear();
}

class _Fence {
  const _Fence(this.char, this.length);

  final String char;
  final int length;
}

/// Ajoute les morceaux d'une ligne, les uns à la suite des autres.
class _LineBuilder {
  _LineBuilder(this.runs, this.offset, this.line);

  final List<LiveRun> runs;
  int offset;
  final int line;

  /// Style du saut de ligne qui termine la ligne.
  LiveStyle lineStyle = LiveStyle.plain;

  /// La ligne entière est une marque (clôture de bloc de code).
  bool lineHidden = false;

  /// Toute la ligne, de [length] caractères, est une marque.
  void hideLine(int length, LiveStyle style) {
    lineStyle = style;
    lineHidden = true;
    add(length, style, syntax: true);
  }

  void add(
    int length,
    LiveStyle style, {
    bool syntax = false,
    String? display,
    LiveEmbed? embed,
  }) {
    if (length <= 0) return;
    final start = offset;
    offset += length;
    // Morceaux voisins de même nature fusionnés.
    if (display == null &&
        embed == null &&
        runs.isNotEmpty &&
        runs.last.line == line &&
        runs.last.end == start &&
        runs.last.style == style &&
        runs.last.syntax == syntax &&
        runs.last.display == null &&
        runs.last.embed == null) {
      final last = runs.removeLast();
      runs.add(
        LiveRun(
          start: last.start,
          end: offset,
          line: line,
          style: style,
          syntax: syntax,
        ),
      );
      return;
    }
    runs.add(
      LiveRun(
        start: start,
        end: offset,
        line: line,
        style: style,
        syntax: syntax,
        display: display,
        embed: embed,
      ),
    );
  }
}
