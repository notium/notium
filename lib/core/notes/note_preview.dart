import 'checklist.dart';
import 'front_matter.dart';
import 'live_markdown.dart' show ListNumbering;
import 'note_images.dart';
import 'note_voices.dart';

final _marks = RegExp(r'^\s{0,3}(?:#{1,6}\s+|>\s?)|[*_`~]+', multiLine: true);
final _tasks = RegExp(r'^([ \t]*)-? ?\[([ xX])\] ?', multiLine: true);

/// Une image Markdown `![texte](source "titre")`, source éventuellement entre
/// chevrons.
final _image = RegExp(r'!\[[^\]]*\]\(\s*' + NoteImages.target + r'[^)]*\)');

/// Source de la première image de la note, ou null (aperçu de S05).
String? firstImageSource(String text) {
  final match = _image.firstMatch(FrontMatter.split(text).body);
  if (match == null) return null;
  final src = match[1] ?? match[2]!;
  return src.isEmpty ? null : src;
}

/// Source du premier enregistrement vocal de la note, ou null : la carte de
/// la liste montre un lecteur (demande de Bertrand du 18/12/2026).
String? firstVoiceSource(String text) =>
    NoteVoices.link.firstMatch(FrontMatter.split(text).body)?[1];

/// Retire les images et les enregistrements vocaux du texte : ils sont
/// montrés en aperçu ou en lecteur, pas en clair.
String _withoutImages(String body) => body
    .replaceAll(_image, '')
    .replaceAll(NoteVoices.link, '')
    .replaceAll(RegExp(r'\n[ \t]*\n([ \t]*\n)+'), '\n\n');

/// Le texte d'une note tel qu'il est résumé à l'écran (cartes de S05, lignes
/// de la corbeille) : sans l'en-tête YAML ni les marques Markdown. Une liste
/// montre son titre puis ses cases (S04).
String notePreview(String text) {
  final body = _withoutImages(FrontMatter.split(text).body);
  if (!isChecklistNote(text)) return body.replaceAll(_marks, '').trim();
  final tasks = body.replaceAllMapped(
    _tasks,
    (m) => '${m[1]}${m[2] == ' ' ? '☐' : '☑'} ',
  );
  return [
    ChecklistNote.parse(text).title,
    tasks,
  ].where((s) => s.trim().isNotEmpty).join('\n').trim();
}

/// Un morceau de l'aperçu d'une carte : texte, liste, image ou enregistrement
/// vocal.
sealed class PreviewPart {
  const PreviewPart();
}

final class PreviewText extends PreviewPart {
  const PreviewText(this.text);
  final String text;

  @override
  String toString() => 'texte: $text';
}

/// Une liste à puces, numérotée ou de tâches, montrée avec ses puces, ses
/// numéros et ses cases (demande de Bertrand du 22/12/2026).
final class PreviewList extends PreviewPart {
  const PreviewList(this.items);
  final List<PreviewItem> items;

  @override
  String toString() => 'liste: ${items.join(' | ')}';
}

/// Un élément de [PreviewList] : une tâche si [done] est donné, un élément
/// numéroté si [number] l'est, une puce sinon.
final class PreviewItem {
  const PreviewItem(this.text, {this.level = 0, this.number, this.done});

  final String text;

  /// Profondeur dans la liste, 0 pour le premier niveau.
  final int level;

  /// Numéro à afficher, avec son séparateur (« 2. », « 2) »).
  final String? number;

  /// Tâche faite ou non ; null si l'élément n'est pas une tâche.
  final bool? done;

  @override
  String toString() {
    final marker = switch (done) {
      null => number ?? '•',
      true => '☑',
      false => '☐',
    };
    return '${'  ' * level}$marker $text';
  }
}

final class PreviewImage extends PreviewPart {
  const PreviewImage(this.src);
  final String src;

  @override
  String toString() => 'image: $src';
}

final class PreviewVoice extends PreviewPart {
  const PreviewVoice(this.src);
  final String src;

  @override
  String toString() => 'voix: $src';
}

/// L'aperçu d'une carte, morceau par morceau, dans l'ordre de la note :
/// textes (nettoyés comme [notePreview]), listes, images et enregistrements
/// vocaux (demandes de Bertrand des 18/12/2026 et 22/12/2026).
List<PreviewPart> notePreviewParts(String text) {
  final body = FrontMatter.split(text).body;
  final checklist = isChecklistNote(text);
  final builder = _PreviewBuilder(checklist: checklist);
  if (checklist) builder.addText(ChecklistNote.parse(text).title);
  final media = [
    ..._image.allMatches(body),
    ...NoteVoices.link.allMatches(body),
  ]..sort((a, b) => a.start.compareTo(b.start));
  bool startsLine(int at) => at == 0 || body[at - 1] == '\n';
  var at = 0;
  for (final match in media) {
    if (match.start < at) continue;
    builder.addText(
      body.substring(at, match.start),
      startsLine: startsLine(at),
    );
    final PreviewPart? part;
    if (match.pattern == _image) {
      final src = match[1] ?? match[2]!;
      part = src.isEmpty ? null : PreviewImage(src);
    } else {
      part = PreviewVoice(match[1]!);
    }
    builder.addMedia(part, startsLine: startsLine(match.start));
    at = match.end;
  }
  builder.addText(body.substring(at), startsLine: startsLine(at));
  return builder.parts;
}

/// Découpe le texte de la note en paragraphes et en listes, ligne par ligne.
/// Les listes suivent les règles de l'éditeur (`LiveMarkdown`) : mêmes puces,
/// même numérotation, rien dans les blocs de code.
class _PreviewBuilder {
  _PreviewBuilder({required this.checklist});

