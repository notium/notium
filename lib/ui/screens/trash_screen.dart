import 'package:material_ui/material_ui.dart';

import '../../app/notes_controller.dart';
import '../../app/theme.dart';
import '../../app/voice.dart';
import '../../app/voice_device.dart';
import '../../core/notes/checklist.dart';
import '../../core/notes/front_matter.dart';
import '../../core/notes/live_markdown.dart';
import '../../core/notes/note_preview.dart';
import '../../core/notes/note_store.dart';
import '../../core/notes/note_voices.dart';
import '../../core/notes/trash_purge.dart';
import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';
import '../widgets/app_drawer.dart';
import '../widgets/empty_state.dart';
import '../widgets/live_markdown_controller.dart';
import '../widgets/voice_widgets.dart';

/// Jours restants avant la purge d'une note supprimée le [deleted], arrondis
/// au jour supérieur : une note supprimée à l'instant a encore 30 jours.
int trashDaysLeft(DateTime deleted, DateTime now) {
  final left = trashRetention - now.difference(deleted);
  if (left.isNegative) return 0;
  return (left.inMicroseconds / Duration.microsecondsPerDay).ceil();
}

/// Restaure des notes de la corbeille et le signale. Rend vrai si c'est fait.
Future<bool> restoreFromTrash(BuildContext context, List<String> paths) => _run(
  context,
  () => NotesScope.read(context).restore(paths),
  AppLocalizations.of(context).trashRestored(paths.length),
);

/// Supprime définitivement des notes de la corbeille, après confirmation
/// (S16). Rend vrai si c'est fait.
Future<bool> deleteFromTrash(BuildContext context, List<String> paths) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(l10n.trashDeleteForeverConfirm(paths.length)),
      content: Text(l10n.trashDeleteForeverDetail),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(MaterialLocalizations.of(context).cancelButtonLabel),
        ),
        FilledButton(
          key: const Key('trash-confirm-delete'),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(l10n.trashDeleteForever),
        ),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return false;
  return _run(
    context,
    () => NotesScope.read(context).deleteForever(paths),
    l10n.trashDeleted(paths.length),
  );
}

Future<bool> _run(
  BuildContext context,
  Future<void> Function() action,
  String done,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final failed = AppLocalizations.of(context).trashActionFailed;
  try {
    await action();
    messenger.showSnackBar(SnackBar(content: Text(done)));
    return true;
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(failed)));
    return false;
  }
}

/// Corbeille (S16) : notes supprimées, avec la date de suppression et les
/// jours restants avant la purge.
///
/// Un tap ouvre la note en lecture, avec les actions restaurer et supprimer
/// définitivement. Un appui long, ou un clic droit sur PC (§7.1), démarre la
/// sélection de plusieurs notes, sur lesquelles les mêmes actions s'appliquent
/// en un seul commit (D-29) : restaurer et supprimer définitivement, rien
/// d'autre (demande de Bertrand le 18/12/2026). La purge automatique (§8.1)
/// est faite par [NotesController.purgeTrash].
class TrashScreen extends StatefulWidget {
  const TrashScreen({super.key, this.now});

  /// Horloge, pour les tests.
  final DateTime Function()? now;

  @override
  State<TrashScreen> createState() => _TrashScreenState();
}

class _TrashScreenState extends State<TrashScreen> {
  final _selected = <String>{};

  bool get _selecting => _selected.isNotEmpty;

  void _toggle(String path) => setState(() {
    if (!_selected.remove(path)) _selected.add(path);
  });

  void _open(Note note) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => TrashNoteScreen(note: note)));

  Future<void> _restoreSelected() async {
    if (await restoreFromTrash(context, _selected.toList()) && mounted) {
      setState(_selected.clear);
    }
  }

  Future<void> _deleteSelected() async {
    if (await deleteFromTrash(context, _selected.toList()) && mounted) {
      setState(_selected.clear);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final trash = NotesScope.of(context).trash;
    // Une note qui a quitté la corbeille ne reste pas sélectionnée.
    _selected.retainAll(trash.map((n) => n.path));
    final now = (widget.now ?? DateTime.now)();
    return PopScope(
      canPop: !_selecting,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(_selected.clear);
      },
      child: Scaffold(
        appBar: _selecting
            ? AppBar(
                leading: IconButton(
                  key: const Key('trash-cancel-selection'),
                  tooltip: l10n.trashCancelSelection,
                  icon: const Icon(Icons.close),
                  onPressed: () => setState(_selected.clear),
                ),
                title: Text(l10n.trashSelected(_selected.length)),
                actions: [
                  IconButton(
                    key: const Key('trash-restore'),
                    tooltip: l10n.trashRestore,
                    icon: const Icon(Icons.restore_from_trash_outlined),
                    onPressed: _restoreSelected,
                  ),
                  IconButton(
                    key: const Key('trash-delete-forever'),
                    tooltip: l10n.trashDeleteForever,
                    icon: const Icon(Icons.delete_forever_outlined),
                    onPressed: _deleteSelected,
                  ),
                ],
              )
            : AppBar(title: Text(l10n.trashTitle)),
        drawer: _selecting ? null : const AppDrawer(),
        body: AltOpensMenu(
          child: trash.isEmpty
              ? EmptyState(icon: Icons.delete_outline, message: l10n.trashEmpty)
              : ListView.builder(
                  itemCount: trash.length,
                  itemBuilder: (context, i) {
                    final note = trash[i];
                    return _TrashTile(
                      note,
                      now: now,
                      selecting: _selecting,
                      selected: _selected.contains(note.path),
                      onTap: () =>
                          _selecting ? _toggle(note.path) : _open(note),
                      onSelect: () => _toggle(note.path),
                    );
                  },
                ),
        ),
      ),
    );
  }
}

