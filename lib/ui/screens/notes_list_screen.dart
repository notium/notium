import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/app_drawer.dart';
import '../widgets/coming_soon.dart';
import '../widgets/empty_state.dart';

/// Nombre de colonnes de la grille selon la largeur (§7.1).
int notesGridColumns(double width) => switch (width) {
  < 600 => 2,
  < 900 => 3,
  < 1200 => 4,
  _ => 5,
};

/// Liste des notes en grille (S05). Les cartes seront alimentées par
/// l'index local ; tant qu'il n'existe pas, la liste est vide.
class NotesListScreen extends StatefulWidget {
  const NotesListScreen({super.key, this.syncConfigured = false});

  /// Le bouton de synchronisation n'apparaît qu'avec un service distant
  /// configuré (CA-S05-2).
  final bool syncConfigured;

  @override
  State<NotesListScreen> createState() => _NotesListScreenState();
}

class _NotesListScreenState extends State<NotesListScreen> {
  bool _searching = false;
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _toggleSearch() => setState(() {
    _searching = !_searching;
    if (!_searching) _query.clear();
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                key: const Key('notes-search-field'),
                controller: _query,
                autofocus: true,
                decoration: InputDecoration.collapsed(
                  hintText: l10n.searchHint,
                ),
              )
            : Text(l10n.notesTitle),
        actions: [
          if (widget.syncConfigured)
            IconButton(
              key: const Key('notes-sync'),
              icon: const Icon(Icons.sync),
              onPressed: () => showComingSoon(context),
            ),
          IconButton(
            tooltip: l10n.search,
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: _toggleSearch,
          ),
        ],
      ),
      drawer: AppDrawer(syncConfigured: widget.syncConfigured),
      body: EmptyState(icon: Icons.edit_note, message: l10n.notesEmpty),
      floatingActionButton: FloatingActionButton(
        key: const Key('notes-new'),
        tooltip: l10n.notesNew,
        onPressed: () => Navigator.of(context).pushNamed(Routes.newNote),
        child: const Icon(Icons.add),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endContained,
      bottomNavigationBar: BottomAppBar(
        child: Row(
          children: [
            IconButton(
              tooltip: l10n.notesNewChecklist,
              icon: const Icon(Icons.checklist),
              onPressed: () => showComingSoon(context),
            ),
          ],
        ),
      ),
    );
  }
}
