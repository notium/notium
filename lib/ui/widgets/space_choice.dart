import 'package:material_ui/material_ui.dart';

import '../../app/github_setup.dart';
import '../../core/github/github_api.dart';
import '../../l10n/app_localizations.dart';

/// « Où garder vos notes ? » (S13, D-65) : créer un espace, ou en choisir un.
class SpaceChoice extends StatefulWidget {
  const SpaceChoice({
    super.key,
    required this.setup,
    required this.name,
    required this.onOpenGitHub,
    required this.onSubmitted,
  });

  final GitHubSetup setup;

  /// Nom d'un nouvel espace, demandé seulement si `notium-notes` est pris.
  final TextEditingController name;
  final VoidCallback onOpenGitHub;
  final VoidCallback onSubmitted;

  @override
  State<SpaceChoice> createState() => _SpaceChoiceState();
}

class _SpaceChoiceState extends State<SpaceChoice> {
  bool _showOthers = false;

  /// Valeur de « Créer un nouvel espace ». Aucun espace n'a un nom vide.
  static const _new = '';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final texts = Theme.of(context).textTheme;
    final setup = widget.setup;
    final others = setup.otherSpaces;
    final problem = setup.problem;
    final hidden = problem == GitHubChoiceProblem.hiddenSpace;
    final nameError = switch (problem) {
      GitHubChoiceProblem.invalidName => l10n.syncChooseNameInvalid,
      GitHubChoiceProblem.takenName => l10n.syncChooseNameTaken,
      _ => null,
    };
    final message = switch (problem) {
      GitHubChoiceProblem.hiddenSpace => l10n.syncChooseHidden(githubSpaceName),
      GitHubChoiceProblem.foreign => l10n.syncChooseForeignPicked,
      GitHubChoiceProblem.unavailable => l10n.syncChooseUnavailable,
      _ => null,
    };
    // Un espace choisi reste toujours visible.
    final showOthers =
        _showOthers || others.any((space) => space.name == setup.selected);
    final creating = setup.selected == null;

    Widget group(List<Widget> children) => Card(
      margin: EdgeInsets.zero,
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    Widget tile(GitHubSpace space) {
      final reason = switch (space.state) {
        GitHubSpaceState.usable => null,
        GitHubSpaceState.public => l10n.syncChoosePublic,
        GitHubSpaceState.archived => l10n.syncChooseArchived,
        _ => l10n.syncChooseForeign,
      };
      return RadioListTile<String>(
        key: Key('sync-space-${space.name}'),
        value: space.name,
        enabled: reason == null,
        title: Text(space.name),
        subtitle: reason == null ? null : Text(reason),
      );
    }

    return RadioGroup<String>(
      groupValue: setup.selected ?? _new,
      onChanged: (name) => setup.select(name == _new ? null : name),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text.rich(
            TextSpan(
              text: '${l10n.syncChooseAccount} ',
              children: [
                TextSpan(
                  text: setup.account,
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ],
            ),
            key: const Key('sync-choose-account'),
            style: texts.bodyLarge,
          ),
          const SizedBox(height: 8),
          Text(l10n.syncChooseHelp, style: texts.bodyLarge),
          const SizedBox(height: 16),
          if (message != null) ...[
            Text(
              message,
              key: const Key('sync-choose-problem'),
              style: texts.bodyLarge?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            ),
            if (hidden)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton(
                  key: const Key('sync-open-github'),
                  onPressed: widget.onOpenGitHub,
                  child: Text(l10n.syncOpenGitHub),
                ),
              ),
            const SizedBox(height: 16),
          ],
          group([
            if (setup.usualSpace case final usual?) tile(usual),
            RadioListTile<String>(
              key: const Key('sync-space-new'),
              value: _new,
              title: Text(l10n.syncChooseNew),
              subtitle: setup.nameNeeded
                  ? null
                  : Text(l10n.syncChooseNewDetail(githubSpaceName)),
            ),
            if (creating && setup.nameNeeded)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: TextField(
                  key: const Key('sync-space-name'),
                  controller: widget.name,
                  autocorrect: false,
                  enableSuggestions: false,
                  onSubmitted: (_) => widget.onSubmitted(),
                  decoration: InputDecoration(
                    labelText: l10n.syncChooseName,
                    errorText: nameError,
                    errorMaxLines: 4,
                  ),
                ),
              ),
          ]),
          const SizedBox(height: 8),
          if (others.isNotEmpty && !showOthers)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('sync-choose-others'),
                onPressed: () => setState(() => _showOthers = true),
                child: Text(l10n.syncChooseOthers(others.length)),
              ),
            ),
          if (showOthers) ...[
            const SizedBox(height: 8),
            group([for (final space in others) tile(space)]),
            const SizedBox(height: 8),
          ],
          if (!setup.listComplete)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                key: const Key('sync-choose-missing'),
                onPressed: widget.onOpenGitHub,
                child: Text(
                  setup.usualSpace == null && others.isEmpty
                      ? l10n.syncChooseExisting
                      : l10n.syncChooseMissing,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
