import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/routes.dart';
import '../../l10n/app_localizations.dart';

/// Une étape de l'assistant de synchronisation (S13).
class SyncStep extends StatelessWidget {
  const SyncStep({
    super.key,
    required this.number,
    required this.title,
    required this.children,
    this.footer,
  });

  final int number;
  final String title;
  final List<Widget> children;

  /// Reste visible en bas, quelle que soit la longueur de la page.
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final texts = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.syncSetupTitle)),
      // La page ne passe pas sous la barre de navigation du téléphone.
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(l10n.syncStepOf(number), style: texts.bodyMedium),
                        const SizedBox(height: 8),
                        Text(title, style: texts.headlineSmall),
                        const SizedBox(height: 24),
                        ...children,
                      ],
                    ),
                  ),
                ),
                if (footer case final footer?)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: footer,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Fin de l'assistant : retour à la liste des notes, avec l'annonce du
/// résultat. Un conflit se règle ensuite depuis la liste (S14).
void showSynced(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  final conflict = NotesScope.read(context).syncStatus == SyncStatus.conflict;
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(conflict ? l10n.syncConflict : l10n.syncConnected)),
  );
  Navigator.of(context).pushNamedAndRemoveUntil(Routes.notes, (_) => false);
}
