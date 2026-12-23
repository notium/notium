/// The name of the space that holds the notes on GitHub (D-59).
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

  /// Looks for [githubSpaceName] in the account.
  Future<GitHubSpace> findSpace();

  /// Creates the space, private and empty. Returns
  /// [GitHubSpaceState.unreachable] if the name is taken by a repository that
  /// Notium cannot see.
  Future<GitHubSpace> createSpace();

  /// Allows [publicKey] to read and write the space, and only it.
  Future<AddKeyResult> addKey({
    required String title,
    required String publicKey,
  });

  /// Drops the access. Any later call fails.
  void forget();
}

class GitHubSpace {
  const GitHubSpace(this.state, {required this.owner});

  final GitHubSpaceState state;

  /// Login of the account.
  final String owner;

  String get address => 'git@github.com:$owner/$githubSpaceName.git';
}

enum GitHubSpaceState {
  missing,

  /// Private, and empty or recognized as a Notium space.
  usable,

  /// Anyone could read the notes: nothing may be sent (CA-S13-7).
  public,

  /// Holds something else than notes, or is archived (CA-S13-8).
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
  final match = RegExp(r'^git@github\.com:([\w.-]+)/([\w.-]+?)(?:\.git)?$')
      .firstMatch(address);
  if (match == null) return null;
  return 'https://github.com/${match[1]}/${match[2]}/settings/keys';
}
