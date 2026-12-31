import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/note_sharing.dart';
import '../../app/notes_controller.dart';
import '../../app/settings/app_settings.dart';
import '../../app/routes.dart';
import '../../core/notes/checklist.dart';
import '../../core/notes/front_matter.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/fading_bar.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/share_note.dart';
import '../widgets/text_double_tap.dart';
import 'editor_bars_controller.dart';
import 'editor_screen.dart' show editorMaxTextWidth, editorToggleBarsShortcut;

/// Éditeur de liste de tâches (S04), sur les principes de l'existant (D-23) :
/// un champ titre (D-35), puis une ligne par tâche avec poignée, case à cocher,
/// texte et bouton ✕ sur la tâche active.
///
/// Comme l'éditeur de texte, il enregistre à la fermeture et au passage en
/// arrière-plan, et ses barres sont masquées à l'ouverture et pendant la
/// saisie (demande de Bertrand du 22/12/2026).
class ChecklistEditorScreen extends StatefulWidget {
  const ChecklistEditorScreen({
    super.key,
    this.path,
    this.initialText = '',
    this.folder,
    this.sharing = deviceNoteSharing,
  });

  /// Partage du PDF de la liste (menu ⋮ › Partager).
  final NoteSharing Function() sharing;

  /// Chemin de la liste ouverte, ou null pour une nouvelle liste.
  final String? path;

  /// Dossier où créer une nouvelle note ('' pour la racine), par défaut
  /// celui des réglages (S11).
  final String? folder;
  final String initialText;

  @override
  State<ChecklistEditorScreen> createState() => _ChecklistEditorScreenState();
}

/// Ce que l'écran garde pour chaque tâche : son champ et son focus.
class _TaskRow {
  _TaskRow(this.task) : text = TextEditingController(text: task.text);

  final ChecklistTask task;
  final TextEditingController text;
  final focus = FocusNode();

  /// Global : la ligne garde son état quand elle passe dans l'aperçu de
  /// glissement.
  final key = GlobalKey();

  void dispose() {
    text.dispose();
    focus.dispose();
  }
}

class _ChecklistEditorScreenState extends State<ChecklistEditorScreen> {
  late ChecklistNote _note;
  late final TextEditingController _title;
  final _rows = <_TaskRow>[];
  final _bars = EditorBarsController();

  /// Garde les raccourcis actifs quand aucun champ n'a le focus.
  final _shortcutsFocus = FocusNode(debugLabel: 'checklist-shortcuts');