class _TrashTile extends StatelessWidget {
  const _TrashTile(
    this.note, {
    required this.now,
    required this.selecting,
    required this.selected,
    required this.onTap,
    required this.onSelect,
  });

  final Note note;
  final DateTime now;
  final bool selecting;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final date = MaterialLocalizations.of(context)
        .formatMediumDate(note.modified);
    final firstLine = notePreview(note.text).split('\n').first;
    return GestureDetector(
      // Clic droit sur PC : équivalent de l'appui long (§7.1).
      onSecondaryTap: onSelect,
      child: ListTile(
        key: ValueKey('trash-${note.path}'),
        selected: selected,
        // Sélection lisible sur fond sombre : fond éclairci, texte blanc.
        selectedColor: Colors.white,
        selectedTileColor: NotiumColors.selection,
        leading: selecting
            ? Checkbox(
                key: ValueKey('trash-check-${note.path}'),
                value: selected,
                semanticLabel: l10n.trashSelect,
                onChanged: (_) => onSelect(),
              )
            : Icon(
                isChecklistNote(note.text)
                    ? Icons.checklist
                    : Icons.description_outlined,
              ),
        title: Text(firstLine, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          l10n.trashDeletedOn(date, trashDaysLeft(note.modified, now)),
        ),
        onTap: onTap,
        onLongPress: onSelect,
      ),
    );
  }
}

/// Une note de la corbeille, en lecture seule, avec ses deux actions (S16).
/// Elle a le même rendu que dans l'éditeur, lecteurs des enregistrements
/// vocaux compris (demande de Bertrand du 24/12/2026).
class TrashNoteScreen extends StatefulWidget {
  const TrashNoteScreen({
    super.key,
    required this.note,
    this.voice = deviceVoiceServices,
  });

  final Note note;
  final VoiceServices voice;

  @override
  State<TrashNoteScreen> createState() => _TrashNoteScreenState();
}

class _TrashNoteScreenState extends State<TrashNoteScreen> {
  Note get note => widget.note;

  late final _text = LiveMarkdownController(
    text: FrontMatter.split(note.text).body,
    embedBuilder: _embed,
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Widget _embed(BuildContext context, LiveEmbed embed) {
    switch (embed) {
      case LiveImage(:final source, :final alt):
        return _image(context, source, alt);
      case LiveVoice(:final source):
        final file = NotesScope.read(context).voiceFile(source);
        if (file == null) return Text('${NoteVoices.marker}($source)');
        return VoicePlayerTile(file: file, player: widget.voice.player);
      case LiveRule() || LiveCheckbox() || LiveQuoteBar() || LiveNumber():
        // Dessinés par le contrôleur du texte.
        return const SizedBox.shrink();
    }
  }

  /// Les images restent à leur place tant que la note est dans la corbeille
  /// (§8.1) : elles se résolvent depuis le dossier d'origine de la note.
  Widget _image(BuildContext context, String source, String alt) {
    final file = NotesScope.read(context)
        .imageFile(source, notePath: note.path);
    final missing = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.broken_image_outlined),
        const SizedBox(width: 8),
        Flexible(child: Text(AppLocalizations.of(context).imageNotFound)),
      ],
    );
    if (file == null || !file.existsSync()) return missing;
    return Image.file(
      file,
      key: ValueKey('trash-image-${file.path}'),
      semanticLabel: alt,
      errorBuilder: (_, _, _) => missing,
    );
  }

  Future<void> _then(BuildContext context, Future<bool> action) async {
    if (await action && context.mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final checklist = isChecklistNote(note.text);
    final title = checklist ? ChecklistNote.parse(note.text).title : '';
    return Scaffold(
      appBar: AppBar(
        title: Text(title.isEmpty ? l10n.trashTitle : title),
        actions: [
          IconButton(
            key: const Key('trash-note-restore'),
            tooltip: l10n.trashRestore,
            icon: const Icon(Icons.restore_from_trash_outlined),
            onPressed: () =>
                _then(context, restoreFromTrash(context, [note.path])),
          ),
          IconButton(
            key: const Key('trash-note-delete-forever'),
            tooltip: l10n.trashDeleteForever,
            icon: const Icon(Icons.delete_forever_outlined),
            onPressed: () =>
                _then(context, deleteFromTrash(context, [note.path])),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: TextField(
              key: const Key('trash-note-text'),
              controller: _text,
              readOnly: true,
              maxLines: null,
              style: Theme.of(context).textTheme.bodyLarge,
              strutStyle: StrutStyle.disabled,
              decoration: const InputDecoration.collapsed(hintText: ''),
            ),
          ),
        ),
      ),
    );
  }
}
