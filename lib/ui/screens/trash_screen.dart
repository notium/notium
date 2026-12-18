import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';

/// Corbeille (S16). Liste, restauration et purge à brancher (§8.1).
class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.trashTitle)),
      drawer: const AppDrawer(),
      body: EmptyState(icon: Icons.delete_outline, message: l10n.trashEmpty),
    );
  }
}
