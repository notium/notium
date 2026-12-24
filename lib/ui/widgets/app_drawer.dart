import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../app/app_version.dart';
import '../../app/device_info.dart';
import '../../app/notes_controller.dart';
import '../../app/routes.dart';
import '../../app/settings/app_settings.dart';
import '../../app/theme.dart';
import '../../app/update_check.dart';
import '../../core/updates/version_number.dart';
import '../../l10n/app_localizations.dart';
import 'open_page.dart';

/// Logo affiché à gauche du nom de l'application dans le menu.
const drawerLogoAsset = 'logos/linux/linux-app-icon_128x128.png';

/// Logo de Notium dev, vague #303030 sur fond #D9A33A (demandes de Bertrand
/// du 19/12/2026 et du 21/12/2026).
const drawerDevLogoAsset = 'logos/linux-dev/linux-app-icon_128x128.png';

/// Logo du menu pour le canal [channel] de la construction.
String drawerLogoFor({String channel = appChannel}) =>
    channel == 'dev' ? drawerDevLogoAsset : drawerLogoAsset;

/// Menu latéral (S10).
class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    this.device = currentDeviceInfo,
    this.installed = publishedVersion,
  });

  final DeviceInfo Function() device;
  final VersionNumber? Function() installed;

  @override
  Widget build(BuildContext context) {
    // L'entrée de configuration n'apparaît que si aucun service de
    // synchronisation n'est configuré (CA-S10-1). L'état est lu ici, et non
    // passé par l'écran, pour être le même depuis tous les écrans.
    final syncConfigured = NotesScope.of(context).syncConfigured;
    final l10n = AppLocalizations.of(context);
    final current = ModalRoute.of(context)?.settings.name;
    final notice = updateNotice(SettingsScope.of(context), installed());
    final noticeColor = Theme.of(context).colorScheme.onSurface
        .withValues(alpha: 0.7);

    Widget entry(IconData icon, String label, String route) => ListTile(
      leading: Icon(icon),
      // L'entrée de l'écran affiché est en gras (demande de Bertrand du
      // 19/12/2026).
      title: Text(
        label,
        style: current == route
            ? const TextStyle(fontWeight: FontWeight.bold)
            : null,
      ),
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
        child: Column(
          children: [
            Expanded(
              child: ListView(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                    // Logo à gauche du nom (demande de Bertrand du 18/12/2026).
                    child: Row(
                      children: [
                        Image.asset(
                          drawerLogoFor(),
                          key: const Key('drawer-logo'),
                          width: 40,
                          height: 40,
                          excludeFromSemantics: true,
                        ),
                        const SizedBox(width: 12),
                        Text(
                          appDisplayName(l10n.appTitle),
                          style: Theme.of(context).textTheme.headlineMedium,
                        ),
                      ],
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
                  entry(
                    Icons.folder_outlined,
                    l10n.foldersTitle,
                    Routes.folders,
                  ),
                  entry(Icons.label_outline, l10n.tagsTitle, Routes.tags),
                  entry(Icons.delete_outline, l10n.trashTitle, Routes.trash),
                  const Divider(color: NotiumColors.selection),
                  entry(
                    Icons.settings_outlined,
                    l10n.settingsTitle,
                    Routes.settings,
                  ),
                ],
              ),
            ),
            // Discret, tout en bas, sans pastille (D-62).
            if (notice != null)
              ListTile(
                key: const Key('drawer-update'),
                dense: true,
                title: Row(
                  children: [
                    Flexible(
                      child: Text(switch (notice) {
                        UpdateAvailable(:final version) =>
                          l10n.drawerUpdateAvailable('$version'),
                        UpdateCheckFailing() => l10n.drawerUpdateCheckFailed,
                      }, style: TextStyle(color: noticeColor)),
                    ),
                    const SizedBox(width: 6),
                    // Montre que la ligne ouvre une page dans le navigateur.
                    Icon(Icons.open_in_new, size: 16, color: noticeColor),
                  ],
                ),
                onTap: () {
                  final url = switch (notice) {
                    UpdateAvailable() => downloadPage(l10n.localeName),
                    UpdateCheckFailing() => releasesPage,
                  };
                  Navigator.of(context).pop();
                  unawaited(openPage(context, device(), url));
                },
              ),
          ],
        ),
      ),
    );
  }
}
