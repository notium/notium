import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/image_picking.dart';
import '../../app/note_sharing.dart';
import '../../app/notes_controller.dart';
import '../../app/settings/app_settings.dart';
import '../../app/routes.dart';
import '../../app/voice.dart';
import '../../app/voice_device.dart';
import '../../core/notes/front_matter.dart';
import '../../core/notes/note_images.dart';
import '../../core/notes/note_voices.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/folder_dialogs.dart';
import '../widgets/note_markdown.dart';
import '../widgets/share_note.dart';
import '../widgets/voice_widgets.dart';
import 'editor_bars_controller.dart';

/// Durée du fondu des barres (B-05).
const editorBarsFadeDuration = Duration(milliseconds: 500);

/// Largeur maximale du texte, pour rester lisible sur grand écran (§7.1).
const editorMaxTextWidth = 720.0;

/// Raccourci clavier qui affiche ou masque les barres (CA-7.2-1).
const editorToggleBarsShortcut = SingleActivator(
  LogicalKeyboardKey.period,
  control: true,
);

/// Éditeur de note (S03) : saisie sans champ titre, mode lecture rendu en
/// Markdown, barres masquées à l'ouverture et pendant la saisie.
///
/// La note est enregistrée à la fermeture et au passage en arrière-plan. Le
/// brouillon automatique (§8.2) reste à faire.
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
  /// En-tête YAML de la note (notes de notium-v1) : invisible dans l'éditeur
  /// et en lecture, remis tel quel à l'enregistrement (§10).
  late final FrontMatter _front = FrontMatter.split(widget.initialText);
  late final _text = TextEditingController(text: _front.body);
  final _focus = FocusNode();

  /// Garde les raccourcis actifs en mode lecture, quand le champ de saisie
  /// n'est plus affiché.
  final _shortcutsFocus = FocusNode(debugLabel: 'editor-shortcuts');
  final _bars = EditorBarsController();
  bool _reading = false;

  late String? _path = widget.path;
  late String? _folder = widget.folder;
  late String _savedText = _front.body;

  /// Images copiées dans `.notium_img` depuis le dernier enregistrement :
  /// commitées avec la note, ou retirées si la note ne les garde pas.
  final _pendingImages = <String>[];
  Future<void> _saving = Future.value();
  late final AppLifecycleListener _lifecycle;

  bool get _modified => _text.text != _savedText;

  @override
  void initState() {
    super.initState();
    _lastText = _text.text;
    _text.addListener(_onTextChanged);
    _lifecycle = AppLifecycleListener(onHide: () => unawaited(_save()));
    unawaited(_checkVoice());
  }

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
      setState(() {}); // ✓ / ✕ et menu ⋮ dépendent de l'état modifié.
    }
  }

  /// Enregistre la note si elle est modifiée. Les appels se suivent : le
  /// second voit le chemin que le premier a créé.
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
    final text = _text.text;
    final messenger = ScaffoldMessenger.of(context);
    final failed = AppLocalizations.of(context).editorSaveFailed;
    try {
      final images = List.of(_pendingImages);
      _path = await NotesScope.read(context).save(
        _front.header + text,
        path: _path,
        images: images,
        folder: _folder,
      );
      _savedText = _path == null ? '' : text;
      if (_path != null) _pendingImages.removeWhere(images.contains);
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
    if (await _save() && mounted) {
      await _discardPendingImages();
      if (mounted) _close();
    }
  }

  /// Retire les images ajoutées puis abandonnées (annulation, suppression).
  Future<void> _discardPendingImages() async {
    if (_pendingImages.isEmpty) return;
    final images = List.of(_pendingImages);
    _pendingImages.clear();
    await NotesScope.read(context).discardImages(images);
  }

  /// Ajoute une image en fin de note (§8.3) : photo ou galerie sur Android,
  /// fichier sur PC.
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
      _text.text = NoteImages.append(
        _text.text,
        NoteImages.markdownLine(NoteImages.keywordPath(path)),
      );
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.editorImageFailed)));
    }
  }

  /// Enregistre un message vocal et l'ajoute en fin de note, comme une
  /// image (demande de Bertrand du 18/12/2026).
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
    _text.text = NoteVoices.append(
      _text.text,
      NoteVoices.markdownLine(NoteVoices.keywordPath(path)),
    );
    _text.selection = TextSelection.collapsed(offset: _text.text.length);
  }

  /// Partage la note telle qu'elle est affichée, modifications comprises.
  Future<void> _share() => shareNote(
    context,
    text: _front.header + _text.text,
    body: _text.text,
    notePath: _path,
    sharing: widget.sharing(),
  );

  /// Mode lecture : le Markdown de la note, avec un lecteur à la place de
  /// chaque `{{Voice}}(…)`.
  Widget _buildReading() {
    final text = _text.text;
    final parts = <Widget>[];
    var start = 0;
    void markdown(String chunk) {
      if (chunk.trim().isEmpty) return;
      parts.add(NoteMarkdown(text: chunk, imageBuilder: _buildImage));
    }

    for (final m in NoteVoices.link.allMatches(text)) {
      markdown(text.substring(start, m.start));
      final file = NotesScope.read(context).voiceFile(m[1]!);
      parts.add(
        file == null
            ? Text(m[0]!)
            : VoicePlayerTile(file: file, player: widget.voice.player),
      );
      start = m.end;
    }
    markdown(text.substring(start));
    return Column(
      key: const Key('editor-markdown'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: parts,
    );
  }

  /// Image du mode lecture : fichier local résolu par le mot-clé (§8.3).
  Widget _buildImage(Uri uri, String? alt) {
    final file = NotesScope.read(context)
        .imageFile(uri.toString(), notePath: _path);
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
    if (mounted) _close();
  }

  /// Bascule entre édition et lecture (bouton, ou Ctrl+Tab). Le focus suit :
  /// le texte en édition, l'écran en lecture, pour que les raccourcis
  /// restent actifs.
  void _toggleReading() {
    setState(() => _reading = !_reading);
    if (_reading) {
      _shortcutsFocus.requestFocus();
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_reading) _focus.requestFocus();
      });
    }
  }

  void _undoChanges() {
    _text.text = _savedText;
    unawaited(_discardPendingImages());
  }

  /// Tap dans la marge ou sous le texte : affiche les barres et place le
  /// curseur en fin de texte.
  void _onTapOutsideText() {
    _bars.onTap();
    if (!_reading) {
      _focus.requestFocus();
      _text.selection = TextSelection.collapsed(offset: _text.text.length);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return CallbackShortcuts(
      bindings: {
        editorToggleBarsShortcut: _bars.toggle,
        // Demande de Bertrand du 18/12/2026.
        for (final shortcut in closeNoteShortcuts)
          shortcut: () => unawaited(_saveAndClose()),
        toggleReadingShortcut: _toggleReading,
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
                    _FadingBar(
                      key: const Key('editor-top-bar'),
                      visible: _bars.barsVisible,
                      child: _buildTopBar(l10n),
                    ),
                    Expanded(child: _buildBody(l10n)),
                    _FadingBar(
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

  Widget _buildTopBar(AppLocalizations l10n) {
    return Row(
      children: [
        _modified
            ? IconButton(
                key: const Key('editor-save'),
                tooltip: l10n.editorSave,
                icon: const Icon(Icons.check),
                onPressed: _saveAndClose,
              )
            : IconButton(
                key: const Key('editor-close'),
                tooltip: l10n.editorClose,
                icon: const Icon(Icons.close),
                onPressed: _saveAndClose,
              ),
        const Spacer(),
        IconButton(
          key: const Key('editor-toggle-mode'),
          tooltip: _reading ? l10n.editorEditMode : l10n.editorReadMode,
          icon: Icon(
            _reading ? Icons.edit_outlined : Icons.visibility_outlined,
          ),
          onPressed: _toggleReading,
        ),
        IconButton(
          tooltip: l10n.editorDelete,
          icon: const Icon(Icons.delete_outline),
          onPressed: _confirmDelete,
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
        if (!_reading && _voiceAvailable)
          IconButton(
            key: const Key('editor-add-voice'),
            tooltip: l10n.editorAddVoice,
            icon: const Icon(Icons.mic_none),
            onPressed: _addVoice,
          ),
        if (!_reading)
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
    final Widget content = _reading
        ? _buildReading()
        : TextField(
            key: const Key('editor-text'),
            controller: _text,
            focusNode: _focus,
            autofocus: true,
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            style: style,
            decoration: InputDecoration.collapsed(hintText: l10n.editorHint),
            onTap: _bars.onTap,
            onChanged: (_) => _bars.onTextInput(),
          );

    // Le détecteur de gestes est placé sous le texte, dans une pile : un tap
    // ou un double tap sur le texte n'atteint que le champ (placer le curseur,
    // sélectionner un mot) ; dans les marges et sous le texte, il atteint le
    // détecteur, qui affiche ou alterne les barres (B-02, B-03, D-13).
    return LayoutBuilder(
      key: const Key('editor-area'),
      builder: (context, constraints) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: constraints.maxHeight),
          child: Stack(
            children: [
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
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
    );
  }
}

/// Barre qui apparaît et disparaît en fondu ; masquée, elle ne reçoit aucun
/// toucher (B-05).
class _FadingBar extends StatelessWidget {
  const _FadingBar({super.key, required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeFocus(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: editorBarsFadeDuration,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: child,
          ),
        ),
      ),
    );
  }
}
