import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../l10n/app_localizations.dart';
import 'coming_soon.dart';

/// Menu latéral (S10).
class AppDrawer extends StatelessWidget {
  const AppDrawer({super.key});

  @override
  Widget build(BuildContext context) {
    // L'entrée de configuration n'apparaît que si aucun service de
    // synchronisation n'est configuré (CA-S10-1). L'état est lu ici, et non
    // passé par l'écran, pour être le même depuis tous les écrans.
    final syncConfigured = NotesScope.of(context).syncConfigured;
    final l10n = AppLocalizations.of(context);
    final current = ModalRoute.of(context)?.settings.name;

    Widget entry(IconData icon, String label, String route) => ListTile(
      leading: Icon(icon),
      title: Text(label),
      selected: current == route,
      onTap: () {
        Navigator.of(context).pop();
        if (current != route) {
          Navigator.of(context).pushReplacementNamed(route);
        }
      },
    );

    return Drawer(
      child: SafeArea(
        child: ListView(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: Text(
                l10n.appTitle,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            if (!syncConfigured)
              ListTile(
                key: const Key('drawer-setup-sync'),
                leading: const Badge(
                  backgroundColor: Colors.red,
                  smallSize: 8,
                  child: Icon(Icons.cloud_upload_outlined),
                ),
                title: Text(l10n.drawerSetupSync),
                onTap: () {
                  Navigator.of(context).pop();
                  Navigator.of(context).pushNamed(Routes.syncSetup);
                },
              ),
            entry(Icons.notes, l10n.notesTitle, Routes.notes),
            entry(Icons.folder_outlined, l10n.foldersTitle, Routes.folders),
            entry(Icons.label_outline, l10n.tagsTitle, Routes.tags),
            entry(Icons.delete_outline, l10n.trashTitle, Routes.trash),
            const Divider(color: NotiumColors.selection),
            ListTile(
              leading: const Icon(Icons.bug_report_outlined),
              title: Text(l10n.drawerReportProblem),
              // E-mail pré-rempli via url_launcher, à brancher (S10).
              onTap: () => showComingSoon(context),
            ),
            entry(Icons.settings_outlined, l10n.settingsTitle, Routes.settings),
          ],
        ),
      ),
    );
  }
}
