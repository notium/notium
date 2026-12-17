import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../widgets/app_drawer.dart';
import '../widgets/coming_soon.dart';
import '../widgets/empty_state.dart';

/// Dossiers (S07). Arbre et actions à brancher sur la couche des notes.
class FoldersScreen extends StatelessWidget {
  const FoldersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.foldersTitle)),
      drawer: const AppDrawer(),
      body: EmptyState(icon: Icons.folder_outlined, message: l10n.foldersEmpty),
      floatingActionButton: FloatingActionButton(
        tooltip: l10n.foldersTitle,
        onPressed: () => showComingSoon(context),
        child: const Icon(Icons.create_new_folder_outlined),
      ),
    );
  }
}
