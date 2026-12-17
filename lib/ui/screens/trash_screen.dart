import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../core/notes/note_store.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';

/// Durée de conservation dans la corbeille avant la purge (§8.1).
const trashRetention = Duration(days: 30);

/// Jours restants avant la purge d'une note supprimée le [deleted].
int trashDaysLeft(DateTime deleted, DateTime now) {
  final left = trashRetention - now.difference(deleted);
  return left.isNegative ? 0 : left.inDays;
}

/// Corbeille (S16) : notes supprimées, avec la date de suppression et les
/// jours restants avant la purge. Restaurer et supprimer définitivement
/// restent à brancher (§8.1).
class TrashScreen extends StatelessWidget {
  const TrashScreen({super.key, this.now});

  /// Horloge, pour les tests.
  final DateTime Function()? now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final trash = NotesScope.of(context).trash;
    return Scaffold(
      appBar: AppBar(title: Text(l10n.trashTitle)),
      drawer: const AppDrawer(),
      body: trash.isEmpty
          ? EmptyState(icon: Icons.delete_outline, message: l10n.trashEmpty)
          : ListView.builder(
              itemCount: trash.length,
              itemBuilder: (context, i) =>
                  _TrashTile(trash[i], now: (now ?? DateTime.now)()),
            ),
    );
  }
}

class _TrashTile extends StatelessWidget {
  const _TrashTile(this.note, {required this.now});

  final Note note;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(note.modified);
    final firstLine = note.text.trim().split('\n').first;
    return ListTile(
      key: ValueKey('trash-${note.path}'),
      leading: const Icon(Icons.description_outlined),
      title: Text(firstLine, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        l10n.trashDeletedOn(date, trashDaysLeft(note.modified, now)),
      ),
    );
  }
}
