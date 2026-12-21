import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../app/notes_controller.dart';
import '../../app/theme.dart';
import '../../core/git/git_engine.dart';
import '../../core/notes/line_diff.dart';
import '../../core/notes/note_preview.dart';
import '../../l10n/app_localizations.dart';

/// Titre d'une note en conflit : sa première ligne, sinon son nom de fichier.
String conflictTitle(SyncConflict conflict) {
  for (final text in [conflict.local, conflict.remote]) {
    if (text == null) continue;
    final first = notePreview(text).split('\n').first.trim();
    if (first.isNotEmpty) return first;
  }
  return p.basenameWithoutExtension(conflict.path);
}

/// Libellé d'un choix, selon qu'une des deux versions est une suppression.
String conflictChoiceLabel(
  AppLocalizations l10n,
  SyncConflict conflict,
  ConflictChoice choice,
) => switch (choice) {
  ConflictChoice.local when conflict.local == null => l10n.conflictKeepDeletion,
  ConflictChoice.remote when conflict.remote == null =>
    l10n.conflictKeepDeletion,
  ConflictChoice.local when conflict.remote == null => l10n.conflictKeepNote,
  ConflictChoice.remote when conflict.local == null => l10n.conflictKeepNote,
  ConflictChoice.local => l10n.conflictKeepLocal,
  ConflictChoice.remote => l10n.conflictKeepRemote,
  ConflictChoice.both => l10n.conflictKeepBoth,
};

/// Choix proposés : « garder les deux » n'a de sens que si les deux versions
/// existent.
List<ConflictChoice> conflictChoices(SyncConflict conflict) =>
    conflict.local == null || conflict.remote == null
    ? const [ConflictChoice.remote, ConflictChoice.local]
    : ConflictChoice.values;

/// S14 : les notes modifiées ici et sur un autre appareil. Chacune s'ouvre
/// pour voir les deux versions avant de choisir ; « Appliquer » enregistre
/// tous les choix en une fois (demande de Bertrand du 18/12/2026).
class ConflictScreen extends StatefulWidget {
  const ConflictScreen({super.key});

  @override
  State<ConflictScreen> createState() => _ConflictScreenState();
}

class _ConflictScreenState extends State<ConflictScreen> {
  final _choices = <String, ConflictChoice>{};
  bool _applying = false;

  Future<void> _open(SyncConflict conflict) async {
    final choice = await Navigator.of(context).push<ConflictChoice>(
      MaterialPageRoute(
        builder: (_) => ConflictNoteScreen(
          conflict: conflict,
          chosen: _choices[conflict.path],
        ),
      ),
    );
    if (choice != null && mounted) {
      setState(() => _choices[conflict.path] = choice);
    }
  }

  Future<void> _apply(NotesController notes) async {
    setState(() => _applying = true);
    final bool done;
    try {
      done = await notes.resolveConflicts(Map.of(_choices));
    } catch (_) {
      // Une autre erreur que des notes changées : les choix restent
      // (bug du 18/12/2026).
      if (!mounted) return;
      setState(() => _applying = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).conflictFailed)),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _applying = false);
    if (done) {
      Navigator.of(context).pop();
    } else {
      _choices.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).conflictChanged)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final notes = NotesScope.of(context);
    final conflicts = notes.conflicts;
    // Un choix ne vaut que pour un conflit encore présent.
    _choices.removeWhere((path, _) => !conflicts.any((c) => c.path == path));
    final ready =
        conflicts.isNotEmpty &&
        conflicts.every((c) => _choices.containsKey(c.path));
    return Scaffold(
      appBar: AppBar(title: Text(l10n.conflictTitle)),
      body: conflicts.isEmpty
          ? Center(child: Text(l10n.conflictNone))
          : ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(l10n.conflictIntro),
                ),
                for (final conflict in conflicts)
                  ListTile(
                    key: Key('conflict-${conflict.path}'),
                    title: Text(
                      conflictTitle(conflict),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(switch (_choices[conflict.path]) {
                      null => l10n.conflictPending,
                      final choice => conflictChoiceLabel(
                        l10n,
                        conflict,
                        choice,
                      ),
                    }),
                    leading: Icon(
                      _choices.containsKey(conflict.path)
                          ? Icons.check_circle_outline
                          : Icons.sync_problem,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => _open(conflict),
                  ),
              ],
            ),
      bottomNavigationBar: conflicts.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  key: const Key('conflict-apply'),
                  onPressed: ready && !_applying ? () => _apply(notes) : null,
                  child: Text(l10n.conflictApply),
                ),
              ),
            ),
    );
  }
}

