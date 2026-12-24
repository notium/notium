import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../core/git/git_engine.dart';
import '../../core/ssh/ssh_address.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/sync_step.dart';

/// Configuration manuelle de la synchronisation (S13, étape 3) : adresse, clé
/// publique et première synchronisation, chaque action numérotée.
class SyncManualScreen extends StatefulWidget {
  const SyncManualScreen({super.key, this.initialAddress});

  /// Adresse proposée au départ : celle du service déjà relié, pour la
  /// changer ou le reconnecter (S12).
  final String? initialAddress;

  @override
  State<SyncManualScreen> createState() => _SyncManualScreenState();
}

class _SyncManualScreenState extends State<SyncManualScreen> {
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
    final address = SshAddress.tryParse(_address.text);
    setState(() {
      _invalid = address == null;
      _failure = null;
      _busy = address != null;
    });
    if (address == null) return;
    try {
      await NotesScope.read(context).connect(address);
      if (mounted) showSynced(context);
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
    return SyncStep(
      number: 3,
      title: l10n.syncServiceManual,
      children: [
        Text(l10n.syncManualCreate, style: texts.bodyLarge),
        const SizedBox(height: 16),
        Text(l10n.syncManualAddress, style: texts.bodyLarge),
        const SizedBox(height: 12),
        TextField(
          key: const Key('sync-address'),
          controller: _address,
          autocorrect: false,
          keyboardType: TextInputType.url,
          style: texts.bodyMedium?.copyWith(fontFamily: 'AppCode'),
          decoration: InputDecoration(
            labelText: l10n.syncAddressLabel,
            // L'exemple reste visible tant que rien n'est saisi.
            floatingLabelBehavior: FloatingLabelBehavior.always,
            hintText: l10n.syncAddressExample,
            // En gris : en blanc, il passerait pour une adresse déjà saisie.
            hintStyle: texts.bodyMedium?.copyWith(
              fontFamily: 'AppCode',
              color: Colors.white54,
            ),
            errorText: _invalid ? l10n.syncAddressInvalid : null,
            errorMaxLines: 3,
          ),
        ),
        const SizedBox(height: 16),
        Text(l10n.syncManualKey, style: texts.bodyLarge),
        const SizedBox(height: 8),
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
                  // Une seule ligne, qui défile : sinon la hauteur dépend de
                  // la clé (le texte se coupe à ses « / »), et le bouton du
                  // bas peut sortir de l'écran.
                  maxLines: 1,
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
        const SizedBox(height: 8),
        Text(l10n.syncManualConnect, style: texts.bodyLarge),
        const SizedBox(height: 12),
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
          // Détail technique, utile à qui configure lui-même son service.
          Text('$_failure', style: texts.bodySmall),
        ],
      ],
    );
  }
}
