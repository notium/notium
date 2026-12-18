import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../l10n/app_localizations.dart';
import '../widgets/coming_soon.dart';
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

/// Éditeur de note (S03) : saisie sans champ titre, mode lecture, barres
/// masquées par défaut (mode zen).
///
/// L'enregistrement, le brouillon et la suppression réels seront branchés
/// sur la couche des notes (`lib/core/`).
class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, this.initialText = ''});

  final String initialText;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final _text = TextEditingController(text: widget.initialText);
  final _focus = FocusNode();
  final _bars = EditorBarsController();
  bool _reading = false;

  bool get _modified => _text.text != widget.initialText;

  @override
  void initState() {
    super.initState();
    _lastText = _text.text;
    _text.addListener(_onTextChanged);
  }

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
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

  void _close() {
    // TODO(core): enregistrer la note si elle est modifiée et non vide
    // (CA-S03-7), créer le commit, supprimer le brouillon (§8.2).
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
    // TODO(core): déplacer la note vers la corbeille (§8.1).
    if (confirmed == true && mounted) _close();
  }

  void _undoChanges() => _text.text = widget.initialText;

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
      bindings: {editorToggleBarsShortcut: _bars.toggle},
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
                onPressed: _close,
              )
            : IconButton(
                key: const Key('editor-close'),
                tooltip: l10n.editorClose,
                icon: const Icon(Icons.close),
                onPressed: _close,
              ),
        const Spacer(),
        IconButton(
          key: const Key('editor-toggle-mode'),
          tooltip: _reading ? l10n.editorEditMode : l10n.editorReadMode,
          icon: Icon(
            _reading ? Icons.edit_outlined : Icons.visibility_outlined,
          ),
          onPressed: () => setState(() => _reading = !_reading),
        ),
        IconButton(
          tooltip: l10n.editorDelete,
          icon: const Icon(Icons.delete_outline),
          onPressed: _confirmDelete,
        ),
      ],
    );
  }

  Widget _buildBottomBar(AppLocalizations l10n) {
    return Row(
      children: [
        if (!_reading)
          IconButton(
            tooltip: l10n.editorAddImage,
            icon: const Icon(Icons.add_photo_alternate_outlined),
            onPressed: () => showComingSoon(context),
          ),
        IconButton(
          tooltip: l10n.editorMoveNote,
          icon: const Icon(Icons.drive_file_move_outlined),
          onPressed: () => showComingSoon(context),
        ),
        const Spacer(),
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
              onTap: () => showComingSoon(this.context),
              child: Text(l10n.editorShare),
            ),
            CheckedPopupMenuItem(
              key: const Key('editor-zen-toggle'),
              checked: _bars.zenMode,
              onTap: () => _bars.setZenMode(!_bars.zenMode),
              child: Text(l10n.editorZenMode),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBody(AppLocalizations l10n) {
    final style = Theme.of(context).textTheme.bodyLarge;
    final Widget content = _reading
        // TODO: rendu Markdown (flutter_markdown_plus, Annexe C.4).
        ? SelectableText(_text.text, style: style)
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
