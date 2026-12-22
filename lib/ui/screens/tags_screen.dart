import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../core/notes/names.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import '../widgets/list_search.dart';
import 'notes_list_screen.dart';

/// Tags (S09) : tous les tags trouvés dans les notes, avec leur nombre de
/// notes ; un tap ouvre la liste filtrée. La recherche filtre les noms des
/// tags (demande de Bertrand du 22/12/2026).
class TagsScreen extends StatefulWidget {
  const TagsScreen({super.key});

  @override
  State<TagsScreen> createState() => _TagsScreenState();
}

class _TagsScreenState extends State<TagsScreen> with ListSearch {
  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final all = NotesScope.of(context).tags;
    // Le `#` affiché devant les tags peut aussi être saisi.
    final query = searchQuery.replaceFirst(RegExp('^#+'), '');
    final tags = query.isEmpty
        ? all.entries.toList()
        : filterByName(all.entries, query, (entry) => entry.key);
    return searchScope(
      selecting: false,
      onCancelSelection: () {},
      child: Scaffold(
        appBar: AppBar(
          title: searching
              ? searchField(
                  key: const Key('tags-search-field'),
                  hint: l10n.tagsSearchHint,
                )
              : Text(l10n.tagsTitle),
          actions: [searchButton(context)],
        ),
        drawer: const AppDrawer(),
        onDrawerChanged: onSearchDrawerChanged,
        body: AltOpensMenu(
          child: tags.isEmpty
              ? EmptyState(
                  icon: Icons.label_outline,
                  message: all.isEmpty
                      ? l10n.tagsEmpty
                      : l10n.tagsSearchNoResult,
                )
              : ListView.builder(
                  itemCount: tags.length,
                  itemBuilder: (context, i) {
                    final MapEntry(key: tag, value: count) = tags[i];
                    return ListTile(
                      key: ValueKey('tag-$tag'),
                      leading: const Icon(Icons.label_outline),
                      title: Text('#$tag'),
                      trailing: Text('$count'),
                      onTap: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => NotesListScreen(tag: tag),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
