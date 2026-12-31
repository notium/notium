// Éditeur de note (S03) : barres masquées, mode lecture.
import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kDoubleTapMinTime;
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

void main() {
  group('EditorBarsController', () {
    test('B-01 : barres masquées à l\'ouverture', () {
      expect(EditorBarsController().barsVisible, isFalse);
    });

    test('B-03, B-04', () {
      final c = EditorBarsController()..toggle();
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

  group('bugs du 31/12/2026, sur Android', () {
    // Sur un téléphone, Android ignore l'ouverture du clavier demandée avant
    // que la fenêtre soit active, puis MainActivity prévient.
    Future<void> windowFocused(WidgetTester tester) async {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'org.notium.notium/window',
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('focused'),
        ),
        (_) {},
      );
      await tester.pumpAndSettle();
    }

    testWidgets('bug 1 (CA-S03-13) : à l\'ouverture après un démarrage à froid, le clavier '
        's\'affiche dès que la fenêtre est active', (tester) async {
      await pumpScreen(tester, const EditorScreen());
      tester.testTextInput.hide(); // Demande ignorée par Android.
      await windowFocused(tester);
      expect(tester.testTextInput.isVisible, isTrue);
      expect(_barsVisible(tester), isFalse);
    });

    testWidgets('bug 1, second essai : une demande ignorée par Android est '
        'répétée jusqu\'à ce que le clavier soit visible', (tester) async {
      addTearDown(tester.view.reset);
      await pumpScreen(tester, const EditorScreen());
      for (var i = 0; i < 2; i++) {
        tester.testTextInput.hide(); // Demande ignorée par Android.
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.testTextInput.isVisible, isTrue);
      }
      // Le clavier est affiché, puis refermé par la personne : il le reste.
      tester.view.viewInsets = const FakeViewPadding(bottom: 600);
      await tester.pump(const Duration(milliseconds: 300));
      tester.view.viewInsets = FakeViewPadding.zero;
      tester.testTextInput.hide();
      await tester.pump(const Duration(seconds: 5));
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('bug 1, second essai : les demandes répétées s\'arrêtent, même '
        'si le clavier ne vient pas', (tester) async {
      await pumpScreen(tester, const EditorScreen());
      await tester.pump(const Duration(seconds: 5));
      tester.testTextInput.hide();
      await tester.pump(const Duration(seconds: 5));
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets(
      'bug 1, second essai : revenir dans l\'application sur une note '
      'vide rouvre le clavier, pas sur une note écrite',
      (tester) async {
        for (final (text, visible) in [('', true), ('bonjour', false)]) {
          await tester.pumpWidget(const SizedBox()); // Repart d'un écran neuf.
          await pumpScreen(tester, EditorScreen(initialText: text));
          await tester.pump(const Duration(seconds: 5));
          for (var i = 0; i < 2; i++) {
            tester.testTextInput.hide();
            await windowFocused(tester);
            expect(tester.testTextInput.isVisible, visible);
          }
        }
      },
    );

    testWidgets('bug 1 : la fenêtre active n\'ouvre pas le clavier si la note '
        'n\'attend pas de saisie', (tester) async {
      await pumpScreen(tester, const EditorScreen());
      tester.widget<TextField>(_text).focusNode!.unfocus();
      await tester.pumpAndSettle();
      expect(tester.testTextInput.isVisible, isFalse);
      await windowFocused(tester);
      expect(tester.testTextInput.isVisible, isFalse);
    });

    testWidgets('bug 2 (CA-S03-2) : un tap sous le texte ouvre le clavier, '
        'même si le curseur est déjà dans la note', (tester) async {
      await pumpScreen(tester, const EditorScreen(initialText: 'bonjour'));
      final field = tester.widget<TextField>(_text);
      tester.testTextInput.hide(); // Refermé par le bouton retour.
      expect(field.focusNode!.hasFocus, isTrue);
      await singleTapAt(tester, _belowText(tester));
      expect(tester.testTextInput.isVisible, isTrue);
      expect(
        field.controller!.selection,
        const TextSelection.collapsed(offset: 'bonjour'.length),
      );
    });

    testWidgets(
      'bug 3 (CA-S03-2) : un tap simple n\'affiche pas les barres, ni '
      'sous le texte ni sur la ligne de texte, et ouvre le clavier',
      (tester) async {
        for (final text in ['', 'bonjour']) {
          await tester.pumpWidget(const SizedBox()); // Repart d'un écran neuf.
          await pumpScreen(tester, EditorScreen(initialText: text));
          for (final position in [
            _belowText(tester),
            tester.getTopLeft(_text) + const Offset(10, 10),
          ]) {
            tester.testTextInput.hide();
            await singleTapAt(tester, position);
            expect(_barsVisible(tester), isFalse);
            expect(tester.testTextInput.isVisible, isTrue);
          }
        }
      },
    );

    testWidgets('bug 3 : un tap simple laisse les barres affichées', (
      tester,
    ) async {
      await pumpScreen(tester, const EditorScreen(initialText: 'bonjour'));
      await showEditorBars(tester);
      await singleTapAt(tester, _belowText(tester));
      await singleTapAt(tester, tester.getCenter(_text));
      expect(_barsVisible(tester), isTrue);
    });

    testWidgets('bug 3 (CA-S03-9) : un double tap sur le texte alterne les '
        'barres et sélectionne toujours le mot', (tester) async {
      await pumpScreen(tester, const EditorScreen(initialText: 'bonjour'));
      final word = tester.getTopLeft(_text) + const Offset(10, 10);
      await doubleTapAt(tester, word);
      expect(_barsVisible(tester), isTrue);
      final selection = tester.widget<TextField>(_text).controller!.selection;
      expect(selection.isCollapsed, isFalse, reason: 'le mot est sélectionné');
      await tester.pump(const Duration(seconds: 1));
      await doubleTapAt(tester, word);
      expect(_barsVisible(tester), isFalse);
    });

    testWidgets('bug 3 : un double tap sur l\'invite d\'une note vide affiche '
        'les barres', (tester) async {
      await pumpScreen(tester, const EditorScreen());
      await doubleTapAt(tester, tester.getCenter(find.text(fr.editorHint)));
      expect(_barsVisible(tester), isTrue);
    });

    testWidgets('bug 3 : deux taps lents, ou rapides mais éloignés, ne sont '
        'pas un double tap', (tester) async {
      await pumpScreen(
        tester,
        EditorScreen(initialText: List.filled(8, 'bonjour').join('\n')),
      );
      final first = tester.getTopLeft(_text) + const Offset(10, 10);
      await singleTapAt(tester, first);
      await singleTapAt(tester, first);
      expect(_barsVisible(tester), isFalse);
      await tester.tapAt(first);
      await tester.pump(kDoubleTapMinTime);
      await singleTapAt(tester, first + const Offset(0, 120));
      expect(_barsVisible(tester), isFalse);
    });

    testWidgets('CA-7.2-1 : un lecteur d\'écran peut afficher les barres', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      await pumpScreen(tester, const EditorScreen());
      tester.semantics.tap(find.semantics.byLabel(fr.editorToggleBars));
      await tester.pumpAndSettle();
      expect(_barsVisible(tester), isTrue);
      semantics.dispose();
    });
  });

  testWidgets('CA-S03-3 : double tap hors du texte alterne les barres', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen());
    await doubleTapAt(tester, _belowText(tester));
    expect(_barsVisible(tester), isTrue);
    await doubleTapAt(tester, _belowText(tester));
    expect(_barsVisible(tester), isFalse);
  });

  testWidgets('CA-S03-4 : la saisie masque les barres en mode zen', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen());
    await showEditorBars(tester);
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
    await showEditorBars(tester);
    await tester.tap(find.byKey(const Key('editor-menu')));
    await tester.pumpAndSettle();
    expect(find.text(fr.editorUndoChanges), findsOneWidget);
    expect(find.byType(CheckedPopupMenuItem<void>), findsNothing);
    expect(
      find.textContaining(RegExp('zen', caseSensitive: false)),
      findsNothing,
    );
  });

  testWidgets(
    'CA-S03-8 : sur PC, double clic sur un mot sans changer les barres, double '
    'clic sous le texte pour les alterner',
    (tester) async {
      await pumpScreen(tester, const EditorScreen(initialText: 'bonjour'));
      const mouse = PointerDeviceKind.mouse;
      final word = tester.getTopLeft(_text) + const Offset(10, 10);
      await doubleTapAt(tester, word, kind: mouse);
      expect(_barsVisible(tester), isFalse);
      final selection = tester.widget<TextField>(_text).controller!.selection;
      expect(selection.isCollapsed, isFalse, reason: 'le mot est sélectionné');

      await doubleTapAt(tester, _belowText(tester), kind: mouse);
      expect(_barsVisible(tester), isTrue);
    },
    variant: TargetPlatformVariant.only(TargetPlatform.linux),
  );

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

  testWidgets('CA-S03-12 (demande du 23/12/2026) : corbeille en haut à gauche, ✓ en haut à '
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

  testWidgets('CA-S03-12 : ✓ enregistre la note et la ferme', (tester) async {
    final notes = await pumpScreen(tester, const EditorScreen());
    await tester.enterText(_text, 'Du pain');
    await showEditorBars(tester);
    await tester.tap(find.byKey(const Key('editor-save')));
    await tester.pumpAndSettle();
    expect(find.byType(EditorScreen), findsNothing);
    expect(notes.notes.single.text, 'Du pain');
  });
}
