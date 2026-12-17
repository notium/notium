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
