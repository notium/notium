/// The name given to a new space on GitHub, unless it is taken (D-59, D-65).
const githubSpaceName = 'notium-notes';

/// Where a person allows Notium on their account. Once Notium is there, the
/// same page changes which repositories it can reach.
const githubInstallUrl = 'https://github.com/apps/notium/installations/new';

const githubSignUpUrl = 'https://github.com/signup';

/// What the sync setup needs from GitHub (S13, D-58). Screens depend on this
/// interface only.
abstract interface class GitHubApi {
  /// Asks for a code to type on GitHub.
  Future<GitHubCode> requestCode();

  /// Tells whether [code] was accepted. Not to be called more often than
  /// [GitHubCode.interval].
  Future<CodeAnswer> checkCode(GitHubCode code);
}

/// A code shown to the person, who types it at [page].
class GitHubCode {
  const GitHubCode({
    required this.userCode,
    required this.deviceCode,
    required this.page,
    this.interval = const Duration(seconds: 5),
  });

  final String userCode;

  /// Secret: exchanged for the access once the person has accepted.
  final String deviceCode;
  final String page;
  final Duration interval;

  @override
  String toString() => 'GitHubCode(<hidden>)';
}

sealed class CodeAnswer {
  const CodeAnswer();
}

final class CodePending extends CodeAnswer {
  const CodePending({this.slowDown = false});

  /// GitHub asks for five more seconds between two checks.
  final bool slowDown;
}

final class CodeExpired extends CodeAnswer {
  const CodeExpired();
}

final class CodeRefused extends CodeAnswer {
  const CodeRefused();
}

final class CodeAccepted extends CodeAnswer {
  const CodeAccepted(this.access);
  final GitHubAccess access;
}

/// Access to the person's account, kept in memory for the setup only (D-58).
/// It is never written to the disk nor to the log (CA-S13-9).
abstract interface class GitHubAccess {
  /// Whether Notium is installed on the account.
  Future<bool> isInstalled();

  /// Login of the account.
  Future<String> account();

  /// The repositories of the person's own account that Notium may reach, not
  /// those of an organization (CA-S13-18). Their content is not looked at:
  /// [findSpace] tells whether a space that looks usable really is.
  ///
  /// `complete` is true when Notium was allowed on the whole account, so that
  /// no space can be missing from the list.
  Future<({List<GitHubSpace> spaces, bool complete})> listSpaces();

  /// Looks for the space [name] in the account, and at what it holds.
  Future<GitHubSpace> findSpace(String name);

  /// Creates the space [name], private and empty. Returns
  /// [GitHubSpaceState.unreachable] if the name is taken already.
  Future<GitHubSpace> createSpace(String name);

  /// Allows [publicKey] to read and write [space], and only it.
  ///
  /// `title` is the name the key has on GitHub: a key that was there already
  /// keeps its own.
  Future<({AddKeyResult result, String title})> addKey(
    GitHubSpace space, {
    required String title,
    required String publicKey,
  });

  /// Drops the access. Any later call fails.
  void forget();
}

class GitHubSpace {
  const GitHubSpace(
    this.state, {
    required this.owner,
    this.name = githubSpaceName,
    this.hasNotes = false,
  });

  final GitHubSpaceState state;

  /// Login of the account.
  final String owner;
  final String name;

  /// Whether it holds notes already, the trash aside. Known only from
  /// [GitHubAccess.findSpace].
  final bool hasNotes;

  String get address => 'git@github.com:$owner/$name.git';
}

enum GitHubSpaceState {
  missing,

  /// Private, and empty or recognized as a Notium space.
  usable,

  /// Anyone could read the notes: nothing may be sent (CA-S13-7).
  public,

  /// Read-only on GitHub (CA-S13-17).
  archived,

  /// Holds something else than notes (CA-S13-8).
  foreign,

  /// Exists, but Notium was not given access to it.
  unreachable,
}

enum AddKeyResult {
  added,

  /// The key was there already, with write access.
  alreadyThere,

  /// GitHub refuses the same deploy key on two repositories.
  usedElsewhere,
}

/// GitHub could not be reached or gave an unexpected answer.
class GitHubFailure implements Exception {
  const GitHubFailure(this.step, [this.status]);

  /// Which call failed, in fixed words.
  final String step;

  /// HTTP status, or null without an answer.
  final int? status;

  @override
  String toString() => 'GitHubFailure: $step (${status ?? 'no answer'})';
}

/// The page where the keys of the space at [address] are managed, or null if
/// it is not a GitHub SSH address.
String? githubKeysPage(String address) {
  final space = githubSpaceAt(address);
  if (space == null) return null;
  return 'https://github.com/${space.owner}/${space.name}/settings/keys';
}

/// The account and the name of the space at [address], or null if it is not a
/// GitHub SSH address.
({String owner, String name})? githubSpaceAt(String address) {
  final match = RegExp(r'^git@github\.com:([\w.-]+)/([\w.-]+?)(?:\.git)?$')
      .firstMatch(address);
  if (match == null) return null;
  return (owner: match[1]!, name: match[2]!);
}

/// GitHub does not tell upper case from lower case in names.
bool sameGitHubName(String a, String b) => a.toLowerCase() == b.toLowerCase();

/// Whether GitHub keeps [name] as it is. It replaces other characters, and
/// drops a final `.git`.
bool isGitHubSpaceName(String name) =>
    RegExp(r'^[A-Za-z0-9._-]{1,100}$').hasMatch(name) &&
    !RegExp(r'^\.+$|\.(git|wiki)$', caseSensitive: false).hasMatch(name);
