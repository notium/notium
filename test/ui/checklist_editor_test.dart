// Éditeur de liste de tâches (S04), demandé par Bertrand le 17/12/2026 sur
// les principes de notium-v1 (D-23).
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/core/notes/checklist.dart';
import 'package:notium/ui/screens/checklist_editor_screen.dart';
import 'package:notium/ui/screens/editor_screen.dart' show editorMaxTextWidth;
import 'package:notium/ui/screens/notes_list_screen.dart';

import 'helpers.dart';

Finder _task(int i) => find.byKey(Key('checklist-task-$i'));

TextField _field(WidgetTester tester, int i) =>
    tester.widget<TextField>(_task(i));

int _taskCount(WidgetTester tester) => find
    .byWidgetPredicate((w) {
      final key = w.key;
      return key is ValueKey<String> && key.value.startsWith('checklist-task-');
    })
    .evaluate()
    .length;

Future<void> _submit(WidgetTester tester) async {
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

/// Barres visibles ; vérifie qu'une barre masquée ne reçoit aucun toucher
/// (B-05).
bool _barsVisible(WidgetTester tester) {
  bool visible(String key) {
    final bar = find.byKey(Key(key));
    final opacity = tester.widget<AnimatedOpacity>(
      find.descendant(of: bar, matching: find.byType(AnimatedOpacity)),
    );
    final ignore = tester.widget<IgnorePointer>(
      find.descendant(of: bar, matching: find.byType(IgnorePointer)).first,
    );
    expect(ignore.ignoring, opacity.opacity == 0);
    return opacity.opacity == 1;
  }

  final top = visible('checklist-top-bar');
  expect(visible('checklist-bottom-bar'), top);
  return top;
}

/// Point libre sous la dernière tâche et le bouton d'ajout.
Offset _belowTasks(WidgetTester tester) {
  final area = tester.getRect(find.byKey(const Key('checklist-tasks')));
  return Offset(area.center.dx, area.bottom - 20);
}

/// Tap simple, délai de double tap compris.
Future<void> _tapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
}

Future<void> _doubleTapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(kDoubleTapMinTime);
  await tester.tapAt(position);
  await tester.pumpAndSettle();
}

/// Affiche les barres, puis touche le bouton [key].
Future<void> _tapBarButton(WidgetTester tester, String key) async {
  await _tapAt(tester, _belowTasks(tester));
  await tester.tap(find.byKey(Key(key)));
  await tester.pumpAndSettle();
}

const _open = ChecklistEditorScreen(path: 'l.md', initialText: _list);

const _list = '''---
type: Checklist
title: Courses
---
- [ ] Pain
- [x] Lait
- [ ] Œufs
''';

