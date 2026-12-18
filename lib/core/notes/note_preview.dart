import 'checklist.dart';
import 'front_matter.dart';

final _marks = RegExp(r'^\s{0,3}(?:#{1,6}\s+|>\s?)|[*_`~]+', multiLine: true);
final _tasks = RegExp(r'^([ \t]*)-? ?\[([ xX])\] ?', multiLine: true);

/// Une image Markdown `![texte](source "titre")`, source éventuellement entre
/// chevrons.
final _image = RegExp(r'!\[[^\]]*\]\(\s*(?:<([^>]*)>|([^)\s]*))[^)]*\)');

/// Source de la première image de la note, ou null (aperçu de S05).
String? firstImageSource(String text) {
  final match = _image.firstMatch(FrontMatter.split(text).body);
  if (match == null) return null;
  final src = match[1] ?? match[2]!;
  return src.isEmpty ? null : src;
}

/// Retire les images du texte : elles sont montrées en aperçu, pas en clair.
String _withoutImages(String body) => body
    .replaceAll(_image, '')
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
