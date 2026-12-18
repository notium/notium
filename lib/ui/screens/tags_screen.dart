import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import 'notes_list_screen.dart';

/// Tags (S09) : tous les tags trouvés dans les notes, avec leur nombre de
/// notes ; un tap ouvre la liste filtrée.
class TagsScreen extends StatelessWidget {
  const TagsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final tags = NotesScope.of(context).tags;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.tagsTitle)),
      drawer: const AppDrawer(),
      body: AltOpensMenu(
        child: tags.isEmpty
            ? EmptyState(icon: Icons.label_outline, message: l10n.tagsEmpty)
            : ListView(
                children: [
                  for (final MapEntry(key: tag, value: count) in tags.entries)
                    ListTile(
                      key: ValueKey('tag-$tag'),
                      leading: const Icon(Icons.label_outline),
                      title: Text('#$tag'),
                      trailing: Text('$count'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => NotesListScreen(tag: tag),
                        ),
                      ),
                    ),
                ],
              ),
      ),
    );
  }
}
