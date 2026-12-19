/// Saisie des listes à puces et numérotées dans l'éditeur de note (demandes
/// de Bertrand du 19/12/2026) :
///
/// - un retour à la ligne dans un élément de liste ouvre l'élément suivant,
///   avec la même indentation (« 1. » pour une liste numérotée, dont
///   l'affichage calcule le vrai numéro ; case vide pour une tâche) ;
/// - un retour à la ligne dans un élément vide termine la liste : la puce est
///   retirée et la ligne redevient du texte ;
/// - Tab indente les éléments de liste sélectionnés, Maj+Tab les désindente.
///
/// Logique pure, sur le texte et la sélection, pour être testée isolément.
abstract final class ListEditing {
  /// Espaces ajoutés ou retirés par Tab et Maj+Tab.
  static const indentWidth = 4;

  /// Élément de liste : indentation (1), puce ou numéro et son espace (2),
  /// numéro (3) et son séparateur (4).
  static final _item = RegExp(
    r'^( *)([-*+] \[[ xX]\] |[-*+] |(\d{1,9})([.)]) )',
  );

  /// Texte et curseur après l'insertion d'un saut de ligne juste avant
  /// [cursor] dans [text], ou null si la ligne précédente n'est pas un
  /// élément de liste.
  static ({String text, int cursor})? afterNewline(String text, int cursor) {
    if (cursor < 1 || cursor > text.length || text[cursor - 1] != '\n') {
      return null;
    }
    final newline = cursor - 1;
    final start = text.lastIndexOf('\n', newline - 1) + 1;
    final line = text.substring(start, newline);
    final m = _item.firstMatch(line);
    if (m == null) return null;
    if (line.substring(m.end).trim().isEmpty && !_hasTextAfter(text, cursor)) {
      // Élément vide : la liste s'arrête, la ligne redevient du texte.
      final result = text.replaceRange(start, cursor, '');
      return (text: result, cursor: start);
    }
    final indent = m[1]!;
    final String marker;
    if (m[4] case final separator?) {
      // Toujours « 1. » dans le texte : le vrai numéro est calculé à
      // l'affichage, et reste juste quand on insère un élément au milieu
      // (demande de Bertrand du 19/12/2026).
      marker = '1$separator ';
    } else if (m[2]!.contains('[')) {
      marker = '${m[2]![0]} [ ] ';
    } else {
      marker = m[2]!;
    }
    final insert = '$indent$marker';
    return (
      text: text.replaceRange(cursor, cursor, insert),
      cursor: cursor + insert.length,
    );
  }

  /// Le saut de ligne a coupé un élément : du texte le suit sur la ligne.
  static bool _hasTextAfter(String text, int cursor) {
    final end = text.indexOf('\n', cursor);
    return text.substring(cursor, end < 0 ? text.length : end).isNotEmpty;
  }

  /// Indente ([outdent] faux) ou désindente les éléments de liste des lignes
  /// de la sélection [start]–[end]. Rend null si aucune de ces lignes n'est
  /// un élément de liste : Tab n'a alors pas d'effet.
  static ({String text, int start, int end})? indent(
    String text,
    int start,
    int end, {
    bool outdent = false,
  }) {
    if (start < 0 || end < 0) return null;
    if (start > end) (start, end) = (end, start);
    final lines = text.split('\n');
    final out = <String>[];
    var anyItem = false;
    var lineStart = 0;
    // Décalage cumulé des lignes précédentes, et positions recalculées.
    var shift = 0;
    var newStart = start;
    var newEnd = end;
    for (final line in lines) {
      final lineEnd = lineStart + line.length;
      final selected = lineEnd >= start && lineStart <= end;
      var delta = 0;
      var result = line;
      if (selected && _item.hasMatch(line)) {
        anyItem = true;
        if (outdent) {
          final spaces = line.length - line.trimLeft().length;
          delta = -(spaces < indentWidth ? spaces : indentWidth);
          result = line.substring(-delta);
        } else {
          delta = indentWidth;
          result = '${' ' * indentWidth}$line';
        }
      }
      int map(int at) {
        final moved = at + delta;
        return shift + (moved < lineStart ? lineStart : moved);
      }

      if (start >= lineStart && start <= lineEnd) newStart = map(start);
      if (end >= lineStart && end <= lineEnd) newEnd = map(end);
      out.add(result);
      shift += delta;
      lineStart = lineEnd + 1;
    }
    if (!anyItem) return null;
    return (text: out.join('\n'), start: newStart, end: newEnd);
  }
}