/// Une note en conflit : l'une ou l'autre version à l'écran, les lignes qui
/// diffèrent surlignées, puis le choix. Rend le choix à l'écran précédent.
class ConflictNoteScreen extends StatefulWidget {
  const ConflictNoteScreen({super.key, required this.conflict, this.chosen});

  final SyncConflict conflict;

  /// Choix déjà fait pour cette note, s'il y en a un.
  final ConflictChoice? chosen;

  @override
  State<ConflictNoteScreen> createState() => _ConflictNoteScreenState();
}

class _ConflictNoteScreenState extends State<ConflictNoteScreen> {
  late bool _local = widget.chosen != ConflictChoice.remote;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final conflict = widget.conflict;
    final shown = _local ? conflict.local : conflict.remote;
    final other = _local ? conflict.remote : conflict.local;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          conflictTitle(conflict),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: true,
                  label: Text(
                    l10n.conflictShowLocal,
                    key: const Key('conflict-show-local'),
                  ),
                  icon: const Icon(Icons.smartphone),
                ),
                ButtonSegment(
                  value: false,
                  label: Text(
                    l10n.conflictShowRemote,
                    key: const Key('conflict-show-remote'),
                  ),
                  icon: const Icon(Icons.devices_other),
                ),
              ],
              selected: {_local},
              onSelectionChanged: (value) =>
                  setState(() => _local = value.single),
            ),
          ),
          Expanded(
            child: shown == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _local
                            ? l10n.conflictDeletedHere
                            : l10n.conflictDeletedThere,
                        key: const Key('conflict-deleted'),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : _Version(
                    key: ValueKey(_local),
                    text: shown,
                    changed: other == null
                        ? const {}
                        : changedLines(shown, other),
                  ),
          ),
          if (shown != null && other != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                l10n.conflictDiffHint,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final choice in conflictChoices(conflict))
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: _choiceButton(l10n, choice),
                ),
              if (conflictChoices(conflict).contains(ConflictChoice.both))
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    l10n.conflictBothHint,
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _choiceButton(AppLocalizations l10n, ConflictChoice choice) {
    final label = Text(conflictChoiceLabel(l10n, widget.conflict, choice));
    void pick() => Navigator.of(context).pop(choice);
    final key = Key('conflict-keep-${choice.name}');
    return widget.chosen == choice
        ? FilledButton.icon(
            key: key,
            onPressed: pick,
            icon: const Icon(Icons.check),
            label: label,
          )
        : OutlinedButton(key: key, onPressed: pick, child: label);
  }
}

/// Le texte brut d'une version, ses lignes [changed] surlignées.
class _Version extends StatelessWidget {
  const _Version({super.key, required this.text, required this.changed});

  final String text;
  final Set<int> changed;

  @override
  Widget build(BuildContext context) {
    final lines = text.split('\n');
    return Scrollbar(
      child: ListView.builder(
        key: const Key('conflict-text'),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: lines.length,
        itemBuilder: (context, i) {
          final marked = changed.contains(i);
          return Container(
            key: marked ? Key('conflict-changed-$i') : null,
            color: marked ? NotiumColors.accent80 : null,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            // Sur l'accent doré, le texte prend le gris du fond (contraste).
            child: SelectableText(
              lines[i],
              style: marked
                  ? const TextStyle(color: NotiumColors.onAccent)
                  : null,
            ),
          );
        },
      ),
    );
  }
}
