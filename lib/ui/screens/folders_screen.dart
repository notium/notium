import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/theme.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import '../widgets/folder_dialogs.dart';
import 'notes_list_screen.dart';

enum _FolderAction { rename, subfolder, delete }

/// Dossiers (S07) : arbre dépliable ; menu par dossier (renommer, créer un
/// sous-dossier, supprimer) ; bouton `+` pour créer un dossier ; appui long,
/// ou clic droit sur PC, pour sélectionner. Un tap ouvre les notes du dossier.
class FoldersScreen extends StatefulWidget {
  const FoldersScreen({super.key});

  @override
  State<FoldersScreen> createState() => _FoldersScreenState();
}

class _FoldersScreenState extends State<FoldersScreen> {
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
      if (parent.isNotEmpty && mounted) setState(() => _expanded.add(parent));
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
    _selected.retainAll(folders);
    final counts = <String, int>{};
    for (final note in controller.notes) {
      final folder = folderParent(note.path);
      counts[folder] = (counts[folder] ?? 0) + 1;
    }
    final visible = _visible(folders);
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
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
            : AppBar(title: Text(l10n.foldersTitle)),
        drawer: _selecting ? null : const AppDrawer(),
        body: AltOpensMenu(
          child: folders.isEmpty
              ? EmptyState(
                  icon: Icons.folder_outlined,
                  message: l10n.foldersEmpty,
                )
              : ListView(
                  padding: const EdgeInsets.only(bottom: 88),
                  children: [
                    for (final folder in visible)
                      _FolderTile(
                        folder: folder,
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
                      ),
                  ],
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
    return GestureDetector(
      // Clic droit sur PC : équivalent de l'appui long (§7.1).
      onSecondaryTap: onSelect,
      child: ListTile(
        key: ValueKey('folder-$folder'),
        selected: selected,
        selectedTileColor: NotiumColors.selection,
        contentPadding: EdgeInsetsDirectional.only(
          start: 8 + 24.0 * depth,
          end: 4,
        ),
        leading: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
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
                  : expanded
                  ? Icons.folder_open
                  : Icons.folder,
              color: selected ? NotiumColors.accent : null,
            ),
          ],
        ),
        title: Text(folderName(folder)),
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
