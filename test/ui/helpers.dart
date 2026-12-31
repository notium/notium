import 'package:flutter/gestures.dart'
    show PointerDeviceKind, kDoubleTapMinTime, kDoubleTapTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/core/ssh/ssh_key.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/notium_app.dart';
import 'package:notium/app/routes.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/app/theme.dart';
import 'package:notium/ui/widgets/fading_bar.dart';
import 'package:notium/ui/widgets/live_markdown_controller.dart';
import 'package:notium/l10n/app_localizations.dart';

import '../fakes.dart';

/// Lance l'application complète avec des réglages en mémoire.
Future<(AppSettings, MemoryPreferencesStore)> pumpNotium(
  WidgetTester tester, {
  Map<String, Object?>? prefs,
}) async {
  final store = MemoryPreferencesStore(prefs);
  final settings = await AppSettings.load(store);
  await tester.pumpWidget(
    NotiumApp(
      key: UniqueKey(),
      settings: settings,
      notes: FakeNotesController(settings),
    ),
  );
  await tester.pumpAndSettle();
  return (settings, store);
}

/// Affiche un seul écran, en français, avec les routes de l'application.
///
/// Rend le contrôleur des notes, en mémoire.
Future<FakeNotesController> pumpScreen(
  WidgetTester tester,
  Widget screen, {
  bool syncConfigured = false,
  List<(String, String)> notes = const [],
  SshKeyPair? keys,
}) async {
  final settings = await AppSettings.load(
    MemoryPreferencesStore({
      'onboardingDone': true,
      if (syncConfigured) 'syncAddress': 'git@example.org:moi/notes.git',
    }),
  );
  final controller = FakeNotesController(settings, notes, keys);
  await tester.pumpWidget(
    SettingsScope(
      settings: settings,
      child: NotesScope(
        notes: controller,
        child: MaterialApp(
          theme: buildNotiumTheme(),
          locale: const Locale('fr'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routes: Routes.table,
          home: screen,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

/// Affiche les barres de l'éditeur par un double tap sous le texte (B-03), si
/// elles ne sont pas déjà visibles.
Future<void> showEditorBars(WidgetTester tester) async {
  final bar = find.byKey(const Key('editor-top-bar'));
  if (tester.widget<FadingBar>(bar).visible) return;
  final area = tester.getRect(find.byKey(const Key('editor-area')));
  await doubleTapAt(tester, Offset(area.center.dx, area.bottom - 20));
}

/// Double tap à [position].
Future<void> doubleTapAt(
  WidgetTester tester,
  Offset position, {
  PointerDeviceKind kind = PointerDeviceKind.touch,
}) async {
  await tester.tapAt(position, kind: kind);
  await tester.pump(kDoubleTapMinTime);
  await tester.tapAt(position, kind: kind);
  await tester.pumpAndSettle();
}

/// Tap simple à [position] ; attend la fin du délai de double tap pour que le
/// tap simple soit reconnu.
Future<void> singleTapAt(WidgetTester tester, Offset position) async {
  await tester.tapAt(position);
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
}

/// Le menu ⋮ [menuKey], barres visibles, propose-t-il d'annuler des
/// modifications ? Le menu est refermé ensuite.
Future<bool> canUndoChanges(WidgetTester tester, String menuKey) async {
  await tester.tap(find.byKey(Key(menuKey)));
  await tester.pumpAndSettle();
  final item = tester.widget<PopupMenuItem<void>>(
    find.ancestor(
      of: find.text(fr.editorUndoChanges),
      matching: find.byType(PopupMenuItem<void>),
    ),
  );
  await tester.tapAt(Offset.zero);
  await tester.pumpAndSettle();
  return item.enabled;
}

/// CA-S03-12 : dans la barre du haut [barKey], la corbeille est
/// tout à gauche, le bouton ✓ tout à droite, et il n'y a pas de croix.
void expectTopBarLayout(
  WidgetTester tester, {
  required String barKey,
  required String deleteKey,
  required String saveKey,
}) {
  final width = tester.view.physicalSize.width / tester.view.devicePixelRatio;
  final delete = find.byKey(Key(deleteKey));
  final save = find.byKey(Key(saveKey));
  expect(tester.getRect(delete).left, lessThan(16));
  expect(tester.getRect(save).right, greaterThan(width - 16));
  expect(tester.getCenter(delete).dy, tester.getCenter(save).dy);
  expect(
    find.descendant(of: delete, matching: find.byIcon(Icons.delete_outline)),
    findsOneWidget,
  );
  expect(
    find.descendant(of: save, matching: find.byIcon(Icons.check)),
    findsOneWidget,
  );
  expect(
    find.descendant(
      of: find.byKey(Key(barKey)),
      matching: find.byIcon(Icons.close),
    ),
    findsNothing,
  );
}

/// Libellés français.
AppLocalizations get fr => lookupAppLocalizations(const Locale('fr'));

/// Morceaux de texte affichés par l'éditeur de note (rendu en direct),
/// marques masquées exclues ; un objet inséré (image, lecteur, filet) compte
/// pour le caractère U+FFFC.
List<InlineSpan> editorShownSpans(WidgetTester tester) {
  final state = tester.state<EditableTextState>(
    find.descendant(
      of: find.byKey(const Key('editor-text')),
      matching: find.byType(EditableText),
    ),
  );
  final spans = <InlineSpan>[];
  state.renderEditable.text!.visitChildren((span) {
    if (span is WidgetSpan) spans.add(span);
    if (span is TextSpan &&
        (span.text ?? '').isNotEmpty &&
        (span.style?.fontSize ?? 1) > LiveMarkdownController.hiddenFontSize) {
      spans.add(span);
    }
    return true;
  });
  return spans;
}

/// Texte affiché par l'éditeur de note (voir [editorShownSpans]).
String editorShownText(WidgetTester tester) => [
  for (final span in editorShownSpans(tester))
    span is TextSpan ? span.text! : '\uFFFC',
].join();

/// Style du morceau affiché [text] dans l'éditeur de note (espaces et saut
/// de ligne autour ignorés).
TextStyle editorStyleOf(WidgetTester tester, String text) =>
    editorShownSpans(tester)
        .whereType<TextSpan>()
        .firstWhere((s) => s.text!.trim() == text.trim())
        .style!;
