import 'live_markdown.dart';

/// Ajout d'une image ou d'un enregistrement vocal à l'emplacement du curseur
/// (bug signalé par Bertrand le 22/12/2026 : ils arrivaient toujours en fin
/// de note).
///
/// L'objet est toujours seul sur sa ligne. Rien n'est coupé : quand le
/// curseur est dans un mot, l'objet va après ce mot, et le mot suivant passe
/// à la ligne d'après (précisé par Bertrand le 22/12/2026). De même, il va
/// après un lien, un passage en gras ou un autre objet ; après un bloc de
/// code ou un tableau, où il ne s'afficherait pas ; et avant la ligne quand
/// le curseur est dans la marque qui l'ouvre (`- `, `# `…). Aucun caractère
/// de la note n'est retiré.
abstract final class EmbedInsertion {
  /// Ajoute [line] (une ligne, saut de ligne compris) à [body] et rend le
  /// nouveau texte, avec la position du curseur : au début de la ligne qui
  /// suit l'objet.
  ///
  /// [offset] est la position du curseur, ou la fin de la sélection ; négatif
  /// (pas de curseur), l'objet va en fin de note.
  static ({String text, int cursor}) insert(
    String body,
    String line, {
    required int offset,
  }) {
    final at = offset < 0 || offset > body.length
        ? body.length
        : _safeOffset(body, offset);
    final before = body.substring(0, at);
    final after = body.substring(at);
    final start = before.isEmpty || before.endsWith('\n')
        ? before
        : '$before\n';
    return (
      // En fin de ligne, le saut de ligne déjà présent sert à l'objet.
      text:
          start + line + (after.startsWith('\n') ? after.substring(1) : after),
      cursor: start.length + line.length,
    );
  }

  /// Marques qui ouvrent une ligne : retrait, citation, puce, case, numéro,
  /// titre.
  static final _lineMarks = RegExp(
    r'[ \t]*(?:(?:>|(?:[-*+]|\d{1,9}[.)])[ \t]+(?:\[[ xX]\][ \t]+)?|#{1,6}[ \t]+)[ \t]*)*',
  );

  /// Position la plus proche de [offset] où couper [body] ne casse rien.
  static int _safeOffset(String body, int offset) {
    final runs = LiveMarkdown.parse(body).runs;
    var at = _afterConstruct(runs, offset);
    if (at == offset) {
      final lineStart = offset == 0
          ? 0
          : body.lastIndexOf('\n', offset - 1) + 1;
      final newline = body.indexOf('\n', lineStart);
      final line = body.substring(lineStart, newline < 0 ? null : newline);
      final marks = _lineMarks.matchAsPrefix(line)!.end;
      if (offset - lineStart <= marks) return lineStart;
    }
    // Un mot peut être collé à un élément Markdown, et l'inverse.
    for (var previous = -1; previous != at;) {
      previous = at;
      at = _afterConstruct(runs, _afterWord(body, at));
    }
    return at;
  }

  static final _space = RegExp(r'[ \t\n]');
  static final _restOfWord = RegExp(r'[^ \t\n]*');
  static final _spaces = RegExp(r'[ \t]*');

  /// Fin du mot qui contient [offset], ponctuation comprise, puis des espaces
  /// qui le suivent : le mot d'après commence ainsi sa ligne.
  static int _afterWord(String body, int offset) {
    if (offset == 0 || body[offset - 1] == '\n') return offset;
    final wordEnd = _space.hasMatch(body[offset - 1])
        ? offset
        : _restOfWord.matchAsPrefix(body, offset)!.end;
    return _spaces.matchAsPrefix(body, wordEnd)!.end;
  }

  /// Fin de l'élément Markdown qui contient [offset], ou [offset] s'il n'est
  /// à l'intérieur d'aucun.
  static int _afterConstruct(List<LiveRun> runs, int offset) {
    var i = runs.indexWhere((run) => run.end > offset);
    if (i < 0) return offset;
    final kind = _kind(runs[i]);
    if (kind == null) return offset;
    final atStart = runs[i].start == offset;
    if (kind == _Kind.embed) return atStart ? offset : runs[i].end;
    if (atStart && (i == 0 || _kind(runs[i - 1]) != kind)) return offset;
    while (i + 1 < runs.length && _kind(runs[i + 1]) == kind) {
      i++;
    }
    return runs[i].end;
  }

  static _Kind? _kind(LiveRun run) {
    final style = run.style;
    if (style.codeBlock) return _Kind.codeBlock;
    if (style.table) return _Kind.table;
    if (style.bold ||
        style.italic ||
        style.strike ||
        style.code ||
        style.link) {
      return _Kind.inline;
    }
    return switch (run.embed) {
      LiveImage() || LiveVoice() || LiveRule() => _Kind.embed,
      _ => null,
    };
  }
}

/// Éléments Markdown à ne pas couper.
enum _Kind { codeBlock, table, inline, embed }
