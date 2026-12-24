import 'package:flutter/foundation.dart' show listEquals;
import 'package:material_ui/material_ui.dart';

import '../../core/updates/version_number.dart';
import 'preferences_store.dart';

/// Écran affiché à l'ouverture de l'application (réglage « écran
/// d'accueil », §4.2 et S11).
enum HomeScreen { newNote, notes, folders }

/// Résultat des dernières vérifications de version (§8.5).
class UpdateCheckState {
  const UpdateCheckState({
    this.lastAttempt,
    this.latest,
    this.failedDays = const {},
  });

  /// Une valeur illisible est ignorée.
  factory UpdateCheckState._fromJson(Object? json) {
    if (json is! Map) return const UpdateCheckState();
    return UpdateCheckState(
      lastAttempt: switch (json['lastAttempt']) {
        final String date => DateTime.tryParse(date),
        _ => null,
      },
      latest: switch (json['latest']) {
        final String version => VersionNumber.tryParse(version),
        _ => null,
      },
      failedDays: {
        if (json['failedDays'] case final List<Object?> days)
          ...days.whereType<String>(),
      },
    );
  }

  /// Dernière tentative, réussie ou non.
  final DateTime? lastAttempt;

  /// Dernière version lue.
  final VersionNumber? latest;

  /// Jours d'échec (`AAAA-MM-JJ`) depuis la dernière réussite.
  final Set<String> failedDays;

  Map<String, Object?> _toJson() => {
    'lastAttempt': lastAttempt?.toUtc().toIso8601String(),
    'latest': latest?.toString(),
    'failedDays': [...failedDays],
  };
}

/// Réglages de l'application. Les écrans les lisent via [SettingsScope].
class AppSettings extends ChangeNotifier {
  AppSettings._(this._store, this._values);

  static const _onboardingDoneKey = 'onboardingDone';
  static const _homeScreenKey = 'homeScreen';
  static const _syncAddressKey = 'syncAddress';
  static const _syncHostKeyKey = 'syncHostKey';
  static const _syncWithGitHubKey = 'syncWithGitHub';
  static const _syncKeyTitleKey = 'syncKeyTitle';
  static const _defaultFolderKey = 'defaultFolder';
  static const _authorNameKey = 'authorName';
  static const _authorEmailKey = 'authorEmail';
  static const _filesToDeleteKey = 'filesToDelete';
  static const _checkUpdatesKey = 'checkUpdates';
  static const _updateCheckKey = 'updateCheck';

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

  /// Vrai quand l'assistant a tout préparé chez GitHub (D-58), faux en
  /// configuration manuelle.
  bool get syncWithGitHub => _values[_syncWithGitHubKey] == true;

  /// Nom de la clé de cet appareil chez GitHub, à annoncer à la dissociation
  /// (CA-S12-8). Null s'il n'est pas connu : reliage d'avant ce réglage.
  String? get syncKeyTitle => _values[_syncKeyTitleKey] as String?;

  /// [withGitHub] nul garde les valeurs actuelles, [keyTitle] compris.
  Future<void> setSyncRemote(
    String address, {
    String? hostKey,
    bool? withGitHub,
    String? keyTitle,
  }) async {
    if (withGitHub != null) {
      await _set(_syncWithGitHubKey, withGitHub ? true : null);
      await _set(_syncKeyTitleKey, withGitHub ? keyTitle : null);
    }
    await _set(_syncHostKeyKey, hostKey);
    await _set(_syncAddressKey, address);
  }

  /// Oublie le service distant (S12). Les notes locales ne sont pas touchées.
  Future<void> clearSyncRemote() async {
    await _set(_syncAddressKey, null);
    await _set(_syncHostKeyKey, null);
    await _set(_syncWithGitHubKey, null);
    await _set(_syncKeyTitleKey, null);
  }

  /// Dossier des nouvelles notes, en chemin relatif ('' pour la racine, S11).
  String get defaultFolder => _values[_defaultFolderKey] as String? ?? '';

  Future<void> setDefaultFolder(String folder) =>
      _set(_defaultFolderKey, folder.isEmpty ? null : folder);

  /// Nom de l'auteur des commits (CA-S11-2, D-28).
  String get authorName =>
      _values[_authorNameKey] as String? ?? defaultAuthorName;

  /// Adresse e-mail de l'auteur des commits (CA-S11-2, D-28).
  String get authorEmail =>
      _values[_authorEmailKey] as String? ?? defaultAuthorEmail;

  /// Enregistre l'auteur des commits ; une valeur vide redonne la valeur par
  /// défaut.
  Future<void> setAuthor({String? name, String? email}) async {
    if (name != null) {
      final value = name.trim();
      await _set(_authorNameKey, value.isEmpty ? null : value);
    }
    if (email != null) {
      final value = email.trim();
      await _set(_authorEmailKey, value.isEmpty ? null : value);
    }
  }

  /// Images et enregistrements retirés d'une note encore ouverte : supprimés à
  /// sa fermeture, ou au démarrage suivant si l'application est arrêtée avant.
  List<String> get filesToDelete => [
    if (_values[_filesToDeleteKey] case final List<Object?> files)
      ...files.whereType<String>(),
  ];

  /// Aucun écran n'affiche cette liste : ils ne sont pas prévenus.
  Future<void> setFilesToDelete(List<String> files) async {
    if (listEquals(files, filesToDelete)) return;
    _values[_filesToDeleteKey] = files.isEmpty ? null : [...files];
    await _store.save({..._values});
  }

  /// Vérification des nouvelles versions, activée par défaut (D-62).
  bool get checkUpdates => _values[_checkUpdatesKey] != false;

  /// Désactiver oublie aussi ce que les vérifications ont gardé (CA-8.5-7).
  Future<void> setCheckUpdates(bool value) async {
    if (!value) await _set(_updateCheckKey, null);
    await _set(_checkUpdatesKey, value ? null : false);
  }

  UpdateCheckState get updateCheck =>
      UpdateCheckState._fromJson(_values[_updateCheckKey]);

  Future<void> setUpdateCheck(UpdateCheckState state) =>
      _set(_updateCheckKey, state._toJson());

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
