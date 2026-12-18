import 'checklist.dart';
import 'front_matter.dart';

final _marks = RegExp(r'^\s{0,3}(?:#{1,6}\s+|>\s?)|[*_`~]+', multiLine: true);
final _tasks = RegExp(r'^([ \t]*)-? ?\[([ xX])\] ?', multiLine: true);

/// Le texte d'une note tel qu'il est résumé à l'écran (cartes de S05, lignes
/// de la corbeille) : sans l'en-tête YAML ni les marques Markdown. Une liste
/// montre son titre puis ses cases (S04).
String notePreview(String text) {
  final body = FrontMatter.split(text).body;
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
