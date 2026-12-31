import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/image_picking.dart';
import '../../app/note_sharing.dart';
import '../../app/notes_controller.dart';
import '../../app/settings/app_settings.dart';
import '../../app/routes.dart';
import '../../app/window_focus.dart';
import '../../app/voice.dart';
import '../../app/voice_device.dart';
import '../../core/notes/embed_insertion.dart';
import '../../core/notes/front_matter.dart';
import '../../core/notes/list_editing.dart';
import '../../core/notes/live_markdown.dart';
import '../../core/notes/note_files.dart';
import '../../core/notes/note_images.dart';
import '../../core/notes/note_voices.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/fading_bar.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/live_markdown_controller.dart';
import '../widgets/share_note.dart';
import '../widgets/text_double_tap.dart';
import '../widgets/voice_widgets.dart';
import 'editor_bars_controller.dart';

/// Largeur maximale du texte, pour rester lisible sur grand écran (§7.1).
const editorMaxTextWidth = 720.0;

/// Raccourci clavier qui affiche ou masque les barres (CA-7.2-1).
const editorToggleBarsShortcut = SingleActivator(
  LogicalKeyboardKey.period,
  control: true,
);

/// Éditeur de note (S03) : saisie sans champ titre, rendue en Markdown au fil
/// de la frappe (façon Typora, demande de Bertrand du 19/12/2026, à la place
/// du mode lecture), barres masquées à l'ouverture et pendant la saisie.
///
/// La note est enregistrée à la fermeture et au passage en arrière-plan
/// (CA-S03-10). Pas de brouillon automatique (D-47, spécification v0.11).
class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    this.path,
    this.initialText = '',
    this.imagePicking = const DeviceImagePicking(),
    this.voice = deviceVoiceServices,
    this.sharing = deviceNoteSharing,
    this.folder,
  });

  /// Chemin de la note ouverte, ou null pour une nouvelle note.
  final String? path;

  /// Dossier où créer une nouvelle note ('' pour la racine), par défaut
  /// celui des réglages (S11).
  final String? folder;
  final String initialText;

  /// Choix des images à ajouter (§8.3).
  final ImagePicking imagePicking;

  /// Enregistrement et lecture des messages vocaux.
  final VoiceServices voice;

  /// Partage du PDF de la note (menu ⋮ › Partager).
  final NoteSharing Function() sharing;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  /// En-tête YAML de la note (notes de notium-v1) : invisible dans l'éditeur,
  /// remis tel quel à l'enregistrement (§10).
  late final FrontMatter _front = FrontMatter.split(widget.initialText);
  late final _text = LiveMarkdownController(
    text: _front.body,
    embedBuilder: _buildEmbed,
  );
  final _focus = FocusNode();

  /// Garde les raccourcis actifs quand le champ de saisie n'a pas le focus
  /// (après un appui sur le lecteur d'un enregistrement, par exemple).
  final _shortcutsFocus = FocusNode(debugLabel: 'editor-shortcuts');
  final _bars = EditorBarsController();

  late String? _path = widget.path;
  late String? _folder = widget.folder;
  late String _savedText = _front.body;

  /// Images copiées dans `.notium_img` depuis le dernier enregistrement :
  /// commitées avec la note, ou retirées si la note ne les garde pas.
  final _pendingImages = <String>[];

  /// Images et enregistrements commités que la note utilise ou a utilisés
  /// depuis son ouverture. Ceux retirés du texte sont supprimés à la fermeture
  /// seulement : jusque-là, l'utilisateur peut annuler et les retrouver.
  late final _savedFiles = NoteFiles.referencedIn(widget.initialText);
  Future<void> _saving = Future.value();
  late final AppLifecycleListener _lifecycle;

  bool get _modified => _text.text != _savedText;

  @override
  void initState() {
    super.initState();
    _lastText = _text.text;
    _text.addListener(_onTextChanged);
    _lifecycle = AppLifecycleListener(onHide: () => unawaited(_save()));
    WindowFocus.instance.addListener(_onWindowFocused);
    _repeatKeyboardRequest();
    unawaited(_checkVoice());
  }

  /// Démarrage à froid, ou retour dans l'application : une note vide attend
  /// une saisie, le clavier s'affiche (bug du 31/12/2026). Dans une note
  /// écrite, un clavier refermé pour lire reste refermé.
  void _onWindowFocused() {
    if (!_focus.hasFocus || _text.text.isNotEmpty) return;
    _showKeyboard();
    _repeatKeyboardRequest();
  }

  static const _keyboardRetryDelay = Duration(milliseconds: 250);
  static const _keyboardRetries = 8;
  Timer? _keyboardRetry;

  /// Android peut ignorer la demande du clavier sans le dire, tant que la
  /// fenêtre ou le clavier n'est pas prêt : elle est répétée pendant deux
  /// secondes au plus, et s'arrête dès que le clavier est visible.
  void _repeatKeyboardRequest() {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    _keyboardRetry?.cancel();
    _keyboardRetry = Timer.periodic(_keyboardRetryDelay, (timer) {
      if (timer.tick > _keyboardRetries ||
          !_focus.hasFocus ||
          View.of(context).viewInsets.bottom > 0) {
        timer.cancel();
      } else {
        _showKeyboard();
      }
    });
  }

  /// Ouvre le clavier, même si le champ a déjà le focus : demander le focus
  /// ne ferait alors rien (bug du 31/12/2026).
  void _showKeyboard() => _focus.context
      ?.findAncestorStateOfType<EditableTextState>()
      ?.requestKeyboard();

  /// Le micro n'est proposé que si la plateforme sait enregistrer (Android
  /// 10 et plus, Linux avec libopus).
  bool _voiceAvailable = false;

  Future<void> _checkVoice() async {
    bool available;
    try {
      available = await widget.voice.recorder().isAvailable();
    } catch (_) {
      available = false;
    }
    if (mounted && available) setState(() => _voiceAvailable = true);
  }

  @override
  void dispose() {
    WindowFocus.instance.removeListener(_onWindowFocused);
    _keyboardRetry?.cancel();
    _lifecycle.dispose();
    _text.dispose();
    _focus.dispose();
    _shortcutsFocus.dispose();
    _bars.dispose();
    super.dispose();
  }

  String _lastText = '';

  void _onTextChanged() {
    if (_text.text != _lastText) {
      _lastText = _text.text;
      setState(() {}); // Le menu ⋮ dépend de l'état modifié.
    }
  }

  /// Enregistre la note si elle est modifiée. Les appels se suivent : le
  /// second voit le chemin que le premier a créé. Avec [closing], les fichiers
  /// retirés du texte sont supprimés dans le même commit.
  Future<bool> _save({bool closing = false}) {
    final result = _saving.then((_) => _saveNow(closing: closing));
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

  Future<bool> _saveNow({required bool closing}) async {
    if (!mounted) return true;
    // Avant l'enregistrement : si l'application est arrêtée ensuite, les
    // fichiers retirés du texte sont supprimés au démarrage suivant.
    await NotesScope.read(context).rememberRemovedFiles([
      for (final image in _pendingImages)
        if (!NoteFiles.isReferenced(_text.text, image)) image,
      ..._removedFiles(_text.text),
    ]);
    if (!mounted || !_modified) return true;
    final text = _text.text;
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).editorSaveFailed;
    try {
      // Une image retirée du texte ne part pas dans Git (bug du 22/12/2026).
      final images = [
        for (final image in _pendingImages)
          if (NoteFiles.isReferenced(text, image)) image,
      ];
      final removed = closing ? _removedFiles(text) : const <String>[];
      _path = await NotesScope.read(context).save(
        _front.header + text,
        path: _path,
        images: images,
        removed: removed,
        folder: _folder,
      );
      _savedText = _path == null ? '' : text;
      if (_path != null) {
        _pendingImages.removeWhere(images.contains);
        _savedFiles
          ..removeAll(removed)
          ..addAll(images)
          ..addAll(NoteFiles.referencedIn(text));
      }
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
    if (await _save(closing: true) && mounted) {
      final notes = NotesScope.read(context);
      await _discardPendingImages();
      await _deleteRemovedFiles();
      await notes.rememberRemovedFiles(const []);
      if (mounted) _close();
    }
  }

  /// Fichiers de [_savedFiles] que [text] n'utilise plus.
  List<String> _removedFiles(String text) => [
    for (final file in _savedFiles)
      if (!NoteFiles.isReferenced(text, file)) file,
  ];

  /// Supprime les fichiers retirés du texte par un enregistrement antérieur à
  /// la fermeture (passage en arrière-plan).
  Future<void> _deleteRemovedFiles() async {
    if (!mounted) return;
    final removed = _removedFiles(_text.text);
    if (removed.isEmpty) return;
    _savedFiles.removeAll(removed);
    await NotesScope.read(context).deleteUnusedFiles(removed);
  }

  /// Retire les images ajoutées puis abandonnées (annulation, suppression).
  Future<void> _discardPendingImages() async {
    if (_pendingImages.isEmpty) return;
    final images = List.of(_pendingImages);
    _pendingImages.clear();
    await NotesScope.read(context).discardImages(images);
  }

  /// Ajoute une image à l'emplacement du curseur (§8.3) : photo ou galerie
  /// sur Android, fichier sur PC.
  Future<void> _addImage() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notes = NotesScope.read(context);
    var camera = false;
    if (widget.imagePicking.hasCamera) {
      final choice = await showModalBottomSheet<bool>(
        context: context,
        builder: (context) => SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.photo_camera_outlined),
                title: Text(l10n.editorImageCamera),
                onTap: () => Navigator.of(context).pop(true),
              ),
              ListTile(
                leading: const Icon(Icons.photo_library_outlined),
                title: Text(l10n.editorImageGallery),
                onTap: () => Navigator.of(context).pop(false),
              ),
            ],
          ),
        ),
      );
      if (choice == null) return;
      camera = choice;
    }
    try {
      final file = await widget.imagePicking.pick(camera: camera);
      if (file == null || !mounted) return;
      final path = await notes.addImage(file);
      _pendingImages.add(path);
      _insertEmbed(NoteImages.markdownLine(NoteImages.keywordPath(path)));
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.editorImageFailed)));
    }
  }

  /// Enregistre un message vocal et l'ajoute à l'emplacement du curseur,
  /// comme une image (demande de Bertrand du 18/12/2026).
  Future<void> _addVoice() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final notes = NotesScope.read(context);
    final recorder = widget.voice.recorder();
    final String path;
    final File file;
    try {
      (path, file) = await notes.newVoiceFile(recorder.extension);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.voiceFailed)));
      return;
    }
    if (!mounted) return;
    final kept = await showVoiceRecorder(
      context,
      recorder: recorder,
      file: file,
    );
    if (!kept || !mounted) return;
    _pendingImages.add(path);
    _insertEmbed(NoteVoices.markdownLine(NoteVoices.keywordPath(path)));
  }

  /// Ajoute la ligne d'une image ou d'un enregistrement à l'emplacement du
  /// curseur, ou après le texte sélectionné, qui est gardé.
  void _insertEmbed(String line) {
    final result = EmbedInsertion.insert(
      _text.text,
      line,
      offset: _text.selection.end,
    );
    _text.value = TextEditingValue(
      text: result.text,
      selection: TextSelection.collapsed(offset: result.cursor),
    );
  }

  /// Partage la note telle qu'elle est affichée, modifications comprises.
  Future<void> _share() => shareNote(
    context,
    text: _front.header + _text.text,
    body: _text.text,
    notePath: _path,
    sharing: widget.sharing(),
  );

  /// Image ou lecteur d'enregistrement affiché dans le texte, à la place de
  /// sa ligne Markdown.
  Widget _buildEmbed(BuildContext context, LiveEmbed embed) {
    switch (embed) {
      case LiveImage(:final source, :final alt):
        return _buildImage(source, alt);
      case LiveVoice(:final source):
        final file = NotesScope.read(context).voiceFile(source);
        if (file == null) return Text('${NoteVoices.marker}($source)');
        return VoicePlayerTile(
          file: file,
          player: widget.voice.player,
          onControlPressed: (pressed) => _text.embedPressed = pressed,
        );
      case LiveRule() || LiveCheckbox() || LiveQuoteBar() || LiveNumber():
        // Dessinés par le contrôleur du texte.
        return const SizedBox.shrink();
    }
  }

  /// Image de la note : fichier local résolu par le mot-clé (§8.3).
  Widget _buildImage(String source, String alt) {
    final file = NotesScope.read(context).imageFile(source, notePath: _path);
    Widget missing() => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.broken_image_outlined),
        const SizedBox(width: 8),
        Flexible(child: Text(AppLocalizations.of(context).imageNotFound)),
      ],
    );
    if (file == null || !file.existsSync()) return missing();
    return Image.file(
      file,
      key: ValueKey('note-image-${file.path}'),
      semanticLabel: alt,
      errorBuilder: (_, _, _) => missing(),
    );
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
        title: Text(l10n.editorDeleteConfirmTitle),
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
    if (!mounted) return;
    await _discardPendingImages();
    _text.text = _savedText; // La fermeture n'a plus rien à enregistrer.
    final path = _path;
    if (path != null) await notes.moveToTrash(path);
    await _deleteRemovedFiles();
    await notes.rememberRemovedFiles(const []);
    if (mounted) _close();
  }

  /// Indente ou désindente les éléments de liste de la sélection ; sans
  /// liste, Tab ne fait rien (le curseur reste dans le texte).
  void _indentList({required bool outdent}) {
    final selection = _text.selection;
    final result = ListEditing.indent(
      _text.text,
      selection.start,
      selection.end,
      outdent: outdent,
    );
    if (result == null || result.text == _text.text) return;
    _text.value = TextEditingValue(
      text: result.text,
      selection: selection.baseOffset <= selection.extentOffset
          ? TextSelection(baseOffset: result.start, extentOffset: result.end)
          : TextSelection(baseOffset: result.end, extentOffset: result.start),
    );
  }

  void _undoChanges() {
    _text.text = _savedText;
    unawaited(_discardPendingImages());
  }

  /// Tap dans la marge ou sous le texte : ouvre le clavier et place le
  /// curseur en fin de texte.
  void _onTapOutsideText() {
    _showKeyboard();
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return CallbackShortcuts(
      bindings: {
        editorToggleBarsShortcut: _bars.toggle,
        // Demande de Bertrand du 18/12/2026.
        closeNoteShortcut: () => unawaited(_saveAndClose()),
        // Demande de Bertrand du 19/12/2026 : Tab indente une liste au lieu
        // de quitter le champ.
        indentListShortcut: () => _indentList(outdent: false),
        outdentListShortcut: () => _indentList(outdent: true),
      },
      child: Focus(
        focusNode: _shortcutsFocus,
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
                      key: const Key('editor-top-bar'),
                      visible: _bars.barsVisible,
                      child: _buildTopBar(l10n),
                    ),
                    Expanded(child: _buildBody(l10n)),
                    FadingBar(
                      key: const Key('editor-bottom-bar'),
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
          key: const Key('editor-delete'),
          tooltip: l10n.editorDelete,
          icon: const Icon(Icons.delete_outline),
          onPressed: _confirmDelete,
        ),
        const Spacer(),
        IconButton(
          key: const Key('editor-save'),
          tooltip: l10n.editorSave,
          icon: const Icon(Icons.check),
          onPressed: _saveAndClose,
        ),
      ],
    );
  }

  /// Barre du bas, demande de Bertrand du 19/12/2026 : déplacement à
  /// gauche ; vocal, image puis menu tout à droite.
  Widget _buildBottomBar(AppLocalizations l10n) {
    return Row(
      children: [
        IconButton(
          key: const Key('editor-move'),
          tooltip: l10n.editorMoveNote,
          icon: const Icon(Icons.drive_file_move_outlined),
          onPressed: _moveNote,
        ),
        const Spacer(),
        if (_voiceAvailable)
          IconButton(
            key: const Key('editor-add-voice'),
            tooltip: l10n.editorAddVoice,
            icon: const Icon(Icons.mic_none),
            onPressed: _addVoice,
          ),
        IconButton(
          key: const Key('editor-add-image'),
          tooltip: l10n.editorAddImage,
          icon: const Icon(Icons.add_photo_alternate_outlined),
          onPressed: _addImage,
        ),
        PopupMenuButton<void>(
          key: const Key('editor-menu'),
          tooltip: l10n.editorMoreActions,
          itemBuilder: (context) => [
            PopupMenuItem(
              enabled: _modified,
              onTap: _undoChanges,
              child: Text(l10n.editorUndoChanges),
            ),
            PopupMenuItem(
              key: const Key('editor-share'),
              onTap: _share,
              child: Text(l10n.editorShare),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    final style = Theme.of(context).textTheme.bodyLarge;
    final content = TextDoubleTap(
      onDoubleTap: _bars.toggle,
      builder: (context, onTap) => TextField(
        key: const Key('editor-text'),
        controller: _text,
        focusNode: _focus,
        autofocus: true,
        maxLines: null,
        keyboardType: TextInputType.multiline,
        textCapitalization: TextCapitalization.sentences,
        style: style,
        // Sans hauteur de ligne imposée : une ligne masquée (clôture d'un bloc
        // de code) ne prend presque pas de place.
        strutStyle: StrutStyle.disabled,
        inputFormatters: const [ListContinuation()],
        decoration: InputDecoration.collapsed(hintText: l10n.editorHint),
        onTap: onTap,
        onTapAlwaysCalled: true,
        onChanged: (_) => _bars.onTextInput(),
      ),
    );

    // Le détecteur de gestes est placé sous le texte, dans une pile : un tap
    // sur le texte n'atteint que le champ (placer le curseur, sélectionner un
    // mot) ; dans les marges et sous le texte, il atteint le détecteur : un tap
    // ouvre le clavier, un double tap alterne les barres (B-02, B-03, D-13).
    // Semantics : pour les lecteurs d'écran, où le double tap est un geste
    // réservé (§7.2).
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: l10n.editorToggleBars,
      onTap: _bars.toggle,
      child: LayoutBuilder(
        key: const Key('editor-area'),
        builder: (context, constraints) => SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Stack(
              children: [
                Positioned.fill(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    onTap: _onTapOutsideText,
                    onDoubleTap: _bars.toggle,
                  ),
                ),
                Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: editorMaxTextWidth,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24,
                        vertical: 16,
                      ),
                      child: content,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Retour à la ligne dans une liste : ouvre l'élément suivant, ou termine la
/// liste sur un élément vide (demande de Bertrand du 19/12/2026).
class ListContinuation extends TextInputFormatter {
  const ListContinuation();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final selection = newValue.selection;
    if (newValue.text.length != oldValue.text.length + 1 ||
        !selection.isValid ||
        !selection.isCollapsed) {
      return newValue;
    }
    final cursor = selection.baseOffset;
    if (cursor < 1 ||
        newValue.text[cursor - 1] != '\n' ||
        newValue.text.replaceRange(cursor - 1, cursor, '') != oldValue.text) {
      return newValue;
    }
    final result = ListEditing.afterNewline(newValue.text, cursor);
    if (result == null) return newValue;
    return TextEditingValue(
      text: result.text,
      selection: TextSelection.collapsed(offset: result.cursor),
    );
  }
}
