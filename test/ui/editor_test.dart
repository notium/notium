// Éditeur de note (S03) : barres masquées, mode lecture.
import 'package:flutter/gestures.dart' show kDoubleTapMinTime;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_bars_controller.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import 'helpers.dart';

final _top = find.byKey(const Key('editor-top-bar'));
final _bottom = find.byKey(const Key('editor-bottom-bar'));
final _text = find.byKey(const Key('editor-text'));

bool _visible(WidgetTester tester, Finder bar) {
  final opacity = tester.widget<AnimatedOpacity>(
    find.descendant(of: bar, matching: find.byType(AnimatedOpacity)),
  );
  final ignore = tester.widget<IgnorePointer>(
    find.descendant(of: bar, matching: find.byType(IgnorePointer)).first,
  );
  expect(
    ignore.ignoring,
    opacity.opacity == 0,
    reason: 'une barre masquée ne doit recevoir aucun toucher (B-05)',
  );
  return opacity.opacity == 1;
}

bool _barsVisible(WidgetTester tester) {
  final top = _visible(tester, _top);
  expect(_visible(tester, _bottom), top);
  return top;
}

/// Point situé sous le texte, dans la zone de saisie.
Offset _belowText(WidgetTester tester) {
  final area = tester.getRect(find.byKey(const Key('editor-area')));
  return Offset(area.center.dx, area.bottom - 20);
}

Future<void> _doubleTapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(kDoubleTapMinTime);
  await tester.tapAt(position);
  await tester.pumpAndSettle();
}

void main() {
  group('EditorBarsController', () {
    test('B-01 : barres masquées à l\'ouverture', () {
      expect(EditorBarsController().barsVisible, isFalse);
    });

    test('B-02, B-03, B-04', () {
      final c = EditorBarsController()..onTap();
      expect(c.barsVisible, isTrue);
      c.onTextInput();
      expect(c.barsVisible, isFalse);
      c.toggle();
      expect(c.barsVisible, isTrue);
      c.toggle();
      expect(c.barsVisible, isFalse);
    });
  });

  testWidgets('CA-S03-1 : barres masquées à l\'ouverture', (tester) async {
    await pumpScreen(tester, const EditorScreen());
    expect(_barsVisible(tester), isFalse);
  });

  testWidgets('CA-S03-2 : un tap affiche les barres, clavier ouvert', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen());
    await tapBelowEditorText(tester);
    expect(_barsVisible(tester), isTrue);
    final field = tester.widget<TextField>(_text);
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets('CA-S03-3 : double tap hors du texte alterne les barres', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen());
    await _doubleTapAt(tester, _belowText(tester));
    expect(_barsVisible(tester), isTrue);
    await _doubleTapAt(tester, _belowText(tester));
    expect(_barsVisible(tester), isFalse);
  });

  testWidgets('CA-S03-4 : la saisie masque les barres en mode zen', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen());
    await tapBelowEditorText(tester);
    expect(_barsVisible(tester), isTrue);

    await tester.enterText(_text, 'a');
    await tester.pumpAndSettle();
    expect(_barsVisible(tester), isFalse);
    expect(tester.widget<TextField>(_text).controller!.text, 'a');
  });

  testWidgets('CA-S03-5 : barres masquées, un tap n\'active aucun bouton', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen());
    for (final key in ['editor-save', 'editor-delete']) {
      await tester.tapAt(tester.getCenter(find.byKey(Key(key))));
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsOneWidget);
      expect(find.byType(NotesListScreen), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
    }
    expect(_barsVisible(tester), isFalse);
  });

  testWidgets('demande du 17/12/2026 : le menu ⋮ n\'a plus d\'option '
      '« mode zen »', (tester) async {
    await pumpScreen(tester, const EditorScreen());
    await tapBelowEditorText(tester);
    await tester.tap(find.byKey(const Key('editor-menu')));
    await tester.pumpAndSettle();
    expect(find.text(fr.editorUndoChanges), findsOneWidget);
    expect(find.byType(CheckedPopupMenuItem<void>), findsNothing);
    expect(
      find.textContaining(RegExp('zen', caseSensitive: false)),
      findsNothing,
    );
  });

  testWidgets('CA-S03-8 : double tap sur un mot sans changer les barres', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen(initialText: 'bonjour'));
    await tapBelowEditorText(tester);
    expect(_barsVisible(tester), isTrue);

    final word = tester.getTopLeft(_text) + const Offset(10, 10);
    await _doubleTapAt(tester, word);
    expect(_barsVisible(tester), isTrue);
    final selection = tester.widget<TextField>(_text).controller!.selection;
    expect(selection.isCollapsed, isFalse, reason: 'le mot est sélectionné');
  });

  testWidgets('CA-7.2-1 : le raccourci Ctrl + . alterne les barres', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen());
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.period);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(_barsVisible(tester), isTrue);
  });

  testWidgets('demande du 23/12/2026 : corbeille en haut à gauche, ✓ en haut à '
      'droite, que la note soit modifiée ou non', (tester) async {
    await pumpScreen(tester, const EditorScreen());
    void expectLayout() => expectTopBarLayout(
      tester,
      barKey: 'editor-top-bar',
      deleteKey: 'editor-delete',
      saveKey: 'editor-save',
    );
    expectLayout();
    await tester.enterText(_text, 'x');
    await tester.pumpAndSettle();
    expectLayout();
  });

  testWidgets('demande du 23/12/2026 : ✓ enregistre la note et la ferme', (
    tester,
  ) async {
    final notes = await pumpScreen(tester, const EditorScreen());
    await tester.enterText(_text, 'Du pain');
    await tapBelowEditorText(tester);
    await tester.tap(find.byKey(const Key('editor-save')));
    await tester.pumpAndSettle();
    expect(find.byType(EditorScreen), findsNothing);
    expect(notes.notes.single.text, 'Du pain');
  });
}
