import 'front_matter.dart';

/// Une tâche d'une liste (S04) : une ligne `- [ ] texte` ou `- [x] texte`.
class ChecklistTask {
  ChecklistTask({this.checked = false, this.text = ''})
    : _indent = '',
      _upper = false,
      _original = null;

  ChecklistTask._parsed({
    required this.checked,
    required this.text,
    required this._indent,
    required this._upper,
    required this._original,
  });

  bool checked;
  String text;

  /// Indentation avant le tiret, conservée.
  final String _indent;

  /// `X` majuscule lu dans le fichier, conservé tant que la tâche est cochée.
  final bool _upper;

  /// Ligne lue dans le fichier, rendue telle quelle si rien n'a changé
  /// (CA-S04-1). Nulle pour une tâche nouvelle ou à l'ancien format.
  final String? _original;
  bool _checkedAtRead = false;
  String _textAtRead = '';

  String get line {
    final original = _original;
    if (original != null && checked == _checkedAtRead && text == _textAtRead) {
      return original;
    }
    final mark = checked ? (_upper ? 'X' : 'x') : ' ';
    // Un saut de ligne collé dans le champ ne doit pas casser la ligne.
    final oneLine = text.replaceAll(RegExp(r'\r?\n'), ' ');
    return oneLine.isEmpty ? '$_indent- [$mark]' : '$_indent- [$mark] $oneLine';
  }
}

/// Le corps d'une note de type liste : les tâches et, à leur place, les lignes
/// qui ne sont pas des tâches, qui restent inchangées.
class Checklist {
  Checklist.parse(String body) {
    _eol = body.contains('\r\n') ? '\r\n' : '\n';
    _endsWithEol = body.endsWith(_eol);
    final raw = body.isEmpty ? const <String>[] : body.split(_eol);
    if (_endsWithEol) raw.removeLast();
    for (final line in raw) {
      _lines.add(_parseTask(line) ?? line);
    }
  }

  late final String _eol;
  late final bool _endsWithEol;

  /// Chaque élément est une [ChecklistTask] ou une ligne ([String]) gardée
  /// telle quelle.
  final List<Object> _lines = [];

  static final _task = RegExp(r'^([ \t]*)- \[([ xX])\](?: (.*)|)$');
  static final _legacy = RegExp(r'^([ \t]*)\[([ xX])\](?: (.*)|)$');

  static ChecklistTask? _parseTask(String line) {
    final match = _task.firstMatch(line);
    final legacy = match == null ? _legacy.firstMatch(line) : null;
    final found = match ?? legacy;
    if (found == null) return null;
    final mark = found[2]!;
    final task = ChecklistTask._parsed(
      checked: mark != ' ',
      text: found[3] ?? '',
      indent: found[1]!,
      upper: mark == 'X',
      // L'ancien format `[ ] texte` est réécrit au format actuel (CA-S04-3).
      original: legacy == null ? line : null,
    );
    task._checkedAtRead = task.checked;
    task._textAtRead = task.text;
    return task;
  }

  List<ChecklistTask> get tasks => [
    for (final line in _lines)
      if (line is ChecklistTask) line,
  ];

  int _lineOf(ChecklistTask task) => _lines.indexOf(task);

  /// Ajoute une tâche vide en fin de liste, après la dernière tâche, et la rend.
  ChecklistTask add() {
    final task = ChecklistTask();
    final all = tasks;
    _lines.insert(all.isEmpty ? _lines.length : _lineOf(all.last) + 1, task);
    return task;
  }

  /// Insère une tâche vide juste après la tâche [index] (CA-S04-4).
  ChecklistTask insertAfter(int index) {
    final task = ChecklistTask();
    _lines.insert(_lineOf(tasks[index]) + 1, task);
    return task;
  }

  void removeAt(int index) => _lines.remove(tasks[index]);

  /// Déplace la tâche [from] pour qu'elle soit à la position [to] parmi les
  /// tâches. Les autres lignes ne bougent pas les unes par rapport aux autres
  /// (CA-S04-6).
  void move(int from, int to) {
    if (from == to) return;
    final task = tasks[from];
    _lines.remove(task);
    final rest = tasks;
    if (to < rest.length) {
      _lines.insert(_lineOf(rest[to]), task);
    } else {
      _lines.insert(
        rest.isEmpty ? _lines.length : _lineOf(rest.last) + 1,
        task,
      );
    }
  }

  /// Retire les tâches vides de la fin de liste, pas celles du milieu
  /// (CA-S04-5).
  void removeTrailingEmpty() {
    for (var all = tasks; all.isNotEmpty; all = tasks) {
      final last = all.last;
      if (last.checked || last.text.trim().isNotEmpty) return;
      _lines.remove(last);
    }
  }

  /// Vrai s'il n'y a ni tâche remplie ni autre ligne écrite.
  bool get isBlank => _lines.every(
    (line) => line is ChecklistTask
        ? line.text.trim().isEmpty
        : (line as String).trim().isEmpty,
  );

  @override
  String toString() {
    final text = [
      for (final line in _lines) line is ChecklistTask ? line.line : line,
    ].join(_eol);
    return _endsWithEol && _lines.isNotEmpty ? '$text$_eol' : text;
  }
}

/// Valeur de la clé `type` d'une liste, celle de l'existant.
const checklistType = 'Checklist';

/// Une note de type liste : son en-tête, son titre (D-35) et ses tâches.
class ChecklistNote {
  ChecklistNote.parse(String text) : _front = FrontMatter.split(text) {
    final values = _front.values;
    title = values['title']?.toString() ?? '';
    checklist = Checklist.parse(_front.body);
  }

  final FrontMatter _front;
  late String title;
  late final Checklist checklist;

  /// Une liste sans titre et sans tâche remplie n'est pas créée (CA-S03-7).
  bool get isBlank => title.trim().isEmpty && checklist.isBlank;

  /// Le texte du fichier. Le type est écrit dans l'en-tête (S04) ; le titre
  /// aussi, ou retiré s'il est vide.
  @override
  String toString() {
    final trimmed = title.trim();
    final text = _front.header + checklist.toString();
    return FrontMatter.split(text).apply({
      if (!isChecklistNote(text)) 'type': checklistType,
      'title': trimmed.isEmpty ? null : trimmed,
    });
  }
}

/// Vrai si [text] est une note de type liste, d'après son en-tête. Les clés
/// `type` et `editorType` de l'existant sont reconnues.
bool isChecklistNote(String text) {
  final values = FrontMatter.split(text).values;
  return values['type'] == checklistType ||
      values['editorType'] == checklistType;
}
