import '../core/updates/latest_version.dart';
import '../core/updates/version_number.dart';
import 'app_version.dart';
import 'settings/app_settings.dart';

/// Page de téléchargement, dans la langue de l'interface. Les liens sont dans
/// le code, jamais dans le fichier lu (CA-8.5-6).
String downloadPage(String languageCode) =>
    languageCode == 'fr' ? 'https://notium.org/' : 'https://notium.org/en/';

/// Page ouverte quand la vérification échoue : notium.org est peut-être en
/// panne.
const releasesPage = 'https://github.com/notium/notium/releases/latest';

/// Nombre de jours d'échec avant de le signaler.
const failedDaysBeforeNotice = 7;

/// Ce que le menu latéral signale (§8.5).
sealed class UpdateNotice {
  const UpdateNotice();
}

class UpdateAvailable extends UpdateNotice {
  const UpdateAvailable(this.version);

  final VersionNumber version;
}

class UpdateCheckFailing extends UpdateNotice {
  const UpdateCheckFailing();
}

/// Version installée, ou null si elle n'est pas publiée : Notium dev et les
/// constructions sans numéro ne vérifient rien (CA-8.5-8).
VersionNumber? publishedVersion({
  String version = appVersion,
  String channel = appChannel,
}) => channel == 'dev' ? null : VersionNumber.tryParse(version);

/// Ce qu'il faut signaler à la version [installed], ou null.
UpdateNotice? updateNotice(AppSettings settings, VersionNumber? installed) {
  if (installed == null || !settings.checkUpdates) return null;
  final state = settings.updateCheck;
  if (state.latest case final latest? when latest > installed) {
    return UpdateAvailable(latest);
  }
  return state.failedDays.length >= failedDaysBeforeNotice
      ? const UpdateCheckFailing()
      : null;
}

/// Vérifie une fois par jour s'il existe une version plus récente (D-62).
class UpdateChecker {
  UpdateChecker({
    required this._settings,
    required this._source,
    required this._installed,
    this._now = DateTime.now,
  });

  static const interval = Duration(hours: 24);

  final AppSettings _settings;
  final LatestVersionSource _source;
  final VersionNumber? _installed;
  final DateTime Function() _now;
  bool _running = false;

  /// À appeler au lancement et au retour au premier plan. Ne fait rien si la
  /// dernière tentative, réussie ou non, date de moins de 24 h (CA-8.5-4).
  Future<void> check() async {
    if (_running || _installed == null || !_settings.checkUpdates) return;
    final now = _now();
    final last = _settings.updateCheck.lastAttempt;
    // Une date dans le futur (horloge changée) ne bloque pas la vérification.
    if (last != null && !last.isAfter(now) && now.difference(last) < interval) {
      return;
    }
    _running = true;
    try {
      final latest = await _source.read();
      // Réglage désactivé pendant la requête : ne rien garder.
      if (!_settings.checkUpdates) return;
      final state = _settings.updateCheck;
      await _settings.setUpdateCheck(
        latest != null
            ? UpdateCheckState(lastAttempt: now, latest: latest)
            : UpdateCheckState(
                lastAttempt: now,
                latest: state.latest,
                failedDays: {...state.failedDays, _day(now)},
              ),
      );
    } finally {
      _running = false;
    }
  }

  static String _day(DateTime date) =>
      date.toLocal().toIso8601String().substring(0, 10);
}
