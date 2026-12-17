import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import 'locale.dart';
import 'routes.dart';
import 'settings/app_settings.dart';
import 'theme.dart';

/// Racine de l'application.
class NotiumApp extends StatelessWidget {
  const NotiumApp({super.key, required this.settings});

  final AppSettings settings;

  @override
  Widget build(BuildContext context) {
    final theme = buildNotiumTheme();
    return SettingsScope(
      settings: settings,
      child: MaterialApp(
        onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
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
    );
  }
}
