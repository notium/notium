import 'package:material_ui/material_ui.dart';

import '../../app/app_version.dart';
import '../../app/routes.dart';
import '../../app/settings/app_settings.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/app_drawer.dart';
import '../widgets/folder_dialogs.dart';
import 'logs_screen.dart';
import 'sync_settings_screen.dart';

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
      body: AltOpensMenu(
        child: ListView(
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
              key: const Key('settings-default-folder'),
              title: Text(l10n.settingsDefaultFolder),
              subtitle: Text(
                settings.defaultFolder.isEmpty
                    ? l10n.settingsRootFolder
                    : settings.defaultFolder,
              ),
              onTap: () async {
                final folder = await pickFolder(
                  context,
                  current: settings.defaultFolder,
                  title: l10n.settingsDefaultFolder,
                );
                if (folder != null) await settings.setDefaultFolder(folder);
              },
            ),
            _Section(l10n.settingsAuthor),
            ListTile(
              key: const Key('settings-author-name'),
              title: Text(l10n.settingsAuthorName),
              subtitle: Text(settings.authorName),
              onTap: () => _editAuthor(context, settings, email: false),
            ),
            ListTile(
              key: const Key('settings-author-email'),
              title: Text(l10n.settingsAuthorEmail),
              subtitle: Text(settings.authorEmail),
              onTap: () => _editAuthor(context, settings, email: true),
            ),
            _Section(l10n.settingsSync),
            ListTile(
              key: const Key('settings-sync'),
              title: Text(l10n.settingsSync),
              // L'adresse configurée est affichée (bug du 18/12/2026).
              subtitle: Text(switch (settings.syncAddress) {
                final address? => l10n.settingsSyncAddress(address),
                null => l10n.settingsSyncNotConfigured,
              }, key: const Key('settings-sync-address')),
              onTap: () => settings.syncAddress == null
                  ? Navigator.of(context).pushNamed(Routes.syncSetup)
                  : Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const SyncSettingsScreen(),
                      ),
                    ),
            ),
            const Divider(),
            ListTile(
              title: Text(l10n.settingsVersion),
              subtitle: const Text(appVersion),
            ),
            SwitchListTile(
              key: const Key('settings-check-updates'),
              title: Text(l10n.settingsCheckUpdates),
              subtitle: Text(l10n.settingsCheckUpdatesHelp),
              value: settings.checkUpdates,
              onChanged: settings.setCheckUpdates,
            ),
            ListTile(
              title: Text(l10n.settingsLicenses),
              onTap: () => showLicensePage(
                context: context,
                applicationName: appDisplayName(l10n.appTitle),
                applicationVersion: appVersion,
              ),
            ),
            ListTile(
              key: const Key('settings-logs'),
              title: Text(l10n.settingsLogs),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const LogsScreen()),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modifie le nom ou l'adresse de l'auteur des commits (CA-S11-2). Une
/// valeur vide redonne la valeur par défaut.
Future<void> _editAuthor(
  BuildContext context,
  AppSettings settings, {
  required bool email,
}) async {
  final value = await showDialog<String>(
    context: context,
    builder: (_) => _AuthorDialog(
      email: email,
      initial: email ? settings.authorEmail : settings.authorName,
    ),
  );
  if (value == null) return;
  await (email
      ? settings.setAuthor(email: value)
      : settings.setAuthor(name: value));
}

class _AuthorDialog extends StatefulWidget {
  const _AuthorDialog({required this.email, required this.initial});

  final bool email;
  final String initial;

  @override
  State<_AuthorDialog> createState() => _AuthorDialogState();
}

class _AuthorDialogState extends State<_AuthorDialog> {
  late final _value = TextEditingController(text: widget.initial)
    ..selection = TextSelection(
      baseOffset: 0,
      extentOffset: widget.initial.length,
    );
  bool _invalid = false;

  /// Une adresse simple : quelque chose, une arobase, un domaine avec un
  /// point, sans espace.
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  @override
  void dispose() {
    _value.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _value.text.trim();
    if (widget.email && text.isNotEmpty && !_emailPattern.hasMatch(text)) {
      setState(() => _invalid = true);
      return;
    }
    Navigator.of(context).pop(text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(
        widget.email ? l10n.settingsAuthorEmail : l10n.settingsAuthorName,
      ),
      content: TextField(
        key: const Key('settings-author-field'),
        controller: _value,
        autofocus: true,
        autocorrect: false,
        keyboardType: widget.email
            ? TextInputType.emailAddress
            : TextInputType.name,
        decoration: InputDecoration(
          helperText: l10n.settingsAuthorHelp,
          helperMaxLines: 3,
          errorText: _invalid ? l10n.settingsAuthorEmailInvalid : null,
        ),
        onChanged: (_) {
          if (_invalid) setState(() => _invalid = false);
        },
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const Key('settings-author-save'),
          onPressed: _submit,
          child: Text(l10n.settingsSave),
        ),
      ],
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
