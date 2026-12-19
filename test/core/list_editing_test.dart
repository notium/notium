// Saisie des listes dans l'éditeur de note : demandes de Bertrand du
// 19/12/2026 (Tab basculait entre rendu et saisie au lieu d'indenter ; un
// retour à la ligne ne continuait pas la liste).
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/list_editing.dart';

/// Insère un saut de ligne à la place de `|` puis applique la continuation ;
/// rend le texte avec `|` à la place du curseur.
String? _enter(String withCursor) {
  final cursor = withCursor.indexOf('|');
  final text = withCursor.replaceFirst('|', '\n');
  final r = ListEditing.afterNewline(text, cursor + 1);
  return r?.text.replaceRange(r.cursor, r.cursor, '|');
}

/// Indente la sélection `[`…`]` (ou le curseur `|`).
String? _tab(String marked, {bool outdent = false}) {
  var text = marked;
  int start, end;
  if (text.contains('|')) {
    start = end = text.indexOf('|');
    text = text.replaceFirst('|', '');
  } else {
    start = text.indexOf('[');
    text = text.replaceFirst('[', '');
    end = text.indexOf(']');
    text = text.replaceFirst(']', '');
  }
  final r = ListEditing.indent(text, start, end, outdent: outdent);
  if (r == null) return null;
  if (r.start == r.end) return r.text.replaceRange(r.start, r.start, '|');
  return r.text
      .replaceRange(r.end, r.end, ']')
      .replaceRange(r.start, r.start, '[');
}

void main() {
  group('demande du 19/12/2026 : retour à la ligne dans une liste', () {
    test('puce : nouvel élément, même puce et même indentation', () {
      expect(_enter('- un|'), '- un\n- |');
      expect(_enter('    * deux|'), '    * deux\n    * |');
    });

    test('demande du 19/12/2026 : liste numérotée, toujours « 1. » dans le '
        'texte (le numéro est calculé à l\'affichage)', () {
      expect(_enter('1. un|'), '1. un\n1. |');
      expect(_enter('  9) neuf|'), '  9) neuf\n  1) |');
    });

    test('tâche : nouvelle case vide', () {
      expect(_enter('- [x] fait|'), '- [x] fait\n- [ ] |');
    });

    test('second retour à la ligne sur un élément vide : texte standard', () {
      expect(_enter('- un\n- |'), '- un\n|');
      expect(_enter('- un\n    - |'), '- un\n|');
      expect(_enter('1. un\n1. |'), '1. un\n|');
    });

    test('élément coupé en deux : la suite devient l\'élément suivant', () {
      expect(_enter('- un|deux'), '- un\n- |deux');
    });

    test('hors d\'une liste : rien', () {
      expect(_enter('du texte|'), isNull);
      expect(_enter('-pas une puce|'), isNull);
    });
  });

  group('demande du 19/12/2026 : Tab indente une liste', () {
    test('Tab indente l\'élément du curseur, qui garde sa place', () {
      expect(_tab('- un\n- de|ux'), '- un\n    - de|ux');
      expect(_tab('1. un|'), '    1. un|');
    });

    test('Maj+Tab désindente, sans passer avant le début de ligne', () {
      expect(_tab('- un\n    - de|ux', outdent: true), '- un\n- de|ux');
      expect(_tab('  - |a', outdent: true), '- |a');
      expect(_tab('- un|', outdent: true), '- un|');
    });

    test('sélection sur plusieurs lignes : chaque élément est indenté', () {
      expect(_tab('- [un\ntexte\n- d]eux'), '    - [un\ntexte\n    - d]eux');
    });

    test('hors d\'une liste : Tab ne fait rien', () {
      expect(_tab('du te|xte'), isNull);
    });
  });
}
