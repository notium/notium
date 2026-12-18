import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/routes.dart';
import '../../core/git/git_engine.dart';
import '../../core/ssh/ssh_address.dart';
import '../../l10n/app_localizations.dart';

/// Assistant de configuration de la synchronisation (S13), réduit pour le
/// prototype à une page : adresse, clé publique, première synchronisation.
class SyncSetupScreen extends StatefulWidget {
  const SyncSetupScreen({super.key, this.initialAddress});

  /// Adresse proposée au départ : celle du service déjà relié, pour la
  /// changer (S12).
  final String? initialAddress;

  @override
  State<SyncSetupScreen> createState() => _SyncSetupScreenState();
}

class _SyncSetupScreenState extends State<SyncSetupScreen> {
  late final _address = TextEditingController(text: widget.initialAddress);
  late final Future<String> _publicKey = NotesScope.read(context).publicKey();
  bool _invalid = false;
  bool _busy = false;
  Object? _failure;

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final l10n = AppLocalizations.of(context);
    final address = SshAddress.tryParse(_address.text);
    setState(() {
      _invalid = address == null;
      _failure = null;
      _busy = address != null;
    });
    if (address == null) return;
    try {
      await NotesScope.read(context).connect(address);
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(l10n.syncConnected)));
      Navigator.of(context).pushNamedAndRemoveUntil(Routes.notes, (_) => false);
    } catch (error) {
      // La saisie reste en place pour réessayer (CA-S13-2).
      if (mounted) setState(() => _failure = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final texts = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.syncSetupTitle)),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(l10n.syncStepRepository, style: texts.bodyLarge),
          const SizedBox(height: 12),
          TextField(
            key: const Key('sync-address'),
            controller: _address,
            autocorrect: false,
            keyboardType: TextInputType.url,
            decoration: InputDecoration(
              labelText: l10n.syncAddressLabel,
              hintText: 'git@github.com:nom/notes.git',
              errorText: _invalid ? l10n.syncAddressInvalid : null,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 32),
          Text(l10n.syncStepKey, style: texts.bodyLarge),
          const SizedBox(height: 12),
          FutureBuilder(
            future: _publicKey,
            builder: (context, key) {
              if (key.hasError) return Text(l10n.syncKeyUnavailable);
              if (!key.hasData) return const LinearProgressIndicator();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(
                    key.data!,
                    key: const Key('sync-public-key'),
                    style: const TextStyle(fontFamily: 'AppCode'),
                  ),
                  TextButton.icon(
                    icon: const Icon(Icons.copy),
                    label: Text(l10n.syncCopyKey),
                    onPressed: () =>
                        Clipboard.setData(ClipboardData(text: key.data!)),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 32),
          FilledButton(
            key: const Key('sync-connect'),
            onPressed: _busy ? null : _connect,
            child: _busy
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.syncConnect),
          ),
          if (_failure != null) ...[
            const SizedBox(height: 16),
            Text(
              _failure is UnsupportedRemoteFormat
                  ? l10n.syncUnsupportedFormat
                  : l10n.syncConnectFailed,
              key: const Key('sync-failure'),
            ),
            // Détail technique, utile pendant les essais.
            Text('$_failure', style: texts.bodySmall),
          ],
        ],
      ),
    );
  }
}
