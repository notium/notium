// Raccourcis clavier et logo du menu, demandés par Bertrand le 18/12/2026.
import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/ui/screens/checklist_editor_screen.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/folders_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/settings_screen.dart';
import 'package:notium/ui/screens/tags_screen.dart';
import 'package:notium/ui/screens/trash_screen.dart';
import 'package:notium/ui/widgets/app_drawer.dart';

import 'helpers.dart';

final _searchField = find.byKey(const Key('notes-search-field'));

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

bool _drawerOpen(WidgetTester tester) =>
    tester.state<ScaffoldState>(find.byType(Scaffold).last).isDrawerOpen;

/// Ouvre un écran par-dessus celui affiché, comme le ferait l'appli.
Future<void> _open(WidgetTester tester, Widget screen) async {
  final navigator = tester.state<NavigatorState>(find.byType(Navigator));
  unawaited(navigator.push(MaterialPageRoute<void>(builder: (_) => screen)));
  await tester.pumpAndSettle();
}

void main() {
  group('liste des notes', () {
    testWidgets('Ctrl+F ouvre la recherche, curseur dans le champ', (
      tester,
    ) async {
      await pumpScreen(tester, const NotesListScreen());
      expect(_searchField, findsNothing);
      await _press(tester, LogicalKeyboardKey.keyF, control: true);
      expect(_searchField, findsOneWidget);
      expect(
        tester.widget<TextField>(_searchField).focusNode?.hasFocus,
        isTrue,
      );
    });

    testWidgets('Échap vide la recherche et la ferme ; Ctrl+F marche encore '
        'ensuite', (tester) async {
      await pumpScreen(
        tester,
        const NotesListScreen(),
        notes: const [('a.md', 'Pain'), ('b.md', 'Lait')],
      );
      await _press(tester, LogicalKeyboardKey.keyF, control: true);
      await tester.enterText(_searchField, 'pain');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('note-card-b.md')), findsNothing);

      await _press(tester, LogicalKeyboardKey.escape);
      expect(_searchField, findsNothing);
      expect(find.byKey(const ValueKey('note-card-b.md')), findsOneWidget);

      await _press(tester, LogicalKeyboardKey.keyF, control: true);
      expect(_searchField, findsOneWidget);
      expect(tester.widget<TextField>(_searchField).controller?.text, isEmpty);
    });

    testWidgets('la loupe met aussi le curseur dans le champ', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      await tester.tap(find.byTooltip(fr.search));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(_searchField).focusNode?.hasFocus,
        isTrue,
      );
    });

    testWidgets('F5 lance la synchronisation', (tester) async {
      final notes = await pumpScreen(
        tester,
        const NotesListScreen(),
        syncConfigured: true,
      );
      await _press(tester, LogicalKeyboardKey.f5);
      expect(notes.syncCalls, 1);
    });

    testWidgets('F5 ne fait rien sans synchronisation configurée ni hors '
        'connexion', (tester) async {
      final notes = await pumpScreen(tester, const NotesListScreen());
      await _press(tester, LogicalKeyboardKey.f5);
      expect(notes.syncCalls, 0);

      final synced = await pumpScreen(
        tester,
        const NotesListScreen(),
        syncConfigured: true,
      );
      synced.setSyncStatus(SyncStatus.offline);
      await tester.pumpAndSettle();
      await _press(tester, LogicalKeyboardKey.f5);
      expect(synced.syncCalls, 0);
    });

    testWidgets('Ctrl+N crée une note, Ctrl+L une liste', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      await _press(tester, LogicalKeyboardKey.keyN, control: true);
      expect(find.byType(EditorScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsNothing);

      await _press(tester, LogicalKeyboardKey.keyL, control: true);
      expect(find.byType(ChecklistEditorScreen), findsOneWidget);
    });

    testWidgets('Ctrl+Entrée ne crée plus de note (remplacé par Ctrl+N le '
        '18/12/2026)', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      await _press(tester, LogicalKeyboardKey.enter, control: true);
      expect(find.byType(EditorScreen), findsNothing);
    });

    testWidgets('les raccourcis marchent aussi pendant la recherche', (
      tester,
    ) async {
      await pumpScreen(tester, const NotesListScreen());
      await _press(tester, LogicalKeyboardKey.keyF, control: true);
      await _press(tester, LogicalKeyboardKey.keyN, control: true);
      expect(find.byType(EditorScreen), findsOneWidget);
    });
  });

  group('Alt gauche seul ouvre le menu', () {
    for (final (name, screen) in [
      ('liste des notes', const NotesListScreen()),
      ('dossiers', const FoldersScreen()),
      ('tags', const TagsScreen()),
      ('corbeille', const TrashScreen()),
      ('réglages', const SettingsScreen()),
    ]) {
      testWidgets('depuis : $name', (tester) async {
        await pumpScreen(tester, screen);
        expect(_drawerOpen(tester), isFalse);
        await _press(tester, LogicalKeyboardKey.altLeft);
        expect(_drawerOpen(tester), isTrue);
        // Un second appui le referme.
        await _press(tester, LogicalKeyboardKey.altLeft);
        expect(_drawerOpen(tester), isFalse);
      });
    }

    testWidgets('au relâchement seulement', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(_drawerOpen(tester), isFalse);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(_drawerOpen(tester), isTrue);
    });

    testWidgets('pas avec une autre touche (Alt+Tab, Alt+F4)', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      for (final other in [LogicalKeyboardKey.tab, LogicalKeyboardKey.f4]) {
        await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
        await tester.sendKeyEvent(other);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
        await tester.pumpAndSettle();
        expect(_drawerOpen(tester), isFalse, reason: other.keyLabel);
      }
    });

    testWidgets('pas après un passage par une autre fenêtre', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
      await tester.pumpAndSettle();
      expect(_drawerOpen(tester), isFalse);
    });

    testWidgets('ni Alt Gr (Alt droit)', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      await _press(tester, LogicalKeyboardKey.altRight);
      expect(_drawerOpen(tester), isFalse);
    });

    testWidgets('ni depuis un écran sans menu posé par-dessus', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      await _open(tester, const EditorScreen());
      await _press(tester, LogicalKeyboardKey.altLeft);
      expect(find.byType(AppDrawer), findsNothing);
      expect(find.byType(EditorScreen), findsOneWidget);
    });
  });

  group('édition d\'une note', () {
    testWidgets('Échap ferme la note et l\'enregistre', (tester) async {
      final notes = await pumpScreen(tester, const NotesListScreen());
      await _open(tester, const EditorScreen());
      await tester.enterText(find.byType(TextField), 'Du pain');
      await tester.pump();
      await _press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(EditorScreen), findsNothing);
      expect(notes.notes.map((n) => n.text), contains('Du pain'));
    });

    for (final screen in const [EditorScreen(), ChecklistEditorScreen()]) {
      testWidgets('demande du 22/12/2026 : Ctrl+Échap ne ferme plus '
          '${screen is EditorScreen ? 'une note' : 'une liste'}', (
        tester,
      ) async {
        final notes = await pumpScreen(tester, const NotesListScreen());
        await _open(tester, screen);
        await tester.enterText(find.byType(TextField).first, 'Du pain');
        await tester.pump();
        await _press(tester, LogicalKeyboardKey.escape, control: true);
        expect(find.byType(screen.runtimeType), findsOneWidget);
        expect(find.text('Du pain'), findsOneWidget);
        expect(notes.notes, isEmpty);
      });
    }

    testWidgets('Échap ferme aussi une liste', (tester) async {
      await pumpScreen(tester, const NotesListScreen());
      await _open(tester, const ChecklistEditorScreen());
      await _press(tester, LogicalKeyboardKey.escape);
      expect(find.byType(ChecklistEditorScreen), findsNothing);
    });

    testWidgets('demande du 19/12/2026 : plus de mode lecture, Ctrl+Tab ne '
        'bascule plus rien et le texte reste en saisie', (tester) async {
      await pumpScreen(
        tester,
        const EditorScreen(path: 'a.md', initialText: 'Du *pain*'),
        notes: const [('a.md', 'Du *pain*')],
      );
      final field = find.byType(TextField);
      expect(find.byKey(const Key('editor-toggle-mode')), findsNothing);
      await _press(tester, LogicalKeyboardKey.tab, control: true);
      expect(field, findsOneWidget);
      expect(tester.widget<TextField>(field).focusNode?.hasFocus, isTrue);
    });
  });

  testWidgets('le menu montre le logo à gauche du nom de l\'application', (
    tester,
  ) async {
    await pumpScreen(tester, const NotesListScreen());
    await _press(tester, LogicalKeyboardKey.altLeft);
    final logo = find.byKey(const Key('drawer-logo'));
    expect(logo, findsOneWidget);
    expect(tester.widget<Image>(logo).image, isA<AssetImage>());
    expect(
      (tester.widget<Image>(logo).image as AssetImage).assetName,
      drawerLogoAsset,
    );
    final title = find.descendant(
      of: find.byType(AppDrawer),
      matching: find.text(fr.appTitle),
    );
    final logoRect = tester.getRect(logo);
    final titleRect = tester.getRect(title);
    expect(logoRect.right, lessThanOrEqualTo(titleRect.left));
    expect(logoRect.center.dy, closeTo(titleRect.center.dy, 4));
  });
}
