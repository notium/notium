import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../app/routes.dart';
import '../../app/settings/app_settings.dart';
import '../../l10n/app_localizations.dart';

/// Présentation en trois pages (S02), affichée une seule fois.
class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _pageCount = 3;
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Termine la présentation et ouvre l'écran [route].
  Future<void> _finish(String route) async {
    final settings = SettingsScope.of(context);
    final navigator = Navigator.of(context);
    await settings.completeOnboarding();
    navigator.pushReplacementNamed(route);
  }

  void _next() => _controller.nextPage(
    duration: const Duration(milliseconds: 300),
    curve: Curves.easeOut,
  );

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final pages = [
      (
        Icons.self_improvement,
        l10n.onboardingPage1Title,
        l10n.onboardingPage1Body,
      ),
      (Icons.edit_note, l10n.onboardingPage2Title, l10n.onboardingPage2Body),
      (
        Icons.description_outlined,
        l10n.onboardingPage3Title,
        l10n.onboardingPage3Body,
      ),
    ];
    final isLast = _page == _pageCount - 1;
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: [
                  for (final (icon, title, body) in pages)
                    _OnboardingPage(icon: icon, title: title, body: body),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              // Chaque bouton prend la largeur de son texte ; les points restent
              // au centre tant qu'il y a la place (bug du 29/12/2026).
              child: SizedBox(
                height: math.max(
                  kMinInteractiveDimension,
                  MediaQuery.textScalerOf(context).scale(20) + 16,
                ),
                child: NavigationToolbar(
                  middleSpacing: 8,
                  leading: isLast
                      ? null
                      : Center(
                          widthFactor: 1,
                          child: TextButton(
                            // « Passer » : directement une nouvelle note (§4.2).
                            onPressed: () => _finish(Routes.newNote),
                            child: Text(l10n.onboardingSkip),
                          ),
                        ),
                  middle: Row(
                    key: const Key('onboarding-dots'),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < _pageCount; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          width: i == _page ? 12 : 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: i == _page
                                ? scheme.primary
                                : scheme.onSurface.withValues(alpha: 0.3),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                  trailing: FilledButton(
                    // « Commencer » : la liste des notes (D-67).
                    onPressed: isLast ? () => _finish(Routes.notes) : _next,
                    child: Text(
                      isLast ? l10n.onboardingStart : l10n.onboardingNext,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingPage extends StatelessWidget {
  const _OnboardingPage({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 72),
              const SizedBox(height: 32),
              Text(
                title,
                style: text.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Text(body, style: text.bodyLarge, textAlign: TextAlign.center),
            ],
          ),
        ),
      ),
    );
  }
}
