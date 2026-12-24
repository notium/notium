import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/git/git_engine.dart';
import '../core/github/github_api.dart';
import '../core/notes/names.dart';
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

  /// « Où garder vos notes ? » (D-65)
  choose,

  /// Des notes des deux côtés : les réunir ? (D-66)
  confirmMerge,

  /// L'espace a disparu depuis la mise en place : le recréer ? (D-60)
  confirmCreate,

  /// Reconnexion avec un autre compte que celui de l'espace relié (D-65).
  otherAccount,

  /// L'espace relié existe, mais Notium ne doit ou ne peut pas l'utiliser.
  publicSpace,
  foreignSpace,
  unreachableSpace,

  failed,
  done,
}

/// Pourquoi le choix de l'espace n'a pas pu être suivi (D-65).
enum GitHubChoiceProblem {
  /// Le nom contient un caractère que GitHub remplacerait.
  invalidName,
  takenName,

  /// `notium-notes` existe, mais Notium n'y a pas accès.
  hiddenSpace,

  /// L'espace choisi contient autre chose que des notes (CA-S13-8).
  foreign,

  /// L'espace choisi vient d'être supprimé, archivé ou rendu public.
  unavailable,
}

/// Mise en place automatisée chez GitHub (D-57 à D-60, D-65, D-66).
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
  }) : _linked = reconnecting ? githubSpaceAt(_notes.syncAddress ?? '') : null {
    if (reconnecting) unawaited(askCode());
  }

  final GitHubApi _api;
  final NotesController _notes;
  final DeviceInfo _device;

  /// Répare un accès perdu (D-60) : le compte existe déjà, et un espace
  /// disparu n'est pas recréé sans demander (CA-S12-6).
  final bool reconnecting;

  /// L'espace déjà relié, à réparer sans redemander lequel (CA-S12-9).
  final ({String owner, String name})? _linked;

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
  ({SshAddress address, SshKeyPair keys, String keyTitle})? _ready;

  /// Réglages de l'espace trouvé public, pour le rendre privé (CA-S13-7).
  String get spaceSettingsPage =>
      'https://github.com/$account/$spaceName/settings';

  /// Le compte GitHub de la personne.
  String get account => _account;
  String _account = '';

  /// L'espace dont parle l'étape en cours.
  String get spaceName => _space?.name ?? _linked?.name ?? githubSpaceName;

  /// Le compte de l'espace relié, à l'étape [GitHubStep.otherAccount].
  String get linkedAccount => _linked?.owner ?? '';
  GitHubSpace? _space;

  /// L'espace `notium-notes`, s'il existe. Son contenu a été vérifié.
  GitHubSpace? get usualSpace => _usual;
  GitHubSpace? _usual;

  /// Les autres espaces du compte, triés. Leur contenu n'est vérifié que
  /// lorsqu'on en choisit un.
  List<GitHubSpace> get otherSpaces => _others;
  List<GitHubSpace> _others = const [];

  /// Notium est autorisé sur tout le compte : aucun espace ne peut manquer, et
  /// il n'y a rien de plus à autoriser sur GitHub.
  bool get listComplete => _listComplete;
  bool _listComplete = false;

  /// Nom de l'espace choisi, ou null pour en créer un.
  String? get selected => _selected;
  String? _selected;
  bool _selectionMade = false;

  /// Vrai quand `notium-notes` est pris : un nouvel espace demande un nom.
  bool get nameNeeded => _usual != null || _hidden;

  /// `notium-notes` existe, mais n'est pas dans la liste.
  bool _hidden = false;

  GitHubChoiceProblem? get problem => _problem;
  GitHubChoiceProblem? _problem;

  /// Premier nom libre pour un nouvel espace.
  String get suggestedName {
    for (var i = 2; ; i++) {
      final name = '$githubSpaceName-$i';
      if (!_isListed(name)) return name;
    }
  }

  /// Notes de l'appareil, à réunir avec celles de l'espace choisi (D-66).
  int get noteCount => _notes.notes.length;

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
    if (_step == GitHubStep.choose) {
      unawaited(_refresh());
      return;
    }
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
      if (await _access!.isInstalled()) await _continue();
    } on GitHubFailure catch (error) {
      if (error.status != null) _fail(error);
    }
  }

  /// Continue avec l'accès obtenu : installation, choix de l'espace, clé, puis
  /// première synchronisation. Sert aussi à réessayer.
  Future<void> prepare() async {
    if (_ready != null) return _connect();
    final access = _access;
    if (access == null) return askCode();
    _show(GitHubStep.working);
    try {
      _account = await access.account();
      if (_linked case final linked?
          when !sameGitHubName(linked.owner, _account)) {
        _forget();
        return _show(GitHubStep.otherAccount);
      }
      if (!await access.isInstalled()) return _show(GitHubStep.install);
      await _continue();
    } catch (error) {
      _fail(error);
    } finally {
      // Appelé par un bouton, il faut relancer l'attente de l'installation.
      if (_step == GitHubStep.install && !_checking) _schedule(_interval);
    }
  }

  /// Notium est installé : réparer l'espace relié, ou en choisir un.
  Future<void> _continue() async {
    _show(GitHubStep.working);
    try {
      final access = _access!;
      if (_linked case final linked?) {
        final space = await access.findSpace(linked.name);
        if (_disposed) return;
        return space.state == GitHubSpaceState.missing
            ? _show(GitHubStep.confirmCreate)
            : await _link(space);
      }
      await _loadSpaces();
      if (_disposed) return;
      _show(GitHubStep.choose);
    } catch (error) {
      _fail(error);
    }
  }

  bool _isListed(String name) =>
      [?_usual, ..._others].any((space) => sameGitHubName(space.name, name));

  Future<void> _loadSpaces() async {
    final access = _access!;
    final (spaces: listed, :complete) = await access.listSpaces();
    bool isUsual(GitHubSpace space) =>
        sameGitHubName(space.name, githubSpaceName);
    var usual = listed.where(isUsual).firstOrNull;
    if (usual?.state == GitHubSpaceState.usable) {
      usual = await access.findSpace(usual!.name);
      if (usual.state == GitHubSpaceState.missing) usual = null;
    }
    if (_disposed) return;
    // Il vient d'apparaître : autorisé sur GitHub pour être utilisé, ou créé
    // malgré une réponse perdue (CA-S13-12).
    final found = _usual == null && usual != null && _selected == null;
    if (usual != null) {
      _hidden = false;
      if (_problem == GitHubChoiceProblem.hiddenSpace) _problem = null;
    }
    _listComplete = complete;
    _usual = usual;
    _others = listed.where((space) => !isUsual(space)).toList()
      ..sort((a, b) => compareNames(a.name, b.name));
    final current = _selected;
    if (!_selectionMade ||
        found ||
        current != null && !_isSelectable(current)) {
      _selected = usual?.state == GitHubSpaceState.usable ? usual!.name : null;
      _selectionMade = true;
    }
  }

  bool _isSelectable(String name) => [?_usual, ..._others].any(
    (space) => space.name == name && space.state == GitHubSpaceState.usable,
  );

  /// Relit la liste au retour de GitHub, sans rien changer à l'écran en cas
  /// d'échec (CA-S13-19).
  Future<void> _refresh() async {
    _checking = true;
    try {
      await _loadSpaces();
      if (_step == GitHubStep.choose) _show(GitHubStep.choose);
    } on GitHubFailure catch (error) {
      if (error.status == 401 && _step == GitHubStep.choose) _fail(error);
    } finally {
      _checking = false;
    }
  }

  /// Choisit l'espace [name], ou null pour en créer un.
  void select(String? name) {
    if (_step != GitHubStep.choose) return;
    if (name != null && !_isSelectable(name)) return;
    _selected = name;
    _problem = null;
    _show(GitHubStep.choose);
  }

  void _refuse(GitHubChoiceProblem problem) {
    _problem = problem;
    _show(GitHubStep.choose);
  }

  /// Suit le choix de la personne. [name] est le nom saisi pour un nouvel
  /// espace ; il ne sert que si [nameNeeded].
  Future<void> useSelected({String name = ''}) async {
    final access = _access;
    if (_step != GitHubStep.choose || access == null) return;
    _problem = null;
    final selected = _selected;
    if (selected == null) {
      final wanted = nameNeeded ? name.trim() : githubSpaceName;
      if (!isGitHubSpaceName(wanted)) {
        return _refuse(GitHubChoiceProblem.invalidName);
      }
      if (_isListed(wanted)) return _refuse(GitHubChoiceProblem.takenName);
      return _create(wanted);
    }
    _show(GitHubStep.working);
    try {
      final space = await access.findSpace(selected);
      if (_disposed) return;
      switch (space.state) {
        case GitHubSpaceState.usable:
          break;
        case GitHubSpaceState.foreign:
          return _refuse(GitHubChoiceProblem.foreign);
        default:
          await _loadSpaces();
          return _refuse(GitHubChoiceProblem.unavailable);
      }
      _space = space;
      final current = githubSpaceAt(_notes.syncAddress ?? '');
      final already =
          current != null &&
          sameGitHubName(current.owner, space.owner) &&
          sameGitHubName(current.name, space.name);
      if (space.hasNotes && noteCount > 0 && !already) {
        return _show(GitHubStep.confirmMerge);
      }
      await _link(space);
    } catch (error) {
      _fail(error);
    }
  }

  /// Réunit les notes, après confirmation (D-66).
  Future<void> merge() async {
    if (_step != GitHubStep.confirmMerge) return;
    await _link(_space!);
  }

  /// Revient au choix sans avoir rien envoyé (CA-S13-20).
  void backToChoice() {
    if (_step != GitHubStep.confirmMerge) return;
    _space = null;
    _show(GitHubStep.choose);
  }

  /// Recrée l'espace disparu, après confirmation (CA-S12-6).
  Future<void> recreateSpace() async {
    if (_step != GitHubStep.confirmCreate) return;
    await _create(_linked!.name);
  }

  Future<void> _create(String name) async {
    _show(GitHubStep.working);
    try {
      final space = await _access!.createSpace(name);
      if (_disposed) return;
      if (space.state == GitHubSpaceState.unreachable && _linked == null) {
        if (sameGitHubName(name, githubSpaceName)) {
          _hidden = true;
          return _refuse(GitHubChoiceProblem.hiddenSpace);
        }
        return _refuse(GitHubChoiceProblem.takenName);
      }
      // Si la suite échoue, réessayer reprend cet espace (CA-S13-12).
      _selected = space.name;
      await _link(space);
    } catch (error) {
      _fail(error);
    }
  }

  /// Dépose la clé et synchronise, si l'espace convient.
  Future<void> _link(GitHubSpace space) async {
    _space = space;
    _show(GitHubStep.working);
    try {
      switch (space.state) {
        case GitHubSpaceState.usable:
          await _addKey(_access!, space);
        case GitHubSpaceState.public:
          _show(GitHubStep.publicSpace);
        case GitHubSpaceState.foreign || GitHubSpaceState.archived:
          _show(GitHubStep.foreignSpace);
        case GitHubSpaceState.unreachable || GitHubSpaceState.missing:
          _show(GitHubStep.unreachableSpace);
      }
    } catch (error) {
      _fail(error);
    }
  }

  Future<void> _addKey(GitHubAccess access, GitHubSpace space) async {
    final title = await deviceKeyTitle(_device);
    var keys = await _notes.deviceKeys();
    if (_disposed) return;
    var added = await access.addKey(
      space,
      title: title,
      publicKey: keys.publicKey,
    );
    if (added.result == AddKeyResult.usedElsewhere) {
      keys = await generateEd25519KeyPair();
      if (_disposed) return;
      added = await access.addKey(
        space,
        title: title,
        publicKey: keys.publicKey,
      );
    }
    if (added.result == AddKeyResult.usedElsewhere) {
      throw const GitHubFailure('key');
    }
    _forget();
    final address = SshAddress.tryParse(space.address);
    if (address == null) throw const GitHubFailure('address');
    _ready = (address: address, keys: keys, keyTitle: added.title);
    await _connect();
  }

  Future<void> _connect() async {
    if (_disposed) return;
    final (:address, :keys, :keyTitle) = _ready!;
    _show(GitHubStep.working);
    for (var attempt = 1; ; attempt++) {
      try {
        await _notes.connect(
          address,
          keys: keys,
          withGitHub: true,
          keyTitle: keyTitle,
        );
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
