import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/device_info.dart';
import '../../app/notes_controller.dart';
import '../../app/settings/app_settings.dart';
import '../../core/github/github_api.dart';
import '../../core/ssh/ssh_key.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/open_page.dart';
import 'sync_github_screen.dart';
import 'sync_manual_screen.dart';
import 'sync_setup_screen.dart';

/// Réglages de la synchronisation (S12), une fois un service relié : adresse
/// configurée, état, clé publique à copier (jamais la clé privée, CA-S12-1),
/// changement d'adresse, dissociation (CA-S12-3) et reconnexion quand l'accès
/// est perdu (D-60).
class SyncSettingsScreen extends StatefulWidget {
  const SyncSettingsScreen({super.key, this.device = currentDeviceInfo});

  final DeviceInfo Function() device;

  @override
  State<SyncSettingsScreen> createState() => _SyncSettingsScreenState();
}

class _SyncSettingsScreenState extends State<SyncSettingsScreen> {
  late final Future<String> _publicKey = NotesScope.read(context).publicKey();
  bool _busy = false;

  Future<void> _disconnect() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.syncDisconnectTitle),
        content: Text(l10n.syncDisconnectDetail),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const Key('sync-confirm-disconnect'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.syncDisconnect),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    // À lire avant la dissociation, qui les oublie.
    final settings = SettingsScope.of(context);
    final keysPage = settings.syncWithGitHub
        ? githubKeysPage(settings.syncAddress ?? '')
        : null;
    final keyTitle = settings.syncKeyTitle;
    setState(() => _busy = true);
    try {
      await NotesScope.read(context).disconnect();
      if (keysPage != null && mounted) {
        await _offerKeyRemoval(keysPage, keyTitle);
      } else {
        messenger.showSnackBar(SnackBar(content: Text(l10n.syncDisconnected)));
      }
      navigator.pop();
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.syncDisconnectFailed)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// Notium n'a plus accès au compte : la personne retire elle-même la clé de
  /// cet appareil, si elle le souhaite (CA-S12-8).
  ///
  /// [keyTitle] est le nom de la clé sur GitHub ; s'il n'est pas connu, elle
  /// est désignée par son empreinte, que GitHub affiche aussi.
  Future<void> _offerKeyRemoval(String keysPage, String? keyTitle) async {
    final device = widget.device();
    final fingerprint = keyTitle == null
        ? await sshFingerprint(await _publicKey)
        : '';
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) {
        final l10n = AppLocalizations.of(context);
        return AlertDialog(
          title: Text(l10n.syncRemoveKeyTitle),
          content: Text(
            keyTitle == null
                ? l10n.syncRemoveKeyUnnamed(fingerprint)
                : l10n.syncRemoveKeyBody(keyTitle),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.syncLater),
            ),
            FilledButton(
              key: const Key('sync-remove-key'),
              onPressed: () async {
                await openPage(context, device, keysPage);
                if (context.mounted) Navigator.of(context).pop();
              },
              child: Text(l10n.syncOpenGitHub),
            ),
          ],
        );
      },
    );
  }

  void _push(Widget screen) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = SettingsScope.of(context);
    final notes = NotesScope.of(context);
    final address = settings.syncAddress;
    final status = switch (notes.syncStatus) {
      SyncStatus.idle => l10n.syncStatusIdle,
      SyncStatus.running => l10n.syncStatusRunning,
      SyncStatus.failed => l10n.syncStatusFailed,
      SyncStatus.conflict => l10n.syncStatusConflict,
      SyncStatus.offline => l10n.syncStatusOffline,
    };
    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsSync)),
      body: ListView(
        children: [
          if (notes.accessLost)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l10n.syncAccessLost,
                    key: const Key('sync-access-lost'),
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  const SizedBox(height: 12),
                  // En configuration manuelle, la réparation se fait chez
                  // l'hébergeur : la clé à y remettre est plus bas.
                  if (settings.syncWithGitHub)
                    FilledButton(
                      key: const Key('sync-reconnect'),
                      onPressed: _busy
                          ? null
                          : () => _push(
                              const SyncGitHubScreen(reconnecting: true),
                            ),
                      child: Text(l10n.syncReconnect),
                    )
                  else
                    Text(
                      l10n.syncAccessLostManual,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                ],
              ),
            ),
          ListTile(
            title: Text(l10n.syncSettingsAddress),
            subtitle: SelectableText(
              address ?? l10n.settingsSyncNotConfigured,
              key: const Key('sync-settings-address'),
              style: const TextStyle(fontFamily: 'AppCode'),
            ),
          ),
          ListTile(
            title: Text(l10n.syncSettingsStatus),
            subtitle: Text(status, key: const Key('sync-settings-status')),
            trailing: IconButton(
              key: const Key('sync-settings-now'),
              tooltip: l10n.syncNow,
              icon: const Icon(Icons.sync),
              onPressed: notes.syncStatus == SyncStatus.running
                  ? null
                  : notes.sync,
            ),
          ),
          ListTile(
            title: Text(l10n.syncSettingsPublicKey),
            subtitle: FutureBuilder(
              future: _publicKey,
              builder: (context, key) {
                if (key.hasError) return Text(l10n.syncKeyUnavailable);
                if (!key.hasData) return const LinearProgressIndicator();
                return SelectableText(
                  key.data!,
                  key: const Key('sync-settings-public-key'),
                  style: const TextStyle(fontFamily: 'AppCode'),
                );
              },
            ),
            trailing: IconButton(
              key: const Key('sync-settings-copy-key'),
              tooltip: l10n.syncCopyKey,
              icon: const Icon(Icons.copy),
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                await Clipboard.setData(ClipboardData(text: await _publicKey));
                messenger.showSnackBar(
                  SnackBar(content: Text(l10n.syncKeyCopied)),
                );
              },
            ),
          ),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton.icon(
                  key: const Key('sync-change-address'),
                  icon: const Icon(Icons.edit_outlined),
                  label: Text(
                    settings.syncWithGitHub
                        ? l10n.syncChangeService
                        : l10n.syncChangeAddress,
                  ),
                  onPressed: _busy
                      ? null
                      : () => _push(
                          settings.syncWithGitHub
                              ? const SyncServiceScreen()
                              : SyncManualScreen(initialAddress: address),
                        ),
                ),
                OutlinedButton.icon(
                  key: const Key('sync-disconnect'),
                  icon: const Icon(Icons.link_off),
                  label: Text(l10n.syncDisconnect),
                  onPressed: _busy ? null : _disconnect,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
