import 'front_matter.dart';

/// Extracts `#tags` from the text of a note (spec S09, D-27).
///
/// A tag starts a word. This leaves out Markdown headings (`# Title`), URL
/// anchors, e-mail addresses and `@name`.
Set<String> extractTags(String text) {
  final tags = <String>{};
  for (final word in text.split(RegExp(r'\s+'))) {
    final run = _tagRun.stringMatch(word);
    if (run == null) continue;
    for (final tag in run.split('#')) {
      if (tag.isNotEmpty) tags.add(tag.toLowerCase());
    }
  }
  return tags;
}

/// One or more tags stuck together at the start of a word, such as `#a#b`.
final _tagRun = RegExp(r"^(?:#[\p{L}\p{M}\p{N}_'’-]+)+", unicode: true);

/// Tags d'une note : les `#tags` du texte, et la clé `tags` de son en-tête
/// YAML (notes de notium-v1), en liste (`tags: [a, b]`) ou en texte
/// (`tags: a, b`). Tout est en minuscules, sans `#`.
Set<String> noteTags(String text) {
  final front = FrontMatter.split(text);
  final tags = extractTags(front.body);
  final declared = front.values['tags'];
  final items = switch (declared) {
    final List<Object?> list => list,
    final String value => value.split(RegExp(r'[,\s]+')),
    _ => const <Object?>[],
  };
  for (final item in items) {
    final tag = item?.toString().trim().replaceFirst(RegExp('^#'), '');
    if (tag != null && tag.isNotEmpty) tags.add(tag.toLowerCase());
  }
  return tags;
}
