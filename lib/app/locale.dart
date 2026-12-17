import 'package:material_ui/material_ui.dart';

/// Langue par défaut de l'application (brief, NFR).
const defaultLocale = Locale('fr');

/// Langues de l'interface : français (France) par défaut, anglais (US).
const appLocales = [Locale('fr'), Locale('en')];

/// Choisit la langue de l'interface d'après les préférences du système :
/// la première langue préférée prise en charge l'emporte ; à défaut, le
/// français.
Locale resolveAppLocale(List<Locale>? preferred) {
  for (final locale in preferred ?? const <Locale>[]) {
    for (final supported in appLocales) {
      if (supported.languageCode == locale.languageCode) return supported;
    }
  }
  return defaultLocale;
}
