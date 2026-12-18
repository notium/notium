import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../core/notes/checklist.dart';
import '../../core/notes/front_matter.dart';
import '../../core/notes/note_store.dart';
import '../../core/notes/tags.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import 'checklist_editor_screen.dart';
import 'editor_screen.dart';

/// Nombre de colonnes de la grille selon la largeur (§7.1).
int notesGridColumns(double width) => switch (width) {
  < 600 => 2,
  < 900 => 3,
  < 1200 => 4,
  _ => 5,
};

/// Liste des notes en grille (S05). La recherche parcourt toutes les notes en
/// mémoire (D-44) ; l'index local (D-39) la remplacera.
///
/// Avec [tag], seules les notes qui portent ce tag sont listées (S09).
class NotesListScreen extends StatefulWidget {
  const NotesListScreen({super.key, this.tag});

  /// Tag à filtrer, sans `#`, en minuscules.
  final String? tag;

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
    final controller = NotesScope.of(context);
    final query = _query.text.toLowerCase();
    final tag = widget.tag;
    final notes = [
      for (final note in controller.notes)
        if ((tag == null || extractTags(note.text).contains(tag)) &&
            (note.text.toLowerCase().contains(query) ||
                note.path.toLowerCase().contains(query)))
          note,
    ];
    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                key: const Key('notes-search-field'),
                controller: _query,
                autofocus: true,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration.collapsed(
                  hintText: l10n.searchHint,
                ),
              )
            : Text(tag == null ? l10n.notesTitle : '#$tag'),
        actions: [
          // Visible seulement avec un service distant configuré (CA-S05-2).
          if (controller.syncConfigured)
            IconButton(
              key: const Key('notes-sync'),
              tooltip: switch (controller.syncStatus) {
                SyncStatus.failed => l10n.syncFailed,
                SyncStatus.conflict => l10n.syncConflict,
                _ => l10n.syncNow,
              },
              icon: switch (controller.syncStatus) {
                SyncStatus.running => const SizedBox.square(
                  dimension: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SyncStatus.idle => const Opacity(
                  opacity: 0.6,
                  child: Icon(Icons.sync),
                ),
                _ => const Icon(Icons.sync_problem),
              },
              onPressed: controller.sync,
            ),
          IconButton(
            tooltip: l10n.search,
            icon: Icon(_searching ? Icons.close : Icons.search),
            onPressed: _toggleSearch,
          ),
        ],
      ),
      // Liste filtrée par tag : flèche de retour vers les tags, sans menu.
      drawer: tag == null ? const AppDrawer() : null,
      body: notes.isEmpty
          ? EmptyState(
              icon: Icons.edit_note,
              message: query.isEmpty ? l10n.notesEmpty : l10n.searchNoResult,
            )
          : LayoutBuilder(
              builder: (context, constraints) => GridView.builder(
                padding: const EdgeInsets.all(8),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: notesGridColumns(constraints.maxWidth),
                  mainAxisExtent: 200,
                ),
                itemCount: notes.length,
                itemBuilder: (context, i) => _NoteCard(notes[i]),
              ),
            ),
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
              key: const Key('notes-new-checklist'),
              tooltip: l10n.notesNewChecklist,
              icon: const Icon(Icons.checklist),
              onPressed: () =>
                  Navigator.of(context).pushNamed(Routes.newChecklist),
            ),
          ],
        ),
      ),
    );
  }
}

/// Carte de hauteur fixe : le début du texte, sans l'en-tête YAML ni les
/// marques Markdown. Une liste montre son titre et ses cases (S04).
class _NoteCard extends StatelessWidget {
  const _NoteCard(this.note);

  final Note note;

  static final _marks = RegExp(
    r'^\s{0,3}(?:#{1,6}\s+|>\s?)|[*_`~]+',
    multiLine: true,
  );

  static final _tasks = RegExp(r'^([ \t]*)-? ?\[([ xX])\] ?', multiLine: true);

  /// Le texte montré sur la carte.
  static String preview(String text) {
    if (!isChecklistNote(text)) {
      return FrontMatter.split(text).body.replaceAll(_marks, '').trim();
    }
    final note = ChecklistNote.parse(text);
    final body = FrontMatter.split(text).body
        .replaceAllMapped(_tasks, (m) => '${m[1]}${m[2] == ' ' ? '☐' : '☑'} ');
    return [
      note.title,
      body,
    ].where((s) => s.trim().isNotEmpty).join('\n').trim();
  }

  @override
  Widget build(BuildContext context) {
    final checklist = isChecklistNote(note.text);
    return Card(
      color: NotiumColors.selection,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => checklist
                ? ChecklistEditorScreen(path: note.path, initialText: note.text)
                : EditorScreen(path: note.path, initialText: note.text),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            preview(note.text),
            maxLines: 12,
            overflow: TextOverflow.fade,
          ),
        ),
      ),
    );
  }
}
