import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/git/git_engine.dart';
import '../core/github/github_api.dart';
import '../core/ssh/ssh_address.dart';
import '../core/ssh/ssh_key.dart';
import 'device_info.dart';
import 'notes_controller.dart';

/// Où en est la mise en place chez GitHub (S13, étape 3).
enum GitHubStep {
  /// « Avez-vous un compte GitHub ? »
  account,

  /// Le code est affiché ; Notium attend qu'il soit accepté.
  code,

  /// Notium n'est pas encore installé sur le compte.
  install,

  /// Notium prépare l'espace et synchronise.
  working,

  /// L'espace a disparu depuis la mise en place : le recréer ? (D-60)
  confirmCreate,

  /// L'espace existe, mais Notium ne doit pas ou ne peut pas l'utiliser.
  publicSpace,
  foreignSpace,
  unreachableSpace,

  failed,
  done,
}

/// Mise en place automatisée chez GitHub (D-57 à D-60).
///
/// L'accès au compte ne vit que dans cet objet : il est oublié dès que la clé
/// est déposée, et au plus tard par [dispose] (CA-S13-9).
class GitHubSetup extends ChangeNotifier {
  GitHubSetup({
    required this._api,
    required this._notes,
    required this._device,
    this.reconnecting = false,
    this.installCheck = const Duration(seconds: 5),
    this.keyRetry = const Duration(seconds: 3),
  }) {
    if (reconnecting) unawaited(askCode());
  }

  final GitHubApi _api;
  final NotesController _notes;
  final DeviceInfo _device;

  /// Répare un accès perdu (D-60) : le compte existe déjà, et un espace
  /// disparu n'est pas recréé sans demander (CA-S12-6).
  final bool reconnecting;

  /// Délai entre deux vérifications de l'installation.
  final Duration installCheck;

  /// Délai entre deux essais juste après le dépôt de la clé, le temps que
  /// GitHub la connaisse partout.
  final Duration keyRetry;

  GitHubStep _step = GitHubStep.account;
  GitHubStep get step => _step;

  /// Code affiché à l'étape [GitHubStep.code].
  GitHubCode? get code => _code;
  GitHubCode? _code;

  /// Le code précédent a expiré (CA-S13-10).
  bool get codeRenewed => _codeRenewed;
  bool _codeRenewed = false;

  /// La personne a refusé sur la page de GitHub (CA-S13-11).
  bool get refused => _refused;
  bool _refused = false;

  /// Cause de l'étape [GitHubStep.failed].
  Object? get failure => _failure;
  Object? _failure;

  GitHubAccess? _access;

  /// Reliage prêt, à refaire si la première synchronisation échoue.
  ({SshAddress address, SshKeyPair keys})? _ready;

  /// Réglages de l'espace trouvé public, pour le rendre privé (CA-S13-7).
  String get spaceSettingsPage =>
      'https://github.com/$_owner/$githubSpaceName/settings';
  String _owner = '';

  Timer? _timer;
  bool _checking = false;
  Duration _interval = Duration.zero;
  DateTime _lastCheck = DateTime(0);
  bool _disposed = false;

  void _show(GitHubStep step) {
    if (_disposed) return;
    _step = step;
    notifyListeners();
  }

  /// Demande un code et l'affiche.
  Future<void> askCode() async {
    _refused = false;
    _codeRenewed = false;
    _show(GitHubStep.working);
    await _newCode();
  }

  Future<void> _newCode() async {
    try {
      final code = await _api.requestCode();
      if (_disposed) return;
      _code = code;
      _interval = code.interval;
      _lastCheck = DateTime.now();
      _show(GitHubStep.code);
      _schedule(_interval);
    } catch (error) {
      _fail(error);
    }
  }

  void _schedule(Duration delay) {
    _timer?.cancel();
    if (!_disposed) _timer = Timer(delay, () => unawaited(_check()));
  }

  /// De retour du navigateur : vérifie sans attendre le prochain délai, mais
  /// jamais plus souvent que GitHub ne le permet.
  void resumed() {
    if (_checking) return;
    if (_step != GitHubStep.code && _step != GitHubStep.install) return;
    final due = _interval - DateTime.now().difference(_lastCheck);
    _schedule(due.isNegative ? Duration.zero : due);
  }

  Future<void> _check() async {
    if (_checking || _disposed) return;
    _checking = true;
    try {
      switch (_step) {
        case GitHubStep.code:
          await _checkCode();
        case GitHubStep.install:
          await _checkInstalled();
        default:
          break;
      }
    } finally {
      _checking = false;
      _lastCheck = DateTime.now();
      if (_step == GitHubStep.code || _step == GitHubStep.install) {
        _schedule(_interval);
      }
    }
  }

