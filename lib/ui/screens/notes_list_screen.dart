import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/routes.dart';
import '../../app/theme.dart';
import '../../app/voice.dart';
import '../../app/voice_device.dart';
import '../../core/notes/checklist.dart';
import '../../core/notes/note_preview.dart';
import '../../core/notes/note_store.dart';
import '../../core/notes/tags.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/note_preview_list.dart';
import '../widgets/voice_widgets.dart';
import 'checklist_editor_screen.dart';
import 'conflict_screen.dart';
import 'editor_screen.dart';

/// Opacité de l'icône de synchronisation sans connexion, et durée de son
/// fondu.
const syncIconOfflineOpacity = 0.5;
const syncIconFade = Duration(seconds: 1);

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
/// Avec [tag], seules les notes qui portent ce tag sont listées (S09). Avec
/// [folder], seules les notes de ce dossier, sans ses sous-dossiers, et les
/// nouvelles notes y sont créées (S07).
class NotesListScreen extends StatefulWidget {
  const NotesListScreen({
    super.key,
    this.tag,
    this.folder,
    this.voice = deviceVoiceServices,
  });

  /// Lecture des enregistrements vocaux des cartes, remplacée dans les tests.
  final VoiceServices voice;

  /// Tag à filtrer, sans `#`, en minuscules.
  final String? tag;

  /// Dossier affiché, en chemin relatif ('' pour la racine).
  final String? folder;

  @override
  State<NotesListScreen> createState() => _NotesListScreenState();
}

class _NotesListScreenState extends State<NotesListScreen> {
  bool _searching = false;
  final _query = TextEditingController();
  final _searchFocus = FocusNode();

  /// Reçoit les raccourcis clavier quand aucun champ n'a le focus.
  final _shortcutsFocus = FocusNode(debugLabel: 'notes-shortcuts');

  /// Notes sélectionnées par appui long, ou clic droit sur PC (§7.1).
  final _selected = <String>{};

  bool get _selecting => _selected.isNotEmpty;

  void _toggle(String path) => setState(() {
    if (!_selected.remove(path)) _selected.add(path);
  });

