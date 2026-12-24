import 'package:material_ui/material_ui.dart';

/// Langue de l'application si le système n'est ni en français ni en anglais
/// (D-61).
const defaultLocale = Locale('en');

/// Langues de l'interface : français (France), anglais (US).
const appLocales = [Locale('fr'), Locale('en')];

/// Choisit la langue de l'interface d'après les préférences du système :
/// la première langue préférée prise en charge l'emporte ; à défaut,
/// l'anglais (D-61).
Locale resolveAppLocale(List<Locale>? preferred) {
  for (final locale in preferred ?? const <Locale>[]) {
    for (final supported in appLocales) {
      if (supported.languageCode == locale.languageCode) return supported;
    }
  }
  return defaultLocale;
}
