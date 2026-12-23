// Réglages (S11, S12, S15), retour de Bertrand du 18/12/2026 : dossier des
// nouvelles notes, auteur, journaux, dissociation de la synchronisation, et
// bug de l'adresse SSH absente des réglages.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/core/log/app_log.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/logs_screen.dart';
import 'package:notium/ui/screens/settings_screen.dart';
import 'package:notium/ui/screens/sync_manual_screen.dart';
import 'package:notium/ui/screens/sync_settings_screen.dart';
import 'package:notium/ui/screens/sync_setup_screen.dart';

import '../fakes.dart';
import 'helpers.dart';

const _address = 'git@example.org:moi/notes.git';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.evaluate().isEmpty) {
    // Élément de liste pas encore construit : faire défiler jusqu'à lui.
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).first,
    );
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('synchronisation', () {
    testWidgets('bug du 18/12/2026 : avec la synchronisation configurée, les '
        'réglages affichent l\'adresse SSH configurée', (tester) async {
      await pumpScreen(tester, const SettingsScreen(), syncConfigured: true);
      expect(find.text(fr.settingsSyncAddress(_address)), findsOneWidget);
      expect(find.text(fr.settingsSyncNotConfigured), findsNothing);

      // Le détail montre l'adresse, et non un assistant vide. L'hébergeur,
      // déjà dans l'adresse, n'est pas répété (Bertrand, 23/12/2026).
      await _tap(tester, find.byKey(const Key('settings-sync')));
      expect(find.byType(SyncSettingsScreen), findsOneWidget);
      expect(find.byType(SyncSetupScreen), findsNothing);
      final shown = tester.widget<SelectableText>(
        find.byKey(const Key('sync-settings-address')),
      );
      expect(shown.data, _address);
      expect(find.text('example.org'), findsNothing);
      expect(find.text(fr.syncStatusIdle), findsOneWidget);
    });

    testWidgets('sans synchronisation, le réglage ouvre l\'assistant', (
      tester,
    ) async {
      await pumpScreen(tester, const SettingsScreen());
      expect(find.text(fr.settingsSyncNotConfigured), findsOneWidget);
      await _tap(tester, find.byKey(const Key('settings-sync')));
      expect(find.byType(SyncSetupScreen), findsOneWidget);
    });

    testWidgets('changer d\'adresse ouvre la configuration manuelle avec '
        'l\'adresse actuelle', (tester) async {
      await pumpScreen(
        tester,
        const SyncSettingsScreen(),
        syncConfigured: true,
      );
      await _tap(tester, find.byKey(const Key('sync-change-address')));
      expect(find.byType(SyncManualScreen), findsOneWidget);
      final field = tester.widget<TextField>(
        find.byKey(const Key('sync-address')),
      );
      expect(field.controller!.text, _address);
    });

    testWidgets('CA-S12-3 : dissocier, après confirmation, revient à « non '
        'configurée » sans toucher aux notes', (tester) async {
      final notes = await pumpScreen(
        tester,
        const SettingsScreen(),
        syncConfigured: true,
        notes: const [('a.md', 'Note gardée')],
      );
      await _tap(tester, find.byKey(const Key('settings-sync')));
      await _tap(tester, find.byKey(const Key('sync-disconnect')));
      expect(find.text(fr.syncDisconnectTitle), findsOneWidget);
      expect(find.text(fr.syncDisconnectDetail), findsOneWidget);
      await _tap(tester, find.byKey(const Key('sync-confirm-disconnect')));

      expect(notes.disconnects, 1);
      expect(notes.syncConfigured, isFalse);
      expect(notes.notes.single.text, 'Note gardée');
      // Retour aux réglages, qui le disent.
      expect(find.byType(SettingsScreen), findsOneWidget);
      expect(find.text(fr.settingsSyncNotConfigured), findsOneWidget);
      expect(find.text(fr.syncDisconnected), findsOneWidget);
    });

    testWidgets('annuler la dissociation ne change rien', (tester) async {
      final notes = await pumpScreen(
        tester,
        const SyncSettingsScreen(),
        syncConfigured: true,
      );
      await _tap(tester, find.byKey(const Key('sync-disconnect')));
      await _tap(tester, find.text('Annuler'));
      expect(notes.disconnects, 0);
      expect(notes.syncConfigured, isTrue);
    });
  });

  group('dossier des nouvelles notes', () {
    testWidgets('choisi parmi les dossiers, il reçoit les nouvelles notes', (
      tester,
    ) async {
      final notes = await pumpScreen(tester, const SettingsScreen());
      await notes.createFolder('Boîte');
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byKey(const Key('settings-default-folder')),
          matching: find.text(fr.settingsRootFolder),
        ),
        findsOneWidget,
      );

      await _tap(tester, find.byKey(const Key('settings-default-folder')));
      await _tap(tester, find.byKey(const ValueKey('pick-folder-Boîte')));
      expect(notes.settings.defaultFolder, 'Boîte');
      expect(
        find.descendant(
          of: find.byKey(const Key('settings-default-folder')),
          matching: find.text('Boîte'),
        ),
        findsOneWidget,
      );

      // Une note créée sans dossier précis y va.
      await tester.pumpWidget(const SizedBox());
      final editor = await pumpScreen(tester, const EditorScreen());
      await editor.settings.setDefaultFolder('Boîte');
      await tester.enterText(find.byType(TextField), 'Nouvelle');
      await tester.pumpAndSettle();
      await tapBelowEditorText(tester);
      await tester.tap(find.byKey(const Key('editor-save')));
      await tester.pumpAndSettle();
      expect(editor.notes.single.path, 'Boîte/note-1.md');
    });
  });

  group('auteur', () {
    Future<FakeNotesController> edit(
      WidgetTester tester,
      String key,
      String value,
    ) async {
      final notes = await pumpScreen(tester, const SettingsScreen());
      await _tap(tester, find.byKey(Key(key)));
      await tester.enterText(
        find.byKey(const Key('settings-author-field')),
        value,
      );
      await _tap(tester, find.byKey(const Key('settings-author-save')));
      return notes;
    }

    testWidgets('CA-S11-2 : par défaut « Notium » et notium@notium.org', (
      tester,
    ) async {
      await pumpScreen(tester, const SettingsScreen());
      expect(find.text('Notium'), findsOneWidget);
      expect(find.text('notium@notium.org'), findsOneWidget);
    });

    testWidgets('le nom se modifie', (tester) async {
      final notes = await edit(tester, 'settings-author-name', 'Bertrand');
      expect(notes.settings.authorName, 'Bertrand');
      expect(find.text('Bertrand'), findsOneWidget);
    });

    testWidgets('l\'adresse se modifie', (tester) async {
      final notes = await edit(
        tester,
        'settings-author-email',
        'moi@example.org',
      );
      expect(notes.settings.authorEmail, 'moi@example.org');
    });

    testWidgets('une adresse invalide est refusée dans le dialogue', (
      tester,
    ) async {
      final notes = await edit(tester, 'settings-author-email', 'pas une');
      expect(find.text(fr.settingsAuthorEmailInvalid), findsOneWidget);
      expect(notes.settings.authorEmail, 'notium@notium.org');
    });

    testWidgets('vide, il redevient la valeur par défaut', (tester) async {
      final notes = await edit(tester, 'settings-author-name', '');
      expect(notes.settings.authorName, 'Notium');
    });
  });

  group('journaux', () {
    testWidgets('le réglage ouvre les journaux, le jour le plus récent '
        'd\'abord', (tester) async {
      final notes = await pumpScreen(tester, const SettingsScreen());
      final log = notes.log as MemoryAppLog;
      log.entries.addAll([
        LogEntry(
          time: DateTime(2026, 12, 17, 9),
          level: 'info',
          event: 'démarrage',
        ),
        LogEntry(
          time: DateTime(2026, 12, 18, 10, 5, 7),
          level: 'info',
          event: 'note créée',
        ),
        LogEntry(
          time: DateTime(2026, 12, 18, 10, 6),
          level: 'error',
          event: 'synchronisation',
          detail: 'GitFailure: hors ligne',
        ),
      ]);
      await _tap(tester, find.byKey(const Key('settings-logs')));
      expect(find.byType(LogsScreen), findsOneWidget);
      expect(find.text(fr.logsPrivacy), findsOneWidget);
      expect(find.text('10:05:07  note créée'), findsOneWidget);
      expect(find.text('GitFailure: hors ligne'), findsOneWidget);
      expect(find.text('09:00:00  démarrage'), findsNothing);

      await _tap(tester, find.byKey(const ValueKey('logs-day-17/12/2026')));
      expect(find.text('09:00:00  démarrage'), findsOneWidget);
      expect(find.text('10:05:07  note créée'), findsNothing);

      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      await _tap(tester, find.byKey(const Key('logs-copy')));
      expect(copied, '09:00:00  INFO  démarrage');
    });

    testWidgets('sans journal, l\'écran le dit', (tester) async {
      await pumpScreen(tester, const LogsScreen());
      expect(find.text(fr.logsNone), findsOneWidget);
    });
  });

  testWidgets('le contrôleur des notes garde un journal en mémoire par '
      'défaut', (tester) async {
    final notes = await pumpScreen(tester, const SettingsScreen());
    expect(notes.log, isA<MemoryAppLog>());
    expect(notes.syncStatus, SyncStatus.idle);
  });
}
