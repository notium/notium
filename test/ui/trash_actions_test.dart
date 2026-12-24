// Corbeille (S16) : consulter une note supprimée, la restaurer ou la supprimer
// définitivement, seule ou en sélection. Demandé par Bertrand le 18/12/2026.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/trash_screen.dart';
import 'package:notium/ui/widgets/live_markdown_controller.dart';
import 'package:notium/ui/widgets/voice_widgets.dart';

import '../fakes.dart';
import 'helpers.dart';

const _list = '---\ntype: Checklist\ntitle: Courses\n---\n- [ ] Pain\n';

/// La corbeille avec trois notes supprimées.
Future<FakeNotesController> _pumpTrash(WidgetTester tester) async {
  final notes = await pumpScreen(
    tester,
    TrashScreen(now: () => DateTime(2026, 12, 18)),
    notes: [('a.md', 'Note **A**'), ('b.md', 'Note B'), ('l.md', _list)],
  );
  for (final path in ['a.md', 'b.md', 'l.md']) {
    await notes.moveToTrash(path);
  }
  await tester.pumpAndSettle();
  return notes;
}

Finder _tile(String path) => find.byKey(ValueKey('trash-$path'));

Set<String> _paths(List<dynamic> notes) => {for (final n in notes) n.path};

void main() {
  test('une note supprimée à l\'instant a encore 30 jours', () {
    final deleted = DateTime(2026, 12, 18, 10);
    expect(trashDaysLeft(deleted, deleted.add(const Duration(minutes: 1))), 30);
    expect(trashDaysLeft(deleted, deleted.add(const Duration(days: 29))), 1);
    expect(trashDaysLeft(deleted, deleted.add(const Duration(days: 30))), 0);
  });

  testWidgets('une liste supprimée montre son titre, sans l\'en-tête YAML', (
    tester,
  ) async {
    await _pumpTrash(tester);
    expect(
      find.descendant(of: _tile('l.md'), matching: find.text('Courses')),
      findsOneWidget,
    );
    expect(find.text('---'), findsNothing);
  });

  testWidgets('un tap ouvre la note en lecture ; Restaurer la remet en place', (
    tester,
  ) async {
    final notes = await _pumpTrash(tester);
    await tester.tap(_tile('a.md'));
    await tester.pumpAndSettle();
    expect(find.byType(TrashNoteScreen), findsOneWidget);
    expect(find.byKey(const Key('trash-note-text')), findsOneWidget);

    await tester.tap(find.byKey(const Key('trash-note-restore')));
    await tester.pumpAndSettle();
    expect(find.byType(TrashNoteScreen), findsNothing);
    expect(find.text(fr.trashRestored(1)), findsOneWidget);
    expect(_paths(notes.notes), {'a.md'});
    expect(_paths(notes.trash), {'b.md', 'l.md'});
  });

  testWidgets(
    'supprimer définitivement depuis la lecture demande confirmation',
    (tester) async {
      final notes = await _pumpTrash(tester);
      await tester.tap(_tile('b.md'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('trash-note-delete-forever')));
      await tester.pumpAndSettle();
      expect(find.text(fr.trashDeleteForeverConfirm(1)), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextButton),
        ),
      );
      await tester.pumpAndSettle();
      expect(_paths(notes.trash), contains('b.md'));
      expect(find.byType(TrashNoteScreen), findsOneWidget);

      await tester.tap(find.byKey(const Key('trash-note-delete-forever')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('trash-confirm-delete')));
      await tester.pumpAndSettle();
      expect(find.byType(TrashNoteScreen), findsNothing);
      expect(_paths(notes.trash), {'a.md', 'l.md'});
      expect(_paths(notes.notes), isEmpty);
    },
  );

  testWidgets('appui long puis tap : restaurer plusieurs notes', (
    tester,
  ) async {
    final notes = await _pumpTrash(tester);
    await tester.longPress(_tile('a.md'));
    await tester.pumpAndSettle();
    expect(find.text(fr.trashSelected(1)), findsOneWidget);

    // En sélection, un tap sélectionne au lieu d'ouvrir.
    await tester.tap(_tile('l.md'));
    await tester.pumpAndSettle();
    expect(find.byType(TrashNoteScreen), findsNothing);
    expect(find.text(fr.trashSelected(2)), findsOneWidget);

    await tester.tap(find.byKey(const Key('trash-restore')));
    await tester.pumpAndSettle();
    expect(_paths(notes.notes), {'a.md', 'l.md'});
    expect(_paths(notes.trash), {'b.md'});
    expect(find.text(fr.trashTitle), findsOneWidget); // Sélection terminée.
  });

  testWidgets(
    'clic droit sur PC : supprimer définitivement, avec confirmation',
    (tester) async {
      final notes = await _pumpTrash(tester);
      for (final path in ['a.md', 'b.md']) {
        await tester.tap(_tile(path), buttons: kSecondaryMouseButton);
        await tester.pumpAndSettle();
      }
      expect(find.text(fr.trashSelected(2)), findsOneWidget);

      await tester.tap(find.byKey(const Key('trash-delete-forever')));
      await tester.pumpAndSettle();
      expect(find.text(fr.trashDeleteForeverConfirm(2)), findsOneWidget);
      await tester.tap(find.byKey(const Key('trash-confirm-delete')));
      await tester.pumpAndSettle();
      expect(_paths(notes.trash), {'l.md'});
      expect(find.text(fr.trashDeleted(2)), findsOneWidget);
    },
  );

  // Bug signalé le 18/12/2026 : un troisième bouton (« Tout sélectionner »)
  // apparaissait en sélection ; seuls Restaurer et Supprimer définitivement
  // doivent rester.
  testWidgets('bug du 18/12/2026 : la sélection n\'a que deux actions', (
    tester,
  ) async {
    await _pumpTrash(tester);
    await tester.longPress(_tile('b.md'));
    await tester.pumpAndSettle();
    final actions = tester.widget<AppBar>(find.byType(AppBar)).actions!;
    expect(
      [for (final a in actions) a.key],
      [const Key('trash-restore'), const Key('trash-delete-forever')],
    );
    expect(find.byKey(const Key('trash-select-all')), findsNothing);
  });

  testWidgets('annuler la sélection revient à la corbeille', (tester) async {
    final notes = await _pumpTrash(tester);
    await tester.longPress(_tile('b.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('trash-cancel-selection')));
    await tester.pumpAndSettle();
    expect(find.text(fr.trashTitle), findsOneWidget);
    expect(notes.trash, hasLength(3));
  });

  testWidgets('un échec est signalé et ne quitte pas la sélection', (
    tester,
  ) async {
    final notes = await _pumpTrash(tester);
    notes.failing = true;
    await tester.longPress(_tile('a.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('trash-restore')));
    await tester.pumpAndSettle();
    expect(find.text(fr.trashActionFailed), findsOneWidget);
    expect(find.text(fr.trashSelected(1)), findsOneWidget);
  });

  testWidgets('bug du 24/12/2026 : une note de la corbeille s\'affiche avec '
      'son rendu, pas en texte brut', (tester) async {
    final dir = Directory.systemTemp.createTempSync('notium_trash_voice');
    addTearDown(() => dir.deleteSync(recursive: true));
    File('${dir.path}/.notium_voice/2026/12/24/a.ogg')
      ..createSync(recursive: true)
      ..writeAsStringSync('x');
    const text =
        '# Titre\n\nMot **gras**\nsuite\n\n- [ ] Pain\n\n'
        '{{Voice}}({{notium_voice}}/2026/12/24/a.ogg)\n';
    final notes = await pumpScreen(
      tester,
      const TrashScreen(),
      notes: [('v.md', text)],
    );
    notes.voiceRoot = dir;
    await notes.moveToTrash('v.md');
    await tester.pumpAndSettle();
    await tester.tap(_tile('v.md'));
    await tester.pumpAndSettle();

    void expectRendered() {
      expect(find.byType(VoicePlayerTile), findsOneWidget);
      expect(find.byType(TaskCheckbox), findsOneWidget);
      final field = find.byKey(const Key('trash-note-text'));
      final shown = StringBuffer();
      tester
          .state<EditableTextState>(
            find.descendant(of: field, matching: find.byType(EditableText)),
          )
          .renderEditable
          .text!
          .visitChildren((span) {
            // Les marques masquées sont écrites en caractères minuscules.
            if (span is TextSpan &&
                span.style?.fontSize != LiveMarkdownController.hiddenFontSize) {
              shown.write(span.text ?? '');
            }
            return true;
          });
      expect('$shown', contains('Titre'));
      expect('$shown', contains('gras'));
      for (final mark in ['# ', '**', '[ ]', '{{Voice}}']) {
        expect('$shown', isNot(contains(mark)));
      }
    }

    expectRendered();
    // Un clic dans le texte ne montre pas les marques et n'ouvre pas la
    // saisie.
    await tester.tapAt(
      tester.getTopLeft(find.byKey(const Key('trash-note-text'))) +
          const Offset(20, 10),
    );
    await tester.pumpAndSettle();
    expectRendered();
    expect(tester.testTextInput.isVisible, isFalse);
  });

  testWidgets('une note supprimée montre ses images en lecture', (
    tester,
  ) async {
    final dir = Directory.systemTemp.createTempSync('notium_trash_img');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/.notium_img/2026/12/photo.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(_png);
    final notes = await pumpScreen(
      tester,
      const TrashScreen(),
      notes: [('i.md', 'Photo\n![Image]({{notium_img}}/2026/12/photo.png)\n')],
    );
    notes.imageRoot = dir;
    await notes.moveToTrash('i.md');
    await tester.pumpAndSettle();
    await tester.tap(_tile('i.md'));
    await tester.pumpAndSettle();
    expect(find.byKey(ValueKey('trash-image-${file.path}')), findsOneWidget);
    expect(find.text(fr.imageNotFound), findsNothing);
  });
}

/// Image PNG de 1 × 1 pixel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);