  late String? _path = widget.path;
  late String? _folder = widget.folder;
  late String _savedText;
  Future<void> _saving = Future.value();
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _load(widget.initialText);
    _savedText = _path == null ? '' : widget.initialText;
    _title = TextEditingController(text: _note.title)
      ..addListener(() {
        _note.title = _title.text;
        setState(() {});
      });
    _lifecycle = AppLifecycleListener(onHide: () => unawaited(_save()));
  }

  /// Une liste neuve démarre avec une tâche vide (S04).
  void _load(String text) {
    for (final row in _rows) {
      row.dispose();
    }
    _rows.clear();
    _note = ChecklistNote.parse(text);
    if (_note.checklist.tasks.isEmpty) _note.checklist.add();
    _rows.addAll(_note.checklist.tasks.map(_TaskRow.new));
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _title.dispose();
    _bars.dispose();
    _shortcutsFocus.dispose();
    for (final row in _rows) {
      row.dispose();
    }
    super.dispose();
  }

  /// Le texte à écrire : sans les tâches vides de fin de liste (CA-S04-5).
  String get _textToSave {
    final copy = ChecklistNote.parse(_note.toString());
    copy.checklist.removeTrailingEmpty();
    return copy.toString();
  }

  /// Partage la liste telle qu'elle est affichée : son titre, puis ses
  /// tâches en cases à cocher.
  Future<void> _share() {
    final text = _textToSave;
    final title = _note.title.trim();
    final tasks = FrontMatter.split(text).body;
    return shareNote(
      context,
      text: text,
      body: title.isEmpty ? tasks : '# $title\n\n$tasks',
      notePath: _path,
      sharing: widget.sharing(),
    );
  }

  bool get _modified {
    if (_path == null) return !_note.isBlank;
    return _textToSave != _savedText;
  }

  Future<bool> _save() {
    final result = _saving.then((_) => _saveNow());
    _saving = result;
    return result;
  }

  /// Déplace la note vers un autre dossier (S03). Une note pas encore
  /// enregistrée sera créée dans le dossier choisi.
  Future<void> _moveNote() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notes = NotesScope.read(context);
    final current = switch (_path) {
      final path? => folderParent(path),
      null => _folder ?? SettingsScope.of(context).defaultFolder,
    };
    final target = await pickFolder(context, current: current);
    if (target == null || target == current || !mounted) return;
    try {
      await _saving;
      if (_path case final path?) {
        _path = await notes.moveNote(path, target);
      } else {
        _folder = target;
      }
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.editorMoved(
              target.isEmpty ? l10n.foldersRoot : folderName(target),
            ),
          ),
        ),
      );
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.editorMoveFailed)));
    }
  }

  Future<bool> _saveNow() async {
    if (!mounted || !_modified) return true;
    final text = _textToSave;
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).editorSaveFailed;
    try {
      _path = await NotesScope.read(context)
          .save(text, path: _path, folder: _folder);
      _savedText = _path == null ? '' : text;
      if (mounted) setState(() {});
      return true;
    } catch (_) {
      // Filet de sécurité de l'existant (S03, SEC-05).
      await Clipboard.setData(ClipboardData(text: text));
      messenger.showSnackBar(SnackBar(content: Text(failed)));
      return false;
    }
  }

  Future<void> _saveAndClose() async {
    if (await _save() && mounted) _close();
  }

  void _close() {
    final navigator = Navigator.of(context);
    if (navigator.canPop()) {
      navigator.pop();
    } else {
      navigator.pushReplacementNamed(Routes.notes);
    }
  }

  Future<void> _confirmDelete() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.checklistDeleteConfirmTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.editorDelete),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final notes = NotesScope.read(context);
    await _saving;
    _undoChanges(); // La fermeture n'a plus rien à enregistrer.
    final path = _path;
    if (path != null) await notes.moveToTrash(path);
    if (mounted) _close();
  }

  void _undoChanges() => setState(() {
    _load(_savedText);
    _title.text = _note.title;
  });

  void _focusLater(_TaskRow row) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _rows.contains(row)) row.focus.requestFocus();
    });
  }

  /// Valider dans une tâche en crée une nouvelle juste après, avec le focus
  /// (CA-S04-4).
  void _insertAfter(int index) {
    _bars.onTextInput();
    final row = _TaskRow(_note.checklist.insertAfter(index));
    setState(() => _rows.insert(index + 1, row));
    _focusLater(row);
  }

  void _addAtEnd() {
    final row = _TaskRow(_note.checklist.add());
    setState(() => _rows.add(row));
    _focusLater(row);
  }

  /// Supprimer une tâche donne le focus à la suivante, ou à la précédente
  /// s'il n'y a plus de suivante (S04).
  void _remove(int index) {
    final removed = _rows[index];
    _note.checklist.removeAt(index);
    setState(() => _rows.removeAt(index));
    if (_rows.isNotEmpty) {
      _focusLater(_rows[index < _rows.length ? index : _rows.length - 1]);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => removed.dispose());
  }

  /// Glisser une tâche (CA-S04-6) ; [to] compte déjà le retrait de [from].
  void _reorder(int from, int to) {
    _note.checklist.move(from, to);
    setState(() => _rows.insert(to, _rows.removeAt(from)));
  }

  void _onDoubleTapOutsideText() {
    _bars.toggle();
    _keepShortcutsActive();
  }

  /// Un clic hors d'un champ lui retire le focus sur PC : sans cela, Échap et
  /// Ctrl + . ne répondraient plus.
  void _keepShortcutsActive() {
    if (!_shortcutsFocus.hasFocus) _shortcutsFocus.requestFocus();
  }

  /// Place [child] devant une zone où un double tap alterne les barres (B-03).
  /// Comme dans l'éditeur de note, un tap sur un champ, une case ou un
  /// bouton n'atteint que lui.
  Widget _withTapArea({required Widget child}) {
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            // Le clavier ne s'ouvre pas, à la différence d'une note : une
            // liste sert aussi à cocher sans écrire.
            onTap: _keepShortcutsActive,
            onDoubleTap: _onDoubleTapOutsideText,
          ),
        ),
        child,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return CallbackShortcuts(
      // Demande de Bertrand du 18/12/2026 : Échap ferme la liste, en
      // l'enregistrant.
      bindings: {
        editorToggleBarsShortcut: _bars.toggle,
        closeNoteShortcut: () => unawaited(_saveAndClose()),
      },
      child: Focus(
        focusNode: _shortcutsFocus,
        autofocus: true,
        child: PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) unawaited(_saveAndClose());
          },
          child: Scaffold(
            body: SafeArea(
              child: ListenableBuilder(
                listenable: _bars,
                builder: (context, _) => Column(
                  children: [
                    FadingBar(
                      key: const Key('checklist-top-bar'),
                      visible: _bars.barsVisible,
                      child: _buildTopBar(l10n),
                    ),
                    Expanded(child: _buildBody(l10n)),
                    FadingBar(
                      key: const Key('checklist-bottom-bar'),
                      visible: _bars.barsVisible,
                      child: _buildBottomBar(l10n),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Barre du haut, demande de Bertrand du 23/12/2026 : corbeille à gauche,
  /// bouton ✓ à droite, qui enregistre et ferme.
  Widget _buildTopBar(AppLocalizations l10n) {
    return Row(
      children: [
        IconButton(
          key: const Key('checklist-delete'),
          tooltip: l10n.editorDelete,
          icon: const Icon(Icons.delete_outline),
          onPressed: _confirmDelete,
        ),
        const Spacer(),
        IconButton(
          key: const Key('checklist-save'),
          tooltip: l10n.editorSave,
          icon: const Icon(Icons.check),
          onPressed: _saveAndClose,
        ),
      ],
    );
  }

  /// Même disposition que l'éditeur de note (demandes de Bertrand du
  /// 19/12/2026) : déplacement à gauche, menu tout à droite, et pas de
  /// bouton d'image dans une liste.
  Widget _buildBottomBar(AppLocalizations l10n) {
    return Row(
      children: [
        IconButton(
          key: const Key('checklist-move'),
          tooltip: l10n.editorMoveNote,
          icon: const Icon(Icons.drive_file_move_outlined),
          onPressed: _moveNote,
        ),
        const Spacer(),
        PopupMenuButton<void>(
          key: const Key('checklist-menu'),
          tooltip: l10n.editorMoreActions,
          itemBuilder: (context) => [
            PopupMenuItem(
              enabled: _modified,
              onTap: _undoChanges,
              child: Text(l10n.editorUndoChanges),
            ),
            PopupMenuItem(
              key: const Key('checklist-share'),
              onTap: _share,
              child: Text(l10n.editorShare),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    // Pour les lecteurs d'écran, où le double tap est un geste réservé
    // (§7.2).
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.editorToggleBars,
      onTap: _bars.toggle,
      child: _withTapArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: editorMaxTextWidth),
            child: _buildList(l10n),
          ),
        ),
      ),
    );
  }

  /// Le titre, les tâches, le bouton d'ajout, puis le reste de l'écran. Chaque
  /// partie a sa zone de tap : la liste qui défile intercepte les touchers
  /// destinés à ce qui est derrière elle.
  Widget _buildList(AppLocalizations l10n) {
    return CustomScrollView(
      key: const Key('checklist-tasks'),
      slivers: [
        SliverToBoxAdapter(
          child: _withTapArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: TextDoubleTap(
                onDoubleTap: _bars.toggle,
                builder: (context, onTap) => TextField(
                  key: const Key('checklist-title'),
                  controller: _title,
                  textCapitalization: TextCapitalization.sentences,
                  textInputAction: TextInputAction.next,
                  style: Theme.of(context).textTheme.titleLarge,
                  decoration: InputDecoration.collapsed(
                    hintText: l10n.checklistTitleHint,
                  ),
                  onTap: onTap,
                  onTapAlwaysCalled: true,
                  onChanged: (_) => _bars.onTextInput(),
                  onSubmitted: (_) {
                    if (_rows.isNotEmpty) _rows.first.focus.requestFocus();
                  },
                ),
              ),
            ),
          ),
        ),
        SliverReorderableList(
          itemCount: _rows.length,
          onReorderItem: _reorder,
          proxyDecorator: _liftTask,
          itemBuilder: (context, i) => KeyedSubtree(
            key: _rows[i].key,
            child: _withTapArea(
              child: _TaskTile(
                row: _rows[i],
                index: i,
                onDoubleTap: _bars.toggle,
                onChecked: (value) =>
                    setState(() => _rows[i].task.checked = value),
                onChanged: (value) {
                  _bars.onTextInput();
                  setState(() => _rows[i].task.text = value);
                },
                onSubmitted: () => _insertAfter(i),
                onRemove: () => _remove(i),
              ),
            ),
          ),
        ),
        SliverFillRemaining(
          hasScrollBody: false,
          child: _withTapArea(
            child: Align(
              alignment: Alignment.topLeft,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                child: TextButton.icon(
                  key: const Key('checklist-add'),
                  icon: const Icon(Icons.add),
                  label: Text(l10n.checklistAddTask),
                  onPressed: _addAtEnd,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// La tâche que l'on glisse se soulève au-dessus des autres.
  Widget _liftTask(Widget child, int index, Animation<double> animation) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, child) => Material(
        elevation: 6 * Curves.easeInOut.transform(animation.value),
        child: child,
      ),
      child: child,
    );
  }
}

class _TaskTile extends StatelessWidget {
  const _TaskTile({
    required this.row,
    required this.index,
    required this.onDoubleTap,
    required this.onChecked,
    required this.onChanged,
    required this.onSubmitted,
    required this.onRemove,
  });

  final _TaskRow row;
  final int index;

  /// Double tap sur le texte de la tâche.
  final VoidCallback onDoubleTap;
  final ValueChanged<bool> onChecked;
  final ValueChanged<String> onChanged;
  final VoidCallback onSubmitted;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final checked = row.task.checked;
    final style = Theme.of(context).textTheme.bodyLarge;
    return Material(
      type: MaterialType.transparency,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ReorderableDragStartListener(
            index: index,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Icon(
                Icons.drag_indicator,
                semanticLabel: l10n.checklistMoveTask,
              ),
            ),
          ),
          Checkbox(
            key: Key('checklist-check-$index'),
            value: checked,
            onChanged: (value) => onChecked(value ?? false),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              // Une tâche cochée est barrée, grisée et non modifiable (S04).
              child: TextDoubleTap(
                onDoubleTap: onDoubleTap,
                builder: (context, onTap) => TextField(
                  key: Key('checklist-task-$index'),
                  controller: row.text,
                  focusNode: row.focus,
                  readOnly: checked,
                  maxLines: null,
                  // Clavier texte et non multiligne : la touche de validation
                  // crée une tâche au lieu d'un saut de ligne (CA-S04-4).
                  keyboardType: TextInputType.text,
                  textInputAction: TextInputAction.done,
                  textCapitalization: TextCapitalization.sentences,
                  style: checked
                      ? style?.copyWith(
                          color: Colors.grey,
                          decoration: TextDecoration.lineThrough,
                        )
                      : style,
                  decoration: InputDecoration.collapsed(
                    hintText: l10n.checklistTaskHint,
                  ),
                  onTap: onTap,
                  onTapAlwaysCalled: true,
                  onChanged: onChanged,
                  onSubmitted: (_) => onSubmitted(),
                  // Garde le clavier ouvert : le focus passe à la tâche créée.
                  onEditingComplete: () {},
                ),
              ),
            ),
          ),
          // Le bouton ✕ n'apparaît que sur la tâche active (S04).
          // Il compte comme une partie du champ : le toucher ne retire pas le
          // focus avant que le bouton ne reçoive le tap.
          TextFieldTapRegion(
            child: ListenableBuilder(
              listenable: row.focus,
              builder: (context, _) => row.focus.hasFocus
                  ? IconButton(
                      key: Key('checklist-remove-$index'),
                      tooltip: l10n.checklistRemoveTask,
                      icon: const Icon(Icons.close),
                      onPressed: onRemove,
                    )
                  : const SizedBox(width: 48),
            ),
          ),
        ],
      ),
    );
  }
}
