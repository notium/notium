import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../widgets/empty_state.dart';

/// Assistant de configuration de la synchronisation (S13), à construire
/// après l'essai S1 (Git par SSH).
class SyncSetupScreen extends StatelessWidget {
  const SyncSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.syncSetupTitle)),
      body: EmptyState(
        icon: Icons.cloud_upload_outlined,
        message: l10n.comingSoon,
      ),
    );
  }
}
