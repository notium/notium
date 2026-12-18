import 'checklist.dart';
import 'front_matter.dart';
import 'note_voices.dart';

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

/// Un morceau de l'aperçu d'une carte : texte, image ou enregistrement vocal.
sealed class PreviewPart {
  const PreviewPart();
}

final class PreviewText extends PreviewPart {
  const PreviewText(this.text);
  final String text;

  @override
  String toString() => 'texte: $text';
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
/// textes (nettoyés comme [notePreview]), images et enregistrements vocaux
/// (demande de Bertrand du 18/12/2026).
List<PreviewPart> notePreviewParts(String text) {
  final body = FrontMatter.split(text).body;
  final checklist = isChecklistNote(text);
  final parts = <PreviewPart>[];
  void addText(String chunk) {
    final clean = checklist
        ? chunk.replaceAllMapped(
            _tasks,
            (m) => '${m[1]}${m[2] == ' ' ? '☐' : '☑'} ',
          )
        : chunk.replaceAll(_marks, '');
    final trimmed = clean
        .replaceAll(RegExp(r'\n[ \t]*\n([ \t]*\n)+'), '\n\n')
        .trim();
    if (trimmed.isEmpty) return;
    // Le titre d'une liste et ses cases forment un seul bloc.
    if (parts.lastOrNull case PreviewText(text: final before)) {
      parts.last = PreviewText('$before\n$trimmed');
    } else {
      parts.add(PreviewText(trimmed));
    }
  }

  if (checklist) addText(ChecklistNote.parse(text).title);
  final media = [
    ..._image.allMatches(body),
    ...NoteVoices.link.allMatches(body),
  ]..sort((a, b) => a.start.compareTo(b.start));
  var at = 0;
  for (final match in media) {
    if (match.start < at) continue;
    addText(body.substring(at, match.start));
    if (match.pattern == _image) {
      final src = match[1] ?? match[2]!;
      if (src.isNotEmpty) parts.add(PreviewImage(src));
    } else {
      parts.add(PreviewVoice(match[1]!));
    }
    at = match.end;
  }
  addText(body.substring(at));
  return parts;
}
