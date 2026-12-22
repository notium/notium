import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/theme.dart';
import '../../core/notes/names.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/list_search.dart';
import 'notes_list_screen.dart';

enum _FolderAction { rename, subfolder, delete }

/// Dossiers (S07) : arbre dépliable ; menu par dossier (renommer, créer un
/// sous-dossier, supprimer) ; bouton `+` pour créer un dossier ; appui long,
/// ou clic droit sur PC, pour sélectionner. Un tap ouvre les notes du dossier.
///
/// La recherche filtre les noms des dossiers et montre les résultats en liste
/// simple, avec l'emplacement de chacun (demande de Bertrand du 22/12/2026).
class FoldersScreen extends StatefulWidget {
  const FoldersScreen({super.key});

  @override
  State<FoldersScreen> createState() => _FoldersScreenState();
}

class _FoldersScreenState extends State<FoldersScreen> with ListSearch {
  /// Dossiers dépliés : leurs sous-dossiers sont affichés.
  final _expanded = <String>{};

  /// Dossiers sélectionnés par appui long.
  final _selected = <String>{};

  bool get _selecting => _selected.isNotEmpty;

  void _toggleSelection(String folder) => setState(() {
    if (!_selected.remove(folder)) _selected.add(folder);
  });

  /// Dossiers visibles : ceux de premier niveau, et ceux dont tous les
  /// parents sont dépliés.
  List<String> _visible(List<String> folders) => [
    for (final folder in folders)
      if (_parentsExpanded(folder)) folder,
  ];

  bool _parentsExpanded(String folder) {
    var parent = folderParent(folder);
    while (parent.isNotEmpty) {
      if (!_expanded.contains(parent)) return false;
      parent = folderParent(parent);
    }
    return true;
  }

  Future<void> _showError(String message) => showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(MaterialLocalizations.of(context).okButtonLabel),
        ),
      ],
    ),
  );

  Future<void> _create(String parent) async {
    final l10n = AppLocalizations.of(context);
    final name = await askFolderName(
      context,
      title: parent.isEmpty ? l10n.foldersNew : l10n.foldersNewSubfolder,
      action: l10n.foldersCreate,
      parent: parent,
    );
    if (name == null || !mounted) return;
    try {
      await NotesScope.read(context).createFolder(folderPath(parent, name));
      if (!mounted) return;
      // Le nouveau dossier est montré à sa place dans l'arbre.
      setState(() {
        for (var f = parent; f.isNotEmpty; f = folderParent(f)) {
          _expanded.add(f);
        }
      });
      if (searching) closeSearch();
    } catch (_) {
      if (mounted) await _showError(l10n.foldersCreateFailed);
    }
  }

  Future<void> _rename(String folder) async {
    final l10n = AppLocalizations.of(context);
    final parent = folderParent(folder);
    final name = await askFolderName(
      context,
      title: l10n.foldersRename,
      action: l10n.foldersRename,
      parent: parent,
      initial: folderName(folder),
      current: folder,
    );
    if (name == null || name == folderName(folder) || !mounted) return;
    final renamed = folderPath(parent, name);
    try {
      await NotesScope.read(context).renameFolder(folder, renamed);
      if (!mounted) return;
      setState(() {
        // Les dossiers dépliés gardent leur état sous le nouveau nom.
        final moved = [
          for (final f in _expanded)
            if (f == folder || f.startsWith('$folder/')) f,
        ];
        _expanded
          ..removeAll(moved)
          ..addAll(moved.map((f) => renamed + f.substring(folder.length)));
      });
    } catch (_) {
      if (mounted) await _showError(l10n.foldersRenameFailed);
    }
  }

  /// Supprime des dossiers après confirmation, en un seul commit ; leurs
  /// notes partent dans la corbeille (CA-S07-2).
  Future<void> _delete(List<String> folders) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.foldersDeleteConfirm(folders.length)),
        content: Text(l10n.foldersDeleteDetail),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const Key('folders-confirm-delete'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.foldersDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await NotesScope.read(context).deleteFolders(folders);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.foldersDeleted(folders.length))),
      );
      if (mounted) setState(_selected.clear);
    } catch (_) {
      if (mounted) await _showError(l10n.foldersDeleteFailed);
    }
  }

  void _open(String folder) => Navigator.of(context).push(
    MaterialPageRoute<void>(builder: (_) => NotesListScreen(folder: folder)),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = NotesScope.of(context);
    final folders = controller.folders;
    final query = searchQuery;
    final visible = query.isEmpty
        ? _visible(folders)
        : filterByName(folders, query, folderName);
    _selected.retainAll(folders);
    final counts = <String, int>{};
    for (final note in controller.notes) {
      final folder = folderParent(note.path);
      counts[folder] = (counts[folder] ?? 0) + 1;
    }
    return searchScope(
      selecting: _selecting,
      onCancelSelection: () => setState(_selected.clear),
      child: Scaffold(
        appBar: _selecting
            ? AppBar(
                leading: IconButton(
                  key: const Key('folders-cancel-selection'),
                  tooltip: l10n.trashCancelSelection,
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(_selected.clear),
                ),
                title: Text(l10n.foldersSelected(_selected.length)),
                actions: [
                  IconButton(
                    key: const Key('folders-delete-selected'),
                    tooltip: l10n.foldersDelete,
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _delete(_selected.toList()),
                  ),
                ],
              )
            : AppBar(
                title: searching
                    ? searchField(
                        key: const Key('folders-search-field'),
                        hint: l10n.foldersSearchHint,
                      )
                    : Text(l10n.foldersTitle),
                actions: [searchButton(context)],
              ),
        drawer: _selecting ? null : const AppDrawer(),
        onDrawerChanged: onSearchDrawerChanged,
        body: AltOpensMenu(
          child: visible.isEmpty
              ? EmptyState(
                  icon: Icons.folder_outlined,
                  message: folders.isEmpty
                      ? l10n.foldersEmpty
                      : l10n.foldersSearchNoResult,
                )
              : ListView.builder(
                  padding: const EdgeInsets.only(bottom: 88),
                  itemCount: visible.length,
                  itemBuilder: (context, i) {
                    final folder = visible[i];
                    return _FolderTile(
                      folder: folder,
                      flat: query.isNotEmpty,
                      count: counts[folder] ?? 0,
                      hasChildren: folders.any(
                        (f) => folderParent(f) == folder,
                      ),
                      expanded: _expanded.contains(folder),
                      selecting: _selecting,
                      selected: _selected.contains(folder),
                      onToggleExpanded: () => setState(() {
                        if (!_expanded.remove(folder)) _expanded.add(folder);
                      }),
                      onSelect: () => _toggleSelection(folder),
                      onOpen: () => _open(folder),
                      onAction: (action) => switch (action) {
                        _FolderAction.rename => _rename(folder),
                        _FolderAction.subfolder => _create(folder),
                        _FolderAction.delete => _delete([folder]),
                      },
                    );
                  },
                ),
        ),
        floatingActionButton: _selecting
            ? null
            : FloatingActionButton(
                key: const Key('folders-new'),
                tooltip: l10n.foldersNew,
                onPressed: () => _create(''),
                child: const Icon(Icons.create_new_folder_outlined),
              ),
      ),
    );
  }
}

