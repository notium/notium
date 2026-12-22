import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'app_version.dart';
import 'locale.dart';
import 'notes_controller.dart';
import 'routes.dart';
import 'settings/app_settings.dart';
import 'theme.dart';

/// Racine de l'application.
class NotiumApp extends StatelessWidget {
  const NotiumApp({super.key, required this.settings, required this.notes});

  final AppSettings settings;
  final NotesController notes;

  @override
  Widget build(BuildContext context) {
    final theme = buildNotiumTheme();
    return SettingsScope(
      settings: settings,
      child: NotesScope(
        notes: notes,
        child: MaterialApp(
          onGenerateTitle: (context) =>
              appDisplayName(AppLocalizations.of(context).appTitle),
          debugShowCheckedModeBanner: false,
          // Thème sombre uniquement, sans interrupteur (D-21).
          theme: theme,
          darkTheme: theme,
          themeMode: ThemeMode.dark,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: appLocales,
          localeListResolutionCallback: (preferred, _) =>
              resolveAppLocale(preferred),
          initialRoute: Routes.initial(settings),
          routes: Routes.table,
        ),
      ),
    );
  }
}
