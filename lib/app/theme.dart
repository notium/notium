import 'package:material_ui/material_ui.dart';

/// Couleurs de Notium, reprises de l'application existante (spécification
/// §5.1) et déclinées en rôles Material 3 (§5.2). Les rôles dérivés restent à
/// valider sur maquette.
abstract final class NotiumColors {
  /// Fond des barres et de l'application.
  static const surface = Color(0xFF303030);

  /// Couleur d'accent, pleine (interrupteurs).
  static const accent = Color(0xFF007791);

  /// Couleur d'accent à 80 % d'opacité.
  static const accent80 = Color(0xCC007791);

  /// Ligne sélectionnée, boutons.
  static const selection = Color(0xFF424242);

  /// Curseur et poignées de sélection.
  static const cursor = Color(0xFFFFFFFF);
}

/// Familles de polices déclarées dans le pubspec (répertoire `fonts/`, §5.4).
abstract final class NotiumFonts {
  /// Texte de l'application.
  static const text = 'AppText';

  /// Texte à chasse fixe (blocs de code).
  static const code = 'AppCode';
}

/// Thème unique de l'application : sombre, Material 3 (D-21, E-05).
ThemeData buildNotiumTheme() {
  const scheme = ColorScheme.dark(
    primary: NotiumColors.accent,
    onPrimary: Colors.white,
    primaryContainer: NotiumColors.accent80,
    onPrimaryContainer: Colors.white,
    secondary: NotiumColors.accent,
    onSecondary: Colors.white,
    secondaryContainer: NotiumColors.selection,
    onSecondaryContainer: Colors.white,
    surface: NotiumColors.surface,
    onSurface: Colors.white,
    surfaceContainerLowest: Color(0xFF262626),
    surfaceContainerLow: Color(0xFF2B2B2B),
    surfaceContainer: NotiumColors.surface,
    surfaceContainerHigh: Color(0xFF393939),
    surfaceContainerHighest: NotiumColors.selection,
    error: Color(0xFFFF8A80),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    scaffoldBackgroundColor: NotiumColors.surface,
    fontFamily: NotiumFonts.text,
    appBarTheme: const AppBarTheme(
      backgroundColor: NotiumColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: NotiumColors.cursor,
      selectionHandleColor: NotiumColors.cursor,
      selectionColor: NotiumColors.accent80,
    ),
    // L'accent #007791 manque de contraste en texte sur #303030 (§7.2) :
    // les boutons texte restent clairs, l'accent sert aux surfaces pleines.
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(foregroundColor: Colors.white),
    ),
    // Libellés blancs aussi pour les boutons à contour (demande de Bertrand
    // du 18/12/2026, écran de la synchronisation).
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(foregroundColor: Colors.white),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: NotiumColors.accent,
      foregroundColor: Colors.white,
    ),
  );
}