  Future<void> _checkCode() async {
    final CodeAnswer answer;
    try {
      answer = await _api.checkCode(_code!);
    } on GitHubFailure catch (error) {
      // Coupure pendant que le navigateur est devant : on réessaie.
      if (error.status == null) return;
      return _fail(error);
    }
    switch (answer) {
      case CodePending(:final slowDown):
        if (slowDown) _interval += const Duration(seconds: 5);
      case CodeExpired():
        _codeRenewed = true;
        await _newCode();
      case CodeRefused():
        _code = null;
        _refused = true;
        _show(GitHubStep.account);
      case CodeAccepted(:final access):
        // L'écran a pu être fermé pendant la réponse.
        if (_disposed) return access.forget();
        _access = access;
        _code = null;
        _interval = installCheck;
        await prepare();
    }
  }

  Future<void> _checkInstalled() async {
    try {
      if (await _access!.isInstalled()) await _useSpace();
    } on GitHubFailure catch (error) {
      if (error.status != null) _fail(error);
    }
  }

  /// Continue avec l'accès obtenu : installation, espace, clé, puis première
  /// synchronisation. Sert aussi à réessayer.
  Future<void> prepare() async {
    if (_ready != null) return _connect();
    final access = _access;
    if (access == null) return askCode();
    _show(GitHubStep.working);
    try {
      if (!await access.isInstalled()) return _show(GitHubStep.install);
      await _useSpace();
    } catch (error) {
      _fail(error);
    } finally {
      // Appelé par un bouton, il faut relancer l'attente de l'installation.
      if (_step == GitHubStep.install && !_checking) _schedule(_interval);
    }
  }

  /// Recrée l'espace disparu, après confirmation (CA-S12-6).
  Future<void> createSpace() async {
    _show(GitHubStep.working);
    try {
      await _useSpace(create: true);
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> _useSpace({bool create = false}) async {
    _show(GitHubStep.working);
    try {
      final access = _access!;
      var space = await access.findSpace();
      if (_disposed) return;
      if (space.state == GitHubSpaceState.missing) {
        if (reconnecting && !create) return _show(GitHubStep.confirmCreate);
        space = await access.createSpace();
      }
      _owner = space.owner;
      switch (space.state) {
        case GitHubSpaceState.usable:
          await _addKey(access, space);
        case GitHubSpaceState.public:
          _show(GitHubStep.publicSpace);
        case GitHubSpaceState.foreign:
          _show(GitHubStep.foreignSpace);
        case GitHubSpaceState.unreachable || GitHubSpaceState.missing:
          _show(GitHubStep.unreachableSpace);
      }
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> _addKey(GitHubAccess access, GitHubSpace space) async {
    final title = 'Notium, ${await _device.name()}';
    var keys = await _notes.deviceKeys();
    if (_disposed) return;
    var added = await access.addKey(title: title, publicKey: keys.publicKey);
    if (added == AddKeyResult.usedElsewhere) {
      keys = await generateEd25519KeyPair();
      if (_disposed) return;
      added = await access.addKey(title: title, publicKey: keys.publicKey);
    }
    if (added == AddKeyResult.usedElsewhere) throw const GitHubFailure('key');
    _forget();
    final address = SshAddress.tryParse(space.address);
    if (address == null) throw const GitHubFailure('address');
    _ready = (address: address, keys: keys);
    await _connect();
  }

  Future<void> _connect() async {
    if (_disposed) return;
    final (:address, :keys) = _ready!;
    _show(GitHubStep.working);
    for (var attempt = 1; ; attempt++) {
      try {
        await _notes.connect(address, keys: keys, withGitHub: true);
        _ready = null;
        return _show(GitHubStep.done);
      } on AccessDenied catch (error) {
        if (attempt == 3) return _fail(error);
        await Future<void>.delayed(keyRetry);
        if (_disposed) return;
      } catch (error) {
        return _fail(error);
      }
    }
  }

  void _fail(Object error) {
    // Étape et code HTTP seulement : ni compte, ni accès (CA-S13-9).
    if (error is! GitFailure) {
      unawaited(_notes.log.error('mise en place GitHub', error));
    }
    // Accès expiré ou retiré : réessayer redemande un code.
    if (error is GitHubFailure && error.status == 401) _forget();
    _timer?.cancel();
    _failure = error;
    _show(GitHubStep.failed);
  }

  void _forget() {
    _access?.forget();
    _access = null;
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _code = null;
    _forget();
    super.dispose();
  }
}
