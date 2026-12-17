import 'package:material_ui/material_ui.dart';

import '../../app/app_version.dart';
import '../../app/routes.dart';
import '../../app/settings/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/app_drawer.dart';
import '../widgets/coming_soon.dart';

/// Réglages (S11). Sans thème clair (D-21), sans préfixes de tags (D-27),
/// sans rapports d'erreurs (D-20).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = SettingsScope.of(context);

    String homeLabel(HomeScreen h) => switch (h) {
      HomeScreen.newNote => l10n.homeScreenNewNote,
      HomeScreen.notes => l10n.homeScreenNotes,
      HomeScreen.folders => l10n.homeScreenFolders,
    };

    Future<void> chooseHome() async {
      final choice = await showDialog<HomeScreen>(
        context: context,
        builder: (context) => SimpleDialog(
          title: Text(l10n.settingsHomeScreen),
          children: [
            RadioGroup<HomeScreen>(
              groupValue: settings.homeScreen,
              onChanged: (h) => Navigator.of(context).pop(h),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final h in HomeScreen.values)
                    RadioListTile<HomeScreen>(
                      key: Key('home-screen-${h.name}'),
                      value: h,
                      title: Text(homeLabel(h)),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
      if (choice != null) await settings.setHomeScreen(choice);
    }

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      drawer: const AppDrawer(),
      body: ListView(
        children: [
          _Section(l10n.settingsDisplay),
          ListTile(
            key: const Key('settings-home-screen'),
            title: Text(l10n.settingsHomeScreen),
            subtitle: Text(homeLabel(settings.homeScreen)),
            onTap: chooseHome,
          ),
          _Section(l10n.settingsNotes),
          ListTile(
            title: Text(l10n.settingsDefaultFolder),
            subtitle: Text(l10n.settingsRootFolder),
            onTap: () => showComingSoon(context),
          ),
          _Section(l10n.settingsAuthor),
          ListTile(
            title: Text(l10n.settingsAuthorName),
            subtitle: const Text(AppSettings.defaultAuthorName),
            onTap: () => showComingSoon(context),
          ),
          ListTile(
            title: Text(l10n.settingsAuthorEmail),
            subtitle: const Text(AppSettings.defaultAuthorEmail),
            onTap: () => showComingSoon(context),
          ),
          _Section(l10n.settingsSync),
          ListTile(
            key: const Key('settings-sync'),
            title: Text(l10n.settingsSync),
            subtitle: Text(
              settings.syncAddress ?? l10n.settingsSyncNotConfigured,
            ),
            onTap: () => Navigator.of(context).pushNamed(Routes.syncSetup),
          ),
          const Divider(),
          ListTile(
            title: Text(l10n.settingsVersion),
            subtitle: const Text(appVersion),
          ),
          ListTile(
            title: Text(l10n.settingsLicenses),
            onTap: () => showLicensePage(
              context: context,
              applicationName: l10n.appTitle,
              applicationVersion: appVersion,
            ),
          ),
          ListTile(
            title: Text(l10n.settingsLogs),
            onTap: () => showComingSoon(context),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.label);

  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Text(
      label,
      style: Theme.of(context).textTheme.titleSmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
      ),
    ),
  );
}
