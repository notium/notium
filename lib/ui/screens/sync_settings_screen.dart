import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/settings/app_settings.dart';
import '../../core/ssh/ssh_address.dart';
import '../../l10n/app_localizations.dart';
import 'sync_setup_screen.dart';

/// Réglages de la synchronisation (S12), une fois un service relié : adresse
/// et hébergeur configurés, état, clé publique à copier (jamais la clé
/// privée, CA-S12-1), changement d'adresse et dissociation (CA-S12-3).
class SyncSettingsScreen extends StatefulWidget {
  const SyncSettingsScreen({super.key});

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
    setState(() => _busy = true);
    try {
      await NotesScope.read(context).disconnect();
      messenger.showSnackBar(SnackBar(content: Text(l10n.syncDisconnected)));
      navigator.pop();
    } catch (_) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.syncDisconnectFailed)),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final settings = SettingsScope.of(context);
    final notes = NotesScope.of(context);
    final address = settings.syncAddress;
    final host = SshAddress.tryParse(address ?? '')?.host;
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
          ListTile(
            title: Text(l10n.syncSettingsAddress),
            subtitle: SelectableText(
              address ?? l10n.settingsSyncNotConfigured,
              key: const Key('sync-settings-address'),
              style: const TextStyle(fontFamily: 'AppCode'),
            ),
          ),
          if (host != null)
            ListTile(
              title: Text(l10n.syncSettingsHost),
              subtitle: Text(host, key: const Key('sync-settings-host')),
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
                  label: Text(l10n.syncChangeAddress),
                  onPressed: _busy
                      ? null
                      : () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) =>
                                SyncSetupScreen(initialAddress: address),
                          ),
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