  /// Met les notes sélectionnées à la corbeille, après confirmation, en un
  /// seul commit (D-29).
  Future<void> _deleteSelected() async {
    final l10n = AppLocalizations.of(context);
    final paths = _selected.toList();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.notesDeleteConfirm(paths.length)),
        content: Text(l10n.notesDeleteDetail),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
          ),
          FilledButton(
            key: const Key('notes-confirm-delete'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.notesDeleteSelected),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await NotesScope.read(context).moveAllToTrash(paths);
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.notesMovedToTrash(paths.length))),
      );
      if (mounted) setState(_selected.clear);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.notesDeleteFailed)));
    }
  }

  /// Déplace les notes sélectionnées dans un dossier à choisir, en un seul
  /// commit (S17, D-29 ; demande de Bertrand du 22/12/2026).
  Future<void> _moveSelected() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final selected = _selected.toList();
    final parents = selected.map(folderParent).toSet();
    final target = await pickFolder(
      context,
      current: parents.length == 1 ? parents.single : null,
    );
    if (target == null || !mounted) return;
    final paths = [
      for (final path in selected)
        if (folderParent(path) != target) path,
    ];
    if (paths.isEmpty) return;
    try {
      await NotesScope.read(context).moveNotes(paths, target);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.notesMoved(
              paths.length,
              target.isEmpty ? l10n.foldersRoot : folderName(target),
            ),
          ),
        ),
      );
      if (mounted) setState(_selected.clear);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.notesMoveFailed)));
    }
  }

  @override
  void dispose() {
    _query.dispose();
    _searchFocus.dispose();
    _shortcutsFocus.dispose();
    super.dispose();
  }

  /// Résultats de la dernière recherche, et ce qui les a produits.
  List<Note> _results = const [];
  String? _searchedQuery;
  List<Note>? _searchedNotes;
  int _searchId = 0;

  /// Les résultats pour [query]. Une nouvelle recherche est lancée quand le
  /// terme ou les notes changent ; les résultats précédents restent affichés
  /// en attendant, pour éviter un clignotement.
  List<Note> _resultsFor(NotesController controller, String query) {
    if (query != _searchedQuery || controller.notes != _searchedNotes) {
      _searchedQuery = query;
      _searchedNotes = controller.notes;
      final id = ++_searchId;
      controller.search(query).then((results) {
        if (mounted && id == _searchId) setState(() => _results = results);
      });
    }
    return _results;
  }

  void _toggleSearch() => _searching ? _closeSearch() : _openSearch();

  /// Ctrl+F : ouvre la recherche, ou y remet le curseur.
  void _openSearch() {
    if (!_searching) setState(() => _searching = true);
    // Le champ prend le curseur même si l'écran avait déjà le focus (son
    // autofocus ne joue alors pas).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searching) _searchFocus.requestFocus();
    });
  }

  /// Échap : vide le terme et ferme la recherche ; les raccourcis restent
  /// actifs.
  void _closeSearch() {
    setState(() {
      _searching = false;
      _query.clear();
    });
    _shortcutsFocus.requestFocus();
  }

  void _newNote() {
    final folder = widget.folder;
    folder == null
        ? Navigator.of(context).pushNamed(Routes.newNote)
        : Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => EditorScreen(folder: folder),
            ),
          );
  }

  void _newChecklist() {
    final folder = widget.folder;
    folder == null
        ? Navigator.of(context).pushNamed(Routes.newChecklist)
        : Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => ChecklistEditorScreen(folder: folder),
            ),
          );
  }

  /// Raccourcis de la liste (demande de Bertrand du 18/12/2026).
  Map<ShortcutActivator, VoidCallback> _shortcuts(NotesController controller) {
    return {
      if (!_selecting) searchShortcut: _openSearch,
      if (_searching) closeSearchShortcut: _closeSearch,
      if (controller.syncConfigured &&
          controller.syncStatus != SyncStatus.offline)
        syncShortcut: () => unawaited(controller.sync()),
      if (!_selecting) ...{
        newNoteShortcut: _newNote,
        newChecklistShortcut: _newChecklist,
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final controller = NotesScope.of(context);
    final query = _query.text.trim();
    final tag = widget.tag;
    final folder = widget.folder;
    // Une recherche porte sur toutes les notes, quel que soit le dossier ou
    // le tag affiché (D-44) ; sinon, la liste suit le filtre de l'écran.
    final notes = query.isNotEmpty
        ? _resultsFor(controller, query)
        : [
            for (final note in controller.notes)
              if ((tag == null || noteTags(note.text).contains(tag)) &&
                  (folder == null || folderParent(note.path) == folder))
                note,
          ];
    // Seules les notes affichées restent sélectionnées.
    _selected.retainAll(notes.map((n) => n.path));
    return CallbackShortcuts(
      bindings: _shortcuts(controller),
      child: Focus(
        focusNode: _shortcutsFocus,
        autofocus: true,
        child: PopScope(
          canPop: !_selecting,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setState(_selected.clear);
          },
          child: Scaffold(
            appBar: _selecting
                ? AppBar(
                    leading: IconButton(
                      key: const Key('notes-cancel-selection'),
                      tooltip: l10n.trashCancelSelection,
                      icon: const Icon(Icons.close),
                      onPressed: () => setState(_selected.clear),
                    ),
                    title: Text(l10n.notesSelected(_selected.length)),
                    actions: [
                      IconButton(
                        key: const Key('notes-move-selected'),
                        tooltip: l10n.editorMoveNote,
                        icon: const Icon(Icons.drive_file_move_outlined),
                        onPressed: _moveSelected,
                      ),
                      IconButton(
                        key: const Key('notes-delete-selected'),
                        tooltip: l10n.notesDeleteSelected,
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _deleteSelected,
                      ),
                    ],
                  )
                : AppBar(
                    title: _searching
                        ? TextField(
                            key: const Key('notes-search-field'),
                            controller: _query,
                            focusNode: _searchFocus,
                            autofocus: true,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration.collapsed(
                              hintText: l10n.searchHint,
                            ),
                          )
                        : Text(switch ((tag, folder)) {
                            (final tag?, _) => '#$tag',
                            (_, final folder?) when folder.isNotEmpty =>
                              folderName(folder),
                            _ => l10n.notesTitle,
                          }),
                    actions: [
                      // Visible seulement avec un service distant configuré (CA-S05-2).
                      if (controller.syncConfigured)
                        _SyncButton(
                          controller.syncStatus,
                          // En conflit, le bouton ouvre l'écran S14.
                          onPressed:
                              controller.syncStatus == SyncStatus.conflict
                              ? () => Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => const ConflictScreen(),
                                  ),
                                )
                              : controller.sync,
                        ),
                      IconButton(
                        tooltip: l10n.search,
                        icon: Icon(_searching ? Icons.close : Icons.search),
                        onPressed: _toggleSearch,
                      ),
                    ],
                  ),
            // Liste filtrée par tag : flèche de retour vers les tags, sans menu.
            drawer: tag == null && folder == null && !_selecting
                ? const AppDrawer()
                : null,
            body: AltOpensMenu(
              child: _refreshable(
                enabled: controller.syncConfigured && !_selecting,
                onRefresh: controller.sync,
                child: notes.isEmpty
                    ? CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverFillRemaining(
                            hasScrollBody: false,
                            child: EmptyState(
                              icon: Icons.edit_note,
                              message: query.isNotEmpty
                                  ? l10n.searchNoResult
                                  : folder != null
                                  ? l10n.folderNotesEmpty
                                  : l10n.notesEmpty,
                            ),
                          ),
                        ],
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) => GridView.builder(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(8),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: notesGridColumns(
                                  constraints.maxWidth,
                                ),
                                mainAxisExtent: 200,
                              ),
                          itemCount: notes.length,
                          itemBuilder: (context, i) {
                            final path = notes[i].path;
                            return _NoteCard(
                              notes[i],
                              selecting: _selecting,
                              selected: _selected.contains(path),
                              onSelect: () => _toggle(path),
                              voice: widget.voice,
                            );
                          },
                        ),
                      ),
              ),
            ),
            floatingActionButton: _selecting
                ? null
                : FloatingActionButton(
                    key: const Key('notes-new'),
                    tooltip: l10n.notesNew,
                    onPressed: _newNote,
                    child: const Icon(Icons.add),
                  ),
            floatingActionButtonLocation:
                FloatingActionButtonLocation.endContained,
            bottomNavigationBar: _selecting
                ? null
                : BottomAppBar(
                    child: Row(
                      children: [
                        IconButton(
                          key: const Key('notes-new-checklist'),
                          tooltip: l10n.notesNewChecklist,
                          icon: const Icon(Icons.checklist),
                          onPressed: _newChecklist,
                        ),
                      ],
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}

/// Tirer pour rafraîchir lance la synchronisation (S05), seulement si un
/// service distant est configuré.
Widget _refreshable({
  required bool enabled,
  required Future<void> Function() onRefresh,
  required Widget child,
}) => enabled
    ? RefreshIndicator(
        key: const Key('notes-refresh'),
        onRefresh: onRefresh,
        child: child,
      )
    : child;

/// Bouton de synchronisation de la barre du haut (S05). Pendant la
/// synchronisation, l'icône apparaît en fondu d'une seconde ; une fois la
/// synchronisation finie, elle disparaît entièrement en fondu d'une seconde,
/// sauf en cas d'erreur, où elle reste visible et cliquable. Sans connexion,
/// une icône dédiée à 50 % informe, sans être cliquable (demandes de
/// Bertrand du 18/12/2026). La place reste réservée : la barre ne bouge pas.
/// Icône de synchronisation de la liste (demandes de Bertrand du 18/12/2026).
///
/// - Elle apparaît en fondu d'une seconde jusqu'à 100 % (50 % hors
///   connexion), et ce fondu va toujours à son terme, même si la
///   synchronisation finit avant : une synchronisation courte reste visible.
/// - Le fondu attend que la liste soit visible : ni pendant la transition
///   qui l'ouvre, ni sous l'éditeur qui se ferme.
/// - Une fois la synchronisation finie, elle disparaît en fondu d'une
///   seconde, sauf en cas d'erreur.
class _SyncButton extends StatefulWidget {
  const _SyncButton(this.status, {required this.onPressed});

  final SyncStatus status;
  final VoidCallback onPressed;

  @override
  State<_SyncButton> createState() => _SyncButtonState();
}

class _SyncButtonState extends State<_SyncButton>
    with SingleTickerProviderStateMixin {
  late final _fade = AnimationController(vsync: this);
  ModalRoute<Object?>? _route;

  /// Niveau que l'icône doit encore atteindre au moins une fois : une
  /// synchronisation passée alors que la liste était cachée, ou plus courte
  /// que le fondu.
  double _owed = 0;

  /// Vrai pendant un fondu d'apparition, qui n'est jamais interrompu.
  bool _rising = false;

  /// Niveau visé par le fondu en cours.
  double? _heading;

  static double _level(SyncStatus status) => switch (status) {
    SyncStatus.idle => 0,
    SyncStatus.offline => syncIconOfflineOpacity,
    _ => 1,
  };

  @override
  void initState() {
    super.initState();
    _owed = _level(widget.status);
    _fade.addStatusListener((status) {
      if (status.isAnimating) return;
      _rising = false;
      _update();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != _route) {
      _route?.animation?.removeStatusListener(_onRoute);
      _route?.secondaryAnimation?.removeStatusListener(_onRoute);
      _route = route;
      route?.animation?.addStatusListener(_onRoute);
      route?.secondaryAnimation?.addStatusListener(_onRoute);
    }
    _update();
  }

  @override
  void didUpdateWidget(_SyncButton old) {
    super.didUpdateWidget(old);
    if (widget.status != SyncStatus.idle) {
      _owed = max(_owed, _level(widget.status));
    }
    _update();
  }

  @override
  void dispose() {
    _route?.animation?.removeStatusListener(_onRoute);
    _route?.secondaryAnimation?.removeStatusListener(_onRoute);
    _fade.dispose();
    super.dispose();
  }

  void _onRoute(AnimationStatus _) => _update();

  /// La liste est affichée : sa transition d'ouverture est finie, et aucun
  /// écran ne la recouvre, même en train de se fermer.
  bool get _visible {
    final route = _route;
    if (route == null) return true;
    return (route.animation?.isCompleted ?? true) &&
        (route.secondaryAnimation?.isDismissed ?? true);
  }

  void _update() {
    if (!mounted || _rising || !_visible) return;
    final target = _level(widget.status);
    final peak = max(target, _owed);
    _owed = 0;
    if (peak > _fade.value) {
      _rising = true;
      _fade.animateTo(peak, duration: syncIconFade);
    } else if (target != _fade.value &&
        !(_fade.isAnimating && _heading == target)) {
      _fade.animateTo(target, duration: syncIconFade);
    } else {
      return;
    }
    _heading = _rising ? peak : target;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final status = widget.status;
    final offline = status == SyncStatus.offline;
    final hidden = status == SyncStatus.idle;
    // Au repos, l'icône ne reçoit plus de toucher et n'est plus annoncée.
    return IgnorePointer(
      ignoring: hidden,
      child: ExcludeSemantics(
        excluding: hidden,
        child: IconButton(
          key: const Key('notes-sync'),
          tooltip: switch (status) {
            SyncStatus.failed => l10n.syncFailed,
            SyncStatus.conflict => l10n.syncConflict,
            SyncStatus.offline => l10n.syncOffline,
            _ => l10n.syncNow,
          },
          // Désactivé hors connexion, sans la teinte grise des boutons
          // inactifs : seule l'opacité change.
          style: IconButton.styleFrom(disabledForegroundColor: Colors.white),
          icon: FadeTransition(
            key: const Key('notes-sync-opacity'),
            opacity: _fade,
            child: Icon(switch (status) {
              SyncStatus.idle || SyncStatus.running => Icons.sync,
              SyncStatus.offline => Icons.cloud_off,
              _ => Icons.sync_problem,
            }),
          ),
          onPressed: offline ? null : widget.onPressed,
        ),
      ),
    );
  }
}

/// Carte de hauteur fixe : le début du texte, sans l'en-tête YAML ni les
/// marques Markdown, avec les puces, les numéros et les cases des listes. Une
/// note de type liste montre son titre et ses tâches (S04).
class _NoteCard extends StatelessWidget {
  const _NoteCard(
    this.note, {
    required this.selecting,
    required this.selected,
    required this.onSelect,
    required this.voice,
  });

  final Note note;
  final VoiceServices voice;
  final bool selecting;
  final bool selected;
  final VoidCallback onSelect;

  /// Hauteur d'un aperçu d'image, sur une carte de 200 px.
  static const _imageHeight = 110.0;

  /// Aperçu d'une image (S05).
  ///
  /// L'image garde ses proportions : elle remplit la largeur de la carte et
  /// la hauteur de l'aperçu, le surplus est rogné au centre. Elle est décodée
  /// à la taille affichée (cacheWidth), en mémoire, sans fichier de vignette.
  Widget? _image(BuildContext context, String src, Key key) {
    final file = NotesScope.read(context).imageFile(src, notePath: note.path);
    if (file == null || !file.existsSync()) return null;
    return SizedBox(
      height: _imageHeight,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final ratio = MediaQuery.devicePixelRatioOf(context);
          return Image.file(
            file,
            key: key,
            fit: BoxFit.cover,
            cacheWidth: (constraints.maxWidth * ratio).round(),
            errorBuilder: (_, _, _) => const SizedBox.shrink(),
          );
        },
      ),
    );
  }

  /// Lecteur d'un enregistrement vocal, à la place de sa ligne
  /// `{{Voice}}(…)` (demande de Bertrand du 18/12/2026).
  Widget? _voice(BuildContext context, String src, Key key) {
    final file = NotesScope.read(context).voiceFile(src);
    if (file == null || !file.existsSync()) return null;
    // En sélection, un tap sur le lecteur sélectionne la carte.
    return IgnorePointer(
      ignoring: selecting,
      child: VoicePlayerTile(
        key: key,
        file: file,
        player: voice.player,
        compact: true,
      ),
    );
  }

  /// Textes, listes, images et lecteurs dans l'ordre de la note, chacun dans son
  /// bloc (demande de Bertrand du 18/12/2026). Ce qui dépasse de la carte
  /// est coupé.
  List<Widget> _parts(BuildContext context) {
    var images = 0;
    var voices = 0;
    String suffix(int n) => n == 0 ? '' : '-$n';
    final widgets = <Widget>[];
    PreviewPart? previous;
    for (final part in notePreviewParts(note.text)) {
      final widget = switch (part) {
        PreviewText(:final text) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Text(text),
        ),
        // Une liste suit de près le texte qui l'annonce.
        PreviewList(:final items) => Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            previous is PreviewText ? 0 : 6,
            12,
            6,
          ),
          child: NotePreviewList(items),
        ),
        PreviewImage(:final src) => _image(
          context,
          src,
          ValueKey('note-card-image-${note.path}${suffix(images++)}'),
        ),
        PreviewVoice(:final src) => _voice(
          context,
          src,
          ValueKey('note-card-voice-${note.path}${suffix(voices++)}'),
        ),
      };
      if (widget == null) continue;
      widgets.add(widget);
      previous = part;
    }
    return widgets;
  }

  void _open(BuildContext context) {
    final checklist = isChecklistNote(note.text);
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => checklist
            ? ChecklistEditorScreen(path: note.path, initialText: note.text)
            : EditorScreen(path: note.path, initialText: note.text),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      // Clic droit sur PC : équivalent de l'appui long (§7.1).
      onSecondaryTap: onSelect,
      child: Card(
        key: ValueKey('note-card-${note.path}'),
        color: NotiumColors.selection,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: selected
              ? const BorderSide(color: NotiumColors.accent, width: 3)
              : BorderSide.none,
        ),
        child: InkWell(
          // En sélection, un tap sélectionne au lieu d'ouvrir.
          onTap: selecting ? onSelect : () => _open(context),
          onLongPress: onSelect,
          child: Stack(
            children: [
              // Le bas s'estompe quand le contenu dépasse de la carte.
              Positioned.fill(
                child: ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (rect) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, 0.85, 1],
                  ).createShader(rect),
                  child: SingleChildScrollView(
                    primary: false,
                    physics: const NeverScrollableScrollPhysics(),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _parts(context),
                    ),
                  ),
                ),
              ),
              if (selected)
                const Positioned(
                  top: 6,
                  right: 6,
                  child: Icon(Icons.check_circle, color: NotiumColors.accent),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
