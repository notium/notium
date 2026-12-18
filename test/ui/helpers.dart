import 'package:flutter/gestures.dart' show kDoubleTapTimeout;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/notium_app.dart';
import 'package:notium/app/routes.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/app/theme.dart';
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
}) async {
  final settings = await AppSettings.load(
    MemoryPreferencesStore({
      'onboardingDone': true,
      if (syncConfigured) 'syncAddress': 'git@example.org:moi/notes.git',
    }),
  );
  final controller = FakeNotesController(settings, notes);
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

/// Tap simple sous le texte de l'éditeur ; attend la fin du délai de double
/// tap pour que le tap simple soit reconnu.
Future<void> tapBelowEditorText(WidgetTester tester) async {
  final area = tester.getRect(find.byKey(const Key('editor-area')));
  await tester.tapAt(Offset(area.center.dx, area.bottom - 20));
  await tester.pump(kDoubleTapTimeout);
  await tester.pumpAndSettle();
}

/// Libellés français.
AppLocalizations get fr => lookupAppLocalizations(const Locale('fr'));