void main() {
  testWidgets('le bouton de la barre du bas ouvre une liste neuve', (
    tester,
  ) async {
    await pumpScreen(tester, const NotesListScreen());
    await tester.tap(find.byKey(const Key('notes-new-checklist')));
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistEditorScreen), findsOneWidget);
    expect(find.byKey(const Key('checklist-title')), findsOneWidget);
    // Une liste neuve démarre avec une tâche vide.
    expect(_taskCount(tester), 1);
    expect(_field(tester, 0).controller!.text, isEmpty);
  });

  testWidgets('une liste enregistrée porte son type, son titre et ses tâches', (
    tester,
  ) async {
    final notes = await pumpScreen(tester, const ChecklistEditorScreen());
    await tester.enterText(find.byKey(const Key('checklist-title')), 'Marché');
    await tester.enterText(_task(0), 'Pommes');
    await _submit(tester);
    await tester.enterText(_task(1), 'Poires');
    await _submit(tester); // Tâche vide en fin de liste : non enregistrée.
    await _tapBarButton(tester, 'checklist-save');

    final text = notes.notes.single.text;
    expect(
      text,
      '---\ntype: Checklist\ntitle: Marché\n---\n- [ ] Pommes\n- [ ] Poires',
    );
    expect(isChecklistNote(text), isTrue);
  });

  testWidgets('une liste neuve laissée vide n\'est pas créée', (tester) async {
    final notes = await pumpScreen(tester, const ChecklistEditorScreen());
    await _tapBarButton(tester, 'checklist-save');
    expect(notes.notes, isEmpty);
  });

  testWidgets('CA-S04-4 : valider crée une tâche juste après, avec le focus', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const ChecklistEditorScreen(path: 'l.md', initialText: _list),
    );
    expect(_taskCount(tester), 3);
    await tester.tap(_task(0));
    await tester.pump();
    await _submit(tester);

    expect(_taskCount(tester), 4);
    expect(
      [for (var i = 0; i < 4; i++) _field(tester, i).controller!.text],
      ['Pain', '', 'Lait', 'Œufs'],
    );
    expect(_field(tester, 1).focusNode!.hasFocus, isTrue);
  });

  testWidgets('le bouton Ajouter crée une tâche en fin de liste', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const ChecklistEditorScreen(path: 'l.md', initialText: _list),
    );
    await tester.tap(find.byKey(const Key('checklist-add')));
    await tester.pumpAndSettle();
    expect(_taskCount(tester), 4);
    expect(_field(tester, 3).focusNode!.hasFocus, isTrue);
  });

  testWidgets('une tâche cochée est barrée et non modifiable', (tester) async {
    await pumpScreen(
      tester,
      const ChecklistEditorScreen(path: 'l.md', initialText: _list),
    );
    expect(_field(tester, 1).readOnly, isTrue);
    expect(_field(tester, 1).style!.decoration, TextDecoration.lineThrough);
    expect(_field(tester, 0).readOnly, isFalse);

    await tester.tap(find.byKey(const Key('checklist-check-0')));
    await tester.pumpAndSettle();
    expect(_field(tester, 0).readOnly, isTrue);
    await _tapAt(tester, _belowTasks(tester));
    expect(await canUndoChanges(tester, 'checklist-menu'), isTrue);
  });

  testWidgets('CA-S04-2 : cocher n\'écrit que la ligne de la tâche', (
    tester,
  ) async {
    final notes = await pumpScreen(
      tester,
      const ChecklistEditorScreen(path: 'l.md', initialText: _list),
      notes: [('l.md', _list)],
    );
    await tester.tap(find.byKey(const Key('checklist-check-2')));
    await tester.pumpAndSettle();
    await _tapBarButton(tester, 'checklist-save');
    expect(
      notes.notes.single.text,
      _list.replaceFirst('- [ ] Œufs', '- [x] Œufs'),
    );
  });

  testWidgets('CA-S04-1 : ouvrir et fermer sans modifier n\'enregistre rien', (
    tester,
  ) async {
    final notes = await pumpScreen(tester, _open, notes: [('l.md', _list)]);
    await _tapAt(tester, _belowTasks(tester));
    expect(await canUndoChanges(tester, 'checklist-menu'), isFalse);
    await tester.tap(find.byKey(const Key('checklist-save')));
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistEditorScreen), findsNothing);
    expect(notes.notes.single.text, _list);
  });

  testWidgets('CA-S03-12 (demande du 23/12/2026) : corbeille en haut à gauche, ✓ en haut à '
      'droite, que la liste soit modifiée ou non', (tester) async {
    await pumpScreen(tester, _open);
    void expectLayout() => expectTopBarLayout(
      tester,
      barKey: 'checklist-top-bar',
      deleteKey: 'checklist-delete',
      saveKey: 'checklist-save',
    );
    expectLayout();
    await tester.tap(find.byKey(const Key('checklist-check-0')));
    await tester.pumpAndSettle();
    expectLayout();
  });

  testWidgets('le bouton ✕ n\'apparaît que sur la tâche active', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const ChecklistEditorScreen(path: 'l.md', initialText: _list),
    );
    expect(find.byKey(const Key('checklist-remove-0')), findsNothing);
    await tester.tap(_task(2));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('checklist-remove-2')), findsOneWidget);
    expect(find.byKey(const Key('checklist-remove-0')), findsNothing);
  });

  testWidgets('supprimer donne le focus à la suivante, sinon la précédente', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const ChecklistEditorScreen(path: 'l.md', initialText: _list),
    );
    await tester.tap(_task(0));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('checklist-remove-0')));
    await tester.pumpAndSettle();
    expect(_taskCount(tester), 2);
    expect(_field(tester, 0).controller!.text, 'Lait');
    expect(_field(tester, 0).focusNode!.hasFocus, isTrue);

    await tester.tap(_task(1));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('checklist-remove-1')));
    await tester.pumpAndSettle();
    expect(_taskCount(tester), 1);
    expect(_field(tester, 0).focusNode!.hasFocus, isTrue);
  });

  testWidgets('CA-S04-6 : glisser une tâche réordonne les lignes', (
    tester,
  ) async {
    final notes = await pumpScreen(
      tester,
      const ChecklistEditorScreen(path: 'l.md', initialText: _list),
      notes: [('l.md', _list)],
    );
    final handle = find.byIcon(Icons.drag_indicator).first;
    final rowHeight = tester.getSize(find.byType(Checkbox).first).height;
    final gesture = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, rowHeight * 0.3));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    await _tapBarButton(tester, 'checklist-save');
    expect(
      notes.notes.single.text,
      _list.replaceFirst(
        '- [ ] Pain\n- [x] Lait\n- [ ] Œufs',
        '- [x] Lait\n- [ ] Œufs\n- [ ] Pain',
      ),
    );
  });

  testWidgets('une liste s\'ouvre depuis sa carte, qui montre titre et cases', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: [('l.md', _list), ('n.md', '---\ntags: [a]\n---\nTexte')],
    );
    for (final text in ['Courses', 'Pain', 'Lait', 'Œufs']) {
      expect(find.text(text), findsOneWidget);
    }
    expect(find.byIcon(Icons.check_box_outline_blank), findsNWidgets(2));
    expect(find.byIcon(Icons.check_box_outlined), findsOneWidget);
    // L'en-tête YAML n'apparaît sur aucune carte.
    expect(find.text('Texte'), findsOneWidget);
    await tester.tap(find.text('Pain'));
    await tester.pumpAndSettle();
    expect(find.byType(ChecklistEditorScreen), findsOneWidget);
    expect(find.text('Courses'), findsOneWidget);
  });

  testWidgets('barre du bas réorganisée comme l\'éditeur de note (demandes '
      'du 19/12/2026) : déplacement à gauche, menu tout à droite, sans bouton '
      'd\'image', (tester) async {
    await pumpScreen(tester, const ChecklistEditorScreen());
    final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
    Rect rect(String key) => tester.getRect(find.byKey(Key(key)));
    final move = rect('checklist-move');
    final menu = rect('checklist-menu');
    expect(move.center.dy, menu.center.dy, reason: 'même barre');
    expect(move.left, lessThan(16));
    expect(menu.right, greaterThan(width - 16));
    expect(find.byTooltip(fr.editorAddImage), findsNothing);
  });

  group('demande du 22/12/2026 : barres d\'action comme dans une note', () {
    testWidgets('CA-S03-1 : masquées à l\'ouverture', (tester) async {
      await pumpScreen(tester, _open);
      expect(_barsVisible(tester), isFalse);
    });

    testWidgets('CA-S03-3 : double tap sous les tâches alterne les barres', (
      tester,
    ) async {
      await pumpScreen(tester, _open);
      await _doubleTapAt(tester, _belowTasks(tester));
      expect(_barsVisible(tester), isTrue);
      await _doubleTapAt(tester, _belowTasks(tester));
      expect(_barsVisible(tester), isFalse);
    });

    testWidgets('double tap entre les champs, dans la marge et à côté du '
        'bouton d\'ajout : alterne aussi', (tester) async {
      await pumpScreen(tester, _open);
      final list = tester.getRect(find.byKey(const Key('checklist-tasks')));
      expect(list.width, editorMaxTextWidth, reason: 'il y a une marge');
      final positions = {
        'bord d\'une ligne':
            tester.getRect(_task(0)).topCenter - const Offset(0, 6),
        'à droite d\'une tâche': Offset(
          list.right - 20,
          tester.getCenter(_task(1)).dy,
        ),
        'marge': Offset(list.left / 2, list.center.dy),
        'ligne du bouton d\'ajout': Offset(
          list.right - 20,
          tester.getCenter(find.byKey(const Key('checklist-add'))).dy,
        ),
      };
      for (final MapEntry(key: name, value: position) in positions.entries) {
        await _doubleTapAt(tester, position);
        expect(_barsVisible(tester), isTrue, reason: name);
        await _doubleTapAt(tester, position);
        expect(_barsVisible(tester), isFalse, reason: name);
      }
    });

    testWidgets('CA-S03-2 : un tap hors des champs affiche les barres, sans '
        'ouvrir le clavier', (tester) async {
      await pumpScreen(tester, _open);
      await _tapAt(tester, _belowTasks(tester));
      expect(_barsVisible(tester), isTrue);
      expect(tester.testTextInput.isVisible, isFalse);
      await _tapAt(tester, _belowTasks(tester));
      expect(_barsVisible(tester), isTrue, reason: 'un tap n\'alterne pas');
    });

    testWidgets('CA-S03-2 : un tap sur le titre, une tâche ou une tâche '
        'cochée affiche les barres', (tester) async {
      for (final field in [
        find.byKey(const Key('checklist-title')),
        _task(0),
        _task(1),
      ]) {
        await tester.pumpWidget(const SizedBox()); // Repart d'un écran neuf.
        await pumpScreen(tester, _open);
        expect(_barsVisible(tester), isFalse);
        await tester.tap(field);
        await tester.pumpAndSettle();
        expect(_barsVisible(tester), isTrue);
      }
    });

    testWidgets('CA-S03-4 : la saisie dans le titre ou une tâche, et la '
        'validation d\'une tâche, masquent les barres', (tester) async {
      await pumpScreen(tester, _open);
      for (final field in [
        find.byKey(const Key('checklist-title')),
        _task(0),
      ]) {
        await _tapAt(tester, _belowTasks(tester));
        expect(_barsVisible(tester), isTrue);
        await tester.enterText(field, 'Riz');
        await tester.pumpAndSettle();
        expect(_barsVisible(tester), isFalse);
      }
      await _tapAt(tester, _belowTasks(tester));
      await tester.showKeyboard(_task(0));
      await _submit(tester);
      expect(_taskCount(tester), 4);
      expect(_barsVisible(tester), isFalse);
    });

    testWidgets('CA-S03-5 : barres masquées, un tap n\'active aucun bouton', (
      tester,
    ) async {
      final notes = await pumpScreen(tester, _open, notes: [('l.md', _list)]);
      for (final key in ['checklist-save', 'checklist-delete']) {
        await _tapAt(tester, tester.getCenter(find.byKey(Key(key))));
        expect(find.byType(ChecklistEditorScreen), findsOneWidget);
        expect(find.byType(AlertDialog), findsNothing);
      }
      expect(notes.notes, hasLength(1));
      expect(_barsVisible(tester), isFalse);
    });

    testWidgets('CA-S03-8 : double tap sur un mot : il est sélectionné, les '
        'barres restent', (tester) async {
      await pumpScreen(tester, _open);
      await _tapAt(tester, _belowTasks(tester));
      await _doubleTapAt(
        tester,
        tester.getTopLeft(_task(0)) + const Offset(10, 10),
      );
      expect(_barsVisible(tester), isTrue);
      expect(_field(tester, 0).controller!.selection.isCollapsed, isFalse);
    });

    testWidgets('cocher une tâche ne change pas les barres et répond sans '
        'attendre un double tap', (tester) async {
      await pumpScreen(tester, _open);
      await tester.tap(find.byKey(const Key('checklist-check-0')));
      await tester.pump();
      expect(_field(tester, 0).readOnly, isTrue);
      expect(_barsVisible(tester), isFalse);
      await tester.tap(find.byKey(const Key('checklist-check-0')));
      await tester.pump();
      expect(_field(tester, 0).readOnly, isFalse, reason: 'deux taps rapides');
      await tester.pumpAndSettle();
      expect(_barsVisible(tester), isFalse);
    });

    testWidgets(
      'CA-7.2-1 : Ctrl + . alterne les barres, même après un clic hors d\'un '
      'champ, et Échap ferme encore la liste',
      (tester) async {
        Future<void> toggle() async {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
          await tester.sendKeyEvent(LogicalKeyboardKey.period);
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
          await tester.pumpAndSettle();
        }

        await pumpScreen(tester, _open);
        await toggle();
        expect(_barsVisible(tester), isTrue);

        await tester.tap(_task(0), kind: PointerDeviceKind.mouse);
        await tester.pumpAndSettle();
        await tester.tapAt(_belowTasks(tester), kind: PointerDeviceKind.mouse);
        await tester.pump(kDoubleTapTimeout);
        await tester.pumpAndSettle();
        expect(_field(tester, 0).focusNode!.hasFocus, isFalse);
        await toggle();
        expect(_barsVisible(tester), isFalse);
        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pumpAndSettle();
        expect(find.byType(ChecklistEditorScreen), findsNothing);
      },
      variant: TargetPlatformVariant.only(TargetPlatform.linux),
    );

    testWidgets('CA-7.2-1 : un lecteur d\'écran peut afficher les barres', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpScreen(tester, _open);
      tester.semantics.tap(find.semantics.byLabel(fr.editorToggleBars));
      await tester.pumpAndSettle();
      expect(_barsVisible(tester), isTrue);
      semantics.dispose();
    });

    testWidgets('une longue liste défile en glissant depuis le bord d\'une '
        'ligne', (tester) async {
      await pumpScreen(
        tester,
        ChecklistEditorScreen(
          path: 'l.md',
          initialText: [for (var i = 0; i < 40; i++) '- [ ] t$i'].join('\n'),
        ),
      );
      final list = tester.getRect(find.byKey(const Key('checklist-tasks')));
      expect(find.byKey(const Key('checklist-add')), findsNothing);
      for (var i = 0; i < 6; i++) {
        await tester.dragFrom(
          Offset(list.right - 20, list.center.dy),
          const Offset(0, -500),
        );
        await tester.pumpAndSettle();
      }
      expect(find.byKey(const Key('checklist-add')), findsOneWidget);
      expect(_barsVisible(tester), isFalse);
    });
  });
}
