// Rendu Markdown en direct dans l'éditeur de note, façon Typora, à la place
// du mode lecture (demande de Bertrand du 19/12/2026) : CA-S03-H-1 à
// CA-S03-H-7.
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/checklist_editor_screen.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/widgets/live_markdown_controller.dart';

import 'helpers.dart';

const _source = '# Titre\n\nDu **gras** et du `code`.\n- un\n';

final _field = find.byKey(const Key('editor-text'));

TextEditingController _controller(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!;

/// Place le curseur à [offset] dans le texte de la note.
Future<void> _moveCursor(WidgetTester tester, int offset) async {
  _controller(tester).selection = TextSelection.collapsed(offset: offset);
  await tester.pump();
}

void main() {
  testWidgets('le champ de l\'éditeur rend le Markdown en direct', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen(initialText: _source));
    expect(_controller(tester), isA<LiveMarkdownController>());
  });

  testWidgets('CA-S03-H-1 : hors de la ligne du curseur, le Markdown est '
      'rendu sans ses marques', (tester) async {
    await pumpScreen(tester, const EditorScreen(initialText: _source));
    await _moveCursor(tester, _source.length);
    final shown = editorShownText(tester);
    expect(shown, startsWith('Titre\n'));
    expect(shown, contains('Du gras et du code.'));
    expect(shown, contains('• un'));
    expect(editorStyleOf(tester, 'gras').fontWeight, FontWeight.bold);
    expect(
      editorStyleOf(tester, 'Titre').fontSize,
      greaterThan(editorStyleOf(tester, 'Du ').fontSize!),
    );
  });

  testWidgets('CA-S03-H-2 : sur la ligne du curseur, les marques '
      'apparaissent, estompées', (tester) async {
    await pumpScreen(tester, const EditorScreen(initialText: _source));
    // Curseur dans « gras ».
    await _moveCursor(tester, _source.indexOf('gras') + 1);
    final shown = editorShownText(tester);
    expect(shown, contains('Du **gras** et du `code`.'));
    expect(shown, startsWith('Titre\n'), reason: 'autre ligne : rendue');
    final marks = editorShownSpans(tester)
        .whereType<TextSpan>()
        .where((s) => s.text == '**');
    expect(marks, isNotEmpty);
    for (final mark in marks) {
      expect(mark.style!.color, LiveMarkdownController.syntaxColor);
    }

    // Une sélection sur plusieurs lignes les montre toutes.
    _controller(tester).selection = const TextSelection(
      baseOffset: 2,
      extentOffset: 12,
    );
    await tester.pump();
    expect(editorShownText(tester), startsWith('# Titre\n'));
    expect(editorShownText(tester), contains('**gras**'));
  });

  testWidgets('CA-S03-H-3 : la note enregistrée est le Markdown saisi, '
      'caractère pour caractère', (tester) async {
    final notes = await pumpScreen(
      tester,
      const EditorScreen(path: 'n.md', initialText: _source),
      notes: const [('n.md', _source)],
    );
    const typed = '$_source## Suite\n> *cité* ~~barré~~\n';
    await tester.enterText(_field, typed);
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(notes.notes.firstWhere((n) => n.path == 'n.md').text, typed);
  });

  group('CA-S03-H-4 : images', () {
    late Directory root;
    late File image;
    setUp(() {
      root = Directory.systemTemp.createTempSync('notium_live_img');
      image = File('${root.path}/.notium_img/2026/12/19/a.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync([0]);
    });
    tearDown(() => root.deleteSync(recursive: true));

    const line = '![Image]({{notium_img}}/2026/12/19/a.png)';
    const text = 'Avant\n$line\nAprès';

    Future<void> open(WidgetTester tester) async {
      final notes = await pumpScreen(
        tester,
        const EditorScreen(path: 'n.md', initialText: text),
      );
      notes.imageRoot = root;
      await _moveCursor(tester, 0);
      await _moveCursor(tester, text.length);
    }

    testWidgets('l\'image s\'affiche à la place de sa ligne', (tester) async {
      await open(tester);
      expect(find.byKey(ValueKey('note-image-${image.path}')), findsOneWidget);
      expect(editorShownText(tester), 'Avant\n\uFFFC\nAprès');
    });

    testWidgets('le curseur sur sa ligne montre son Markdown, à modifier', (
      tester,
    ) async {
      await open(tester);
      await _moveCursor(tester, text.indexOf(line) + 2);
      expect(find.byKey(ValueKey('note-image-${image.path}')), findsNothing);
      expect(editorShownText(tester), contains(line));
    });

    testWidgets('bug signalé le 19/12/2026 : un tap sur l\'image place le '
        'curseur en fin de ligne, où qu\'on touche, et montre son Markdown', (
      tester,
    ) async {
      await open(tester);
      // L'image n'a pas de geste à elle : le tap revient au champ de texte.
      await tester.tap(
        find.byKey(ValueKey('note-image-${image.path}')),
        warnIfMissed: false,
      );
      await tester.pumpAndSettle();
      final selection = _controller(tester).selection;
      expect(selection, const TextSelection.collapsed(offset: 6 + line.length));
      expect(editorShownText(tester), contains(line));
    });

    testWidgets('bug signalé le 19/12/2026 : le curseur arrivé au début ou au '
        'milieu de la ligne d\'une image va en fin de ligne, puis s\'y '
        'déplace librement', (tester) async {
      await open(tester);
      for (final at in [6, 6 + 10]) {
        await _moveCursor(tester, text.length);
        await _moveCursor(tester, at);
        expect(
          _controller(tester).selection.baseOffset,
          6 + line.length,
          reason: 'arrivée en $at',
        );
      }
      // Déjà sur la ligne, Markdown montré : le curseur va où on le met.
      await _moveCursor(tester, 8);
      expect(_controller(tester).selection.baseOffset, 8);
    });
  });

  testWidgets('CA-S03-H-6 : plus de mode lecture ; image et vocal restent '
      'dans la barre', (tester) async {
    await pumpScreen(tester, const EditorScreen(initialText: _source));
    await tapBelowEditorText(tester);
    expect(find.byKey(const Key('editor-toggle-mode')), findsNothing);
    expect(find.byTooltip('Lecture'), findsNothing);
    expect(find.byKey(const Key('editor-add-image')), findsOneWidget);
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_field, findsOneWidget);
    expect(_controller(tester).text, _source);
  });

  testWidgets('CA-S03-H-7 : les listes ne sont pas concernées', (tester) async {
    await pumpScreen(tester, const ChecklistEditorScreen());
    for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
      expect(field.controller, isNot(isA<LiveMarkdownController>()));
    }
  });

  group('bug signalé le 19/12/2026 : listes', () {
    testWidgets('Tab indente l\'élément et le curseur reste dans le texte, '
        'au lieu de basculer entre rendu et saisie', (tester) async {
      await pumpScreen(tester, const EditorScreen(initialText: '- un\n- deux'));
      await _moveCursor(tester, 9);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_controller(tester).text, '- un\n    - deux');
      expect(_controller(tester).selection.baseOffset, 13);
      expect(tester.widget<TextField>(_field).focusNode!.hasFocus, isTrue);
      expect(editorShownText(tester), contains('    - deux'));

      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      await tester.pump();
      expect(_controller(tester).text, '- un\n- deux');
      expect(tester.widget<TextField>(_field).focusNode!.hasFocus, isTrue);
    });

    testWidgets('Tab hors d\'une liste : rien ne change, le curseur reste', (
      tester,
    ) async {
      await pumpScreen(tester, const EditorScreen(initialText: 'texte'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(_controller(tester).text, 'texte');
      expect(tester.widget<TextField>(_field).focusNode!.hasFocus, isTrue);
    });

    testWidgets('retour à la ligne : nouvel élément, puis texte standard au '
        'second', (tester) async {
      await pumpScreen(tester, const EditorScreen(initialText: '  1. un'));
      await tester.enterText(_field, '  1. un\n');
      await tester.pump();
      expect(_controller(tester).text, '  1. un\n  1. ');
      expect(_controller(tester).selection.baseOffset, 13);
      await tester.enterText(_field, '  1. un\n  1. \n');
      await tester.pump();
      expect(_controller(tester).text, '  1. un\n');
      expect(_controller(tester).selection.baseOffset, 8);
    });
  });

  testWidgets('bug signalé le 19/12/2026 : un élément inséré au milieu '
      'd\'une liste numérotée garde des numéros justes', (tester) async {
    const text = '1. a\n2. b\n3. c';
    await pumpScreen(tester, const EditorScreen(initialText: text));
    // Retour à la ligne à la fin de « a », puis saisie d'un élément.
    _controller(tester).value = const TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: 4),
    );
    tester.testTextInput.updateEditingValue(
      const TextEditingValue(
        text: '1. a\n\n2. b\n3. c',
        selection: TextSelection.collapsed(offset: 5),
      ),
    );
    await tester.pump();
    expect(_controller(tester).text, '1. a\n1. \n2. b\n3. c');
    _controller(tester).text = '1. a\n1. x\n2. b\n3. c';
    await _moveCursor(tester, _controller(tester).text.length);
    await _moveCursor(tester, 0);
    expect(editorShownText(tester), endsWith('2. x\n3. b\n4. c'));
  });

  testWidgets('clavier Android : le mot en cours de composition reste '
      'souligné', (tester) async {
    await pumpScreen(tester, const EditorScreen(initialText: 'Du **gras**'));
    _controller(tester).value = const TextEditingValue(
      text: 'Du **gras**',
      selection: TextSelection.collapsed(offset: 9),
      composing: TextRange(start: 5, end: 9),
    );
    await tester.pump();
    final gras = editorShownSpans(tester)
        .whereType<TextSpan>()
        .firstWhere((s) => s.text == 'gras');
    expect(gras.style!.decoration, TextDecoration.underline);
    expect(gras.style!.fontWeight, FontWeight.bold);
  });
}
