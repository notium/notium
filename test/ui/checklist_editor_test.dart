// Éditeur de liste de tâches (S04), demandé par Bertrand le 17/12/2026 sur
// les principes de notium-v1 (D-23).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/core/notes/checklist.dart';
import 'package:notium/ui/screens/checklist_editor_screen.dart';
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
    await tester.tap(find.byKey(const Key('checklist-save')));
    await tester.pumpAndSettle();

    final text = notes.notes.single.text;
    expect(
      text,
      '---\ntype: Checklist\ntitle: Marché\n---\n- [ ] Pommes\n- [ ] Poires',
    );
    expect(isChecklistNote(text), isTrue);
  });

  testWidgets('une liste neuve laissée vide n\'est pas créée', (tester) async {
    final notes = await pumpScreen(tester, const ChecklistEditorScreen());
    expect(find.byKey(const Key('checklist-close')), findsOneWidget);
    await tester.tap(find.byKey(const Key('checklist-close')));
    await tester.pumpAndSettle();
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
    expect(find.byKey(const Key('checklist-save')), findsOneWidget);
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
    await tester.tap(find.byKey(const Key('checklist-save')));
    await tester.pumpAndSettle();
    expect(
      notes.notes.single.text,
      _list.replaceFirst('- [ ] Œufs', '- [x] Œufs'),
    );
  });

  testWidgets('CA-S04-1 : ouvrir et fermer sans modifier n\'enregistre rien', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const ChecklistEditorScreen(path: 'l.md', initialText: _list),
    );
    expect(find.byKey(const Key('checklist-close')), findsOneWidget);
    expect(find.byKey(const Key('checklist-save')), findsNothing);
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
    await tester.tap(find.byKey(const Key('checklist-save')));
    await tester.pumpAndSettle();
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
}
