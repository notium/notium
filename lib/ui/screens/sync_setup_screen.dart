import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../widgets/sync_step.dart';
import 'sync_github_screen.dart';
import 'sync_manual_screen.dart';

/// Assistant de configuration de la synchronisation (S13, D-57), étape 1 :
/// ce que la personne y gagne.
class SyncSetupScreen extends StatelessWidget {
  const SyncSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final texts = Theme.of(context).textTheme;
    return SyncStep(
      number: 1,
      title: l10n.syncIntroTitle,
      children: [
        Text(l10n.syncIntroBody, style: texts.bodyLarge),
        const SizedBox(height: 16),
        Text(
          l10n.syncIntroGit,
          style: texts.bodyMedium?.copyWith(color: Colors.white70),
        ),
        const SizedBox(height: 32),
        FilledButton(
          key: const Key('sync-continue'),
          onPressed: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const SyncServiceScreen()),
          ),
          child: Text(l10n.syncContinue),
        ),
      ],
    );
  }
}

/// Étape 2 : GitHub, conseillé et automatisé, ou la configuration manuelle.
class SyncServiceScreen extends StatelessWidget {
  const SyncServiceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    void open(Widget screen) =>
        Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => screen));
    return SyncStep(
      number: 2,
      title: l10n.syncServiceTitle,
      children: [
        _Service(
          key: const Key('sync-service-github'),
          name: 'GitHub',
          badge: l10n.syncServiceRecommended,
          description: l10n.syncServiceGitHub,
          onTap: () => open(const SyncGitHubScreen()),
        ),
        const SizedBox(height: 16),
        _Service(
          key: const Key('sync-service-manual'),
          name: l10n.syncServiceManual,
          description: l10n.syncServiceManualBody,
          onTap: () => open(const SyncManualScreen()),
        ),
      ],
    );
  }
}

class _Service extends StatelessWidget {
  const _Service({
    super.key,
    required this.name,
    required this.description,
    required this.onTap,
    this.badge,
  });

  final String name;
  final String? badge;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.surfaceContainerHighest,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(name, style: theme.textTheme.titleLarge),
                        if (badge case final badge?)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              child: Text(
                                badge,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: theme.colorScheme.onPrimary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(description, style: theme.textTheme.bodyMedium),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