  /// Note de type liste (S04) : l'ancien format `[ ] tâche`, sans tiret, y
  /// est reconnu, et les marques Markdown restent visibles, comme dans son
  /// éditeur.
  final bool checklist;

  final parts = <PreviewPart>[];

  /// Lignes hors liste en attente, nettoyées ensemble par [_flush].
  final _plain = <String>[];

  /// Éléments de la liste qui termine [parts], s'il y en a une.
  List<PreviewItem>? _items;

  /// Retraits des niveaux de la liste en cours, du premier au plus profond.
  final _indents = <int>[];
  final _numbering = ListNumbering();

  /// Marque du bloc de code en cours.
  String? _fence;
  bool _afterBlank = false;

  static final _fenceOpen = RegExp(r'^ {0,3}(`{3,}|~{3,})');
  static final _rule = RegExp(r'^ {0,3}([-*_])(?: *\1){2,} *$');
  static final _quotes = RegExp(r'^(?: {0,3}> ?)+');
  static final _task = RegExp(
    r'^([ \t]*)[-*+][ \t]+\[([ xX])\](?:[ \t]+(.*))?$',
    dotAll: true,
  );
  static final _looseTask = RegExp(
    r'^([ \t]*)-? ?\[([ xX])\] ?(.*)$',
    dotAll: true,
  );
  static final _bullet = RegExp(r'^([ \t]*)[-*+][ \t]+(.*)$', dotAll: true);
  static final _ordered = RegExp(
    r'^([ \t]*)(\d{1,9})([.)])[ \t]+(.*)$',
    dotAll: true,
  );

  /// Ajoute un passage de la note. [startsLine] est faux s'il commence au
  /// milieu d'une ligne, après une image ou un enregistrement.
  void addText(String chunk, {bool startsLine = true}) {
    final lines = chunk.split('\n');
    for (final (i, line) in lines.indexed) {
      if (i == 0 && !startsLine) {
        _plain.add(line);
      } else {
        _addLine(
          line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
        );
      }
    }
    _flush();
  }

  /// Ajoute une image ou un enregistrement ; null s'il n'y a rien à montrer.
  void addMedia(PreviewPart? part, {required bool startsLine}) {
    // Seul sur sa ligne et sans retrait, il coupe la liste, comme un texte.
    if (startsLine) _endList();
    if (part == null) return;
    parts.add(part);
    _items = null;
  }

  void _addLine(String line) {
    final fence = _fence;
    if (fence != null) {
      _plain.add(line);
      if (line.trimRight().endsWith(fence)) _fence = null;
      return;
    }
    if (line.trim().isEmpty) {
      _plain.add(line);
      _afterBlank = true;
      return;
    }
    final afterBlank = _afterBlank;
    _afterBlank = false;
    if (!checklist) {
      final open = _fenceOpen.firstMatch(line);
      if (open != null &&
          !(open[1]![0] == '`' && line.substring(open.end).contains('`'))) {
        _endList();
        _fence = open[1];
        _plain.add(line);
        return;
      }
    }
    if (!_rule.hasMatch(line) && _addItem(line.replaceFirst(_quotes, ''))) {
      return;
    }
    final indented = line.startsWith('  ') || line.startsWith('\t');
    final items = _items;
    if (indented && !afterBlank && items != null && _plain.isEmpty) {
      // Suite de l'élément sur une nouvelle ligne.
      final last = items.last;
      items.last = PreviewItem(
        '${last.text}\n${_clean(line)}'.trim(),
        level: last.level,
        number: last.number,
        done: last.done,
      );
      return;
    }
    if (!indented) _endList();
    _plain.add(line);
  }

  /// Ajoute [line] à la liste en cours si c'est un élément de liste.
  bool _addItem(String line) {
    final task =
        _task.firstMatch(line) ??
        (checklist ? _looseTask.firstMatch(line) : null);
    if (task != null) {
      final indent = _width(task[1]!);
      _numbering.endFrom(indent);
      _push(indent, task[3] ?? '', done: task[2] != ' ');
      return true;
    }
    if (_bullet.firstMatch(line) case final m?) {
      final indent = _width(m[1]!);
      _numbering.endFrom(indent);
      _push(indent, m[2]!);
      return true;
    }
    if (_ordered.firstMatch(line) case final m?) {
      final indent = _width(m[1]!);
      final number = _numbering.next(indent, m[3]!, int.parse(m[2]!));
      _push(indent, m[4]!, number: '$number${m[3]}');
      return true;
    }
    return false;
  }

  void _push(int indent, String text, {String? number, bool? done}) {
    _flush();
    while (_indents.isNotEmpty && _indents.last > indent) {
      _indents.removeLast();
    }
    if (_indents.isEmpty || _indents.last < indent) _indents.add(indent);
    var items = _items;
    if (items == null) {
      items = _items = [];
      parts.add(PreviewList(items));
    }
    items.add(
      PreviewItem(
        _clean(text),
        level: _indents.length - 1,
        number: number,
        done: done,
      ),
    );
  }

  void _endList() {
    _indents.clear();
    _numbering.clear();
  }

  /// Largeur d'un retrait, une tabulation comptant pour quatre espaces.
  static int _width(String indent) => indent.replaceAll('\t', '    ').length;

  String _clean(String text) =>
      (checklist ? text : text.replaceAll(_marks, '')).trim();

  void _flush() {
    final text = _clean(_plain.join('\n'))
        .replaceAll(RegExp(r'\n[ \t]*\n([ \t]*\n)+'), '\n\n');
    _plain.clear();
    if (text.isEmpty) return;
    // Le titre d'une liste et le texte qui le suit forment un seul bloc.
    if (parts.lastOrNull case PreviewText(text: final before)) {
      parts.last = PreviewText('$before\n$text');
    } else {
      parts.add(PreviewText(text));
    }
    _items = null;
  }
}
