import 'package:material_ui/material_ui.dart';

import 'preferences_store.dart';

/// Écran affiché à l'ouverture de l'application (réglage « écran
/// d'accueil », §4.2 et S11).
enum HomeScreen { newNote, notes, folders }

/// Réglages de l'application. Les écrans les lisent via [SettingsScope].
class AppSettings extends ChangeNotifier {
  AppSettings._(this._store, this._values);

  static const _onboardingDoneKey = 'onboardingDone';
  static const _homeScreenKey = 'homeScreen';
  static const _syncAddressKey = 'syncAddress';
  static const _syncHostKeyKey = 'syncHostKey';

  /// Identité utilisée pour les commits quand l'utilisateur n'en a pas
  /// saisi (D-28).
  static const defaultAuthorName = 'Notium';
  static const defaultAuthorEmail = 'notium@notium.org';

  final PreferencesStore _store;
  final Map<String, Object?> _values;

  static Future<AppSettings> load(PreferencesStore store) async =>
      AppSettings._(store, await store.load());

  /// Vrai une fois la présentation terminée ou passée (B-S02-1).
  bool get onboardingDone => _values[_onboardingDoneKey] == true;

  HomeScreen get homeScreen {
    final name = _values[_homeScreenKey];
    return HomeScreen.values.firstWhere(
      (h) => h.name == name,
      orElse: () => HomeScreen.newNote,
    );
  }

  Future<void> completeOnboarding() => _set(_onboardingDoneKey, true);

  Future<void> setHomeScreen(HomeScreen value) =>
      _set(_homeScreenKey, value.name);

  /// Adresse SSH du service distant, ou null s'il n'y en a pas.
  String? get syncAddress => _values[_syncAddressKey] as String?;

  /// Empreinte du serveur relevée à la première connexion.
  String? get syncHostKey => _values[_syncHostKeyKey] as String?;

  Future<void> setSyncRemote(String address, {String? hostKey}) async {
    await _set(_syncHostKeyKey, hostKey);
    await _set(_syncAddressKey, address);
  }

  Future<void> _set(String key, Object? value) async {
    if (_values[key] == value) return;
    _values[key] = value;
    notifyListeners();
    await _store.save({..._values});
  }
}

/// Donne accès aux réglages dans l'arbre des widgets.
class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);

  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}