class _FolderTile extends StatelessWidget {
  const _FolderTile({
    required this.folder,
    required this.flat,
    required this.count,
    required this.hasChildren,
    required this.expanded,
    required this.selecting,
    required this.selected,
    required this.onToggleExpanded,
    required this.onSelect,
    required this.onOpen,
    required this.onAction,
  });

  final String folder;

  /// Résultat de recherche : sans retrait ni bouton pour déplier, avec
  /// l'emplacement du dossier sous son nom.
  final bool flat;
  final int count;
  final bool hasChildren;
  final bool expanded;
  final bool selecting;
  final bool selected;
  final VoidCallback onToggleExpanded;
  final VoidCallback onSelect;
  final VoidCallback onOpen;
  final void Function(_FolderAction action) onAction;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final depth = folder.split('/').length - 1;
    final parent = folderParent(folder);
    return GestureDetector(
      // Clic droit sur PC : équivalent de l'appui long (§7.1).
      onSecondaryTap: onSelect,
      child: ListTile(
        key: ValueKey('folder-$folder'),
        selected: selected,
        selectedTileColor: NotiumColors.selection,
        contentPadding: EdgeInsetsDirectional.only(
          start: flat ? 16 : 8 + 24.0 * depth,
          end: 4,
        ),
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!flat)
              SizedBox(
                width: 40,
                child: hasChildren
                    ? IconButton(
                        key: ValueKey('folder-expand-$folder'),
                        tooltip: expanded
                            ? l10n.foldersCollapse
                            : l10n.foldersExpand,
                        icon: Icon(
                          expanded ? Icons.expand_more : Icons.chevron_right,
                        ),
                        onPressed: onToggleExpanded,
                      )
                    : null,
              ),
            Icon(
              selected
                  ? Icons.check_circle
                  : expanded && !flat
                  ? Icons.folder_open
                  : Icons.folder,
              color: selected ? NotiumColors.accent : null,
            ),
          ],
        ),
        title: Text(folderName(folder)),
        subtitle: flat && parent.isNotEmpty ? Text(parent) : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$count'),
            if (!selecting)
              PopupMenuButton<_FolderAction>(
                key: ValueKey('folder-menu-$folder'),
                tooltip: l10n.foldersActions,
                onSelected: onAction,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: _FolderAction.rename,
                    child: Text(l10n.foldersRename),
                  ),
                  PopupMenuItem(
                    value: _FolderAction.subfolder,
                    child: Text(l10n.foldersNewSubfolder),
                  ),
                  PopupMenuItem(
                    value: _FolderAction.delete,
                    child: Text(l10n.foldersDelete),
                  ),
                ],
              )
            else
              const SizedBox(width: 48),
          ],
        ),
        onTap: selecting ? onSelect : onOpen,
        onLongPress: onSelect,
      ),
    );
  }
}
