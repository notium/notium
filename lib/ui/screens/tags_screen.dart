import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';

/// Tags (S09). Liste à brancher sur l'index local.
class TagsScreen extends StatelessWidget {
  const TagsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tagsTitle)),
      drawer: const AppDrawer(),
      body: EmptyState(icon: Icons.label_outline, message: l10n.tagsEmpty),
    );
  }
}
