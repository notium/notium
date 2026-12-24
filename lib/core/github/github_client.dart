import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../notes/note_filename.dart';
import 'github_api.dart';

/// Talks to GitHub over HTTPS as the « Notium » GitHub App, with the device
/// flow: the application holds no secret (SEC-01).
class GitHubClient implements GitHubApi {
  GitHubClient({Uri? web, Uri? api, this.timeout = const Duration(seconds: 30)})
    : _web = web ?? Uri.parse('https://github.com'),
      _api = api ?? Uri.parse('https://api.github.com');

  /// Public identifier of the GitHub App, registered by Bertrand on
  /// 23/12/2026. It is not a secret.
  static const clientId = 'Iv23liaZQ3JBsSrkAfPh';

  final Uri _web;
  final Uri _api;
  final Duration timeout;

  @override
  Future<GitHubCode> requestCode() async {
    const step = 'device code';
    final (status, body) = await _send(
      step,
      'POST',
      _web.resolve('/login/device/code'),
      body: {'client_id': clientId},
    );
    if (status == 200 && body is Map) {
      if (body case {
        'device_code': final String deviceCode,
        'user_code': final String userCode,
        'verification_uri': final String page,
      }) {
        final interval = body['interval'];
        return GitHubCode(
          userCode: userCode,
          deviceCode: deviceCode,
          page: page,
          interval: Duration(seconds: interval is int ? interval : 5),
        );
      }
    }
    throw GitHubFailure(step, status);
  }

  @override
  Future<CodeAnswer> checkCode(GitHubCode code) async {
    const step = 'access';
    final (status, body) = await _send(
      step,
      'POST',
      _web.resolve('/login/oauth/access_token'),
      body: {
        'client_id': clientId,
        'device_code': code.deviceCode,
        'grant_type': 'urn:ietf:params:oauth:grant-type:device_code',
      },
    );
    if (body is Map) {
      if (body['access_token'] case final String token) {
        return CodeAccepted(_Access(this, token));
      }
      switch (body['error']) {
        case 'authorization_pending':
          return const CodePending();
        case 'slow_down':
          return const CodePending(slowDown: true);
        case 'expired_token':
          return const CodeExpired();
        case 'access_denied':
          return const CodeRefused();
      }
    }
    throw GitHubFailure(step, status);
  }

  /// Returns the HTTP status and the decoded JSON answer.
  Future<(int, Object?)> _send(
    String step,
    String method,
    Uri url, {
    String? token,
    Map<String, Object?>? body,
  }) async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      return await () async {
        final request = await client.openUrl(method, url);
        request.headers
          ..set(HttpHeaders.acceptHeader, 'application/json')
          ..set(HttpHeaders.userAgentHeader, 'Notium');
        if (token != null) {
          // Never sent to another server.
          request.followRedirects = false;
          request.headers
            ..set(HttpHeaders.authorizationHeader, 'Bearer $token')
            ..set('X-GitHub-Api-Version', '2022-11-28');
        }
        if (body != null) {
          final bytes = utf8.encode(jsonEncode(body));
          request.headers.contentType = ContentType.json;
          request.contentLength = bytes.length;
          request.add(bytes);
        }
        final response = await request.close();
        final text = await utf8.decodeStream(response);
        Object? decoded;
        try {
          decoded = jsonDecode(text);
        } on FormatException {
          decoded = null;
        }
        return (response.statusCode, decoded);
      }().timeout(timeout);
    } on IOException {
      throw GitHubFailure(step);
    } on TimeoutException {
      throw GitHubFailure(step);
    } on FormatException {
      throw GitHubFailure(step);
    } finally {
      client.close(force: true);
    }
  }
}

class _Access implements GitHubAccess {
  _Access(this._client, this._token);

  final GitHubClient _client;
  String? _token;
  String? _login;

  @override
  void forget() => _token = null;

  Future<(int, Object?)> _call(
    String step,
    String method,
    String path, [
    Map<String, Object?>? body,
  ]) {
    final token = _token;
    if (token == null) throw GitHubFailure(step);
    return _client._send(
      step,
      method,
      _client._api.resolve(path),
      token: token,
      body: body,
    );
  }

  @override
  Future<String> account() async {
    if (_login case final login?) return login;
    final (status, body) = await _call('account', 'GET', '/user');
    if (status == 200 && body is Map) {
      if (body['login'] case final String login) return _login = login;
    }
    throw GitHubFailure('account', status);
  }

  @override
  Future<bool> isInstalled() async => await _installation() != null;

  /// Where Notium is installed on the person's own account, or null.
  Future<({int id, bool everywhere})?> _installation() async {
    const step = 'installations';
    final (status, body) = await _call(
      step,
      'GET',
      '/user/installations?per_page=100',
    );
    if (status != 200 || body is! Map) throw GitHubFailure(step, status);
    final owner = await account();
    final installations = body['installations'];
    if (installations is! List) throw GitHubFailure(step, status);
    for (final one in installations) {
      // Being installed on an organization of the person is not enough: the
      // space goes to their own account.
      if (one
          case {'id': final int id, 'account': {'login': final String login}}
          when one['suspended_at'] == null && login == owner) {
        return (id: id, everywhere: one['repository_selection'] == 'all');
      }
    }
    return null;
  }

  static GitHubSpaceState _state(Map<Object?, Object?> repository) =>
      repository['private'] != true
      ? GitHubSpaceState.public
      : repository['archived'] == true
      ? GitHubSpaceState.archived
      : GitHubSpaceState.usable;

  @override
  Future<({List<GitHubSpace> spaces, bool complete})> listSpaces() async {
    const step = 'space list';
    const perPage = 100;
    final owner = await account();
    final installation = await _installation();
    if (installation == null) throw const GitHubFailure(step);
    final spaces = <GitHubSpace>[];
    for (var page = 1; ; page++) {
      final (status, body) = await _call(
        step,
        'GET',
        '/user/installations/${installation.id}/repositories'
            '?per_page=$perPage&page=$page',
      );
      if (status != 200 || body is! Map || body['repositories'] is! List) {
        throw GitHubFailure(step, status);
      }
      final repositories = body['repositories'] as List;
      for (final one in repositories) {
        if (one
            case {
              'name': final String name,
              'owner': {'login': final String login},
            }
            when login == owner) {
          spaces.add(GitHubSpace(_state(one), owner: owner, name: name));
        }
      }
      if (repositories.length < perPage) {
        return (spaces: spaces, complete: installation.everywhere);
      }
    }
  }

  @override
  Future<GitHubSpace> findSpace(String name) async {
    const step = 'space';
    final owner = await account();
    GitHubSpace space(GitHubSpaceState state, {bool hasNotes = false}) =>
        GitHubSpace(state, owner: owner, name: name, hasNotes: hasNotes);

    final path = '/repos/$owner/$name';
    final (status, repository) = await _call(step, 'GET', path);
    // 301: it was renamed or moved, so the name is free again.
    if (status == 404 || status == 301) return space(GitHubSpaceState.missing);
    if (status != 200 || repository is! Map) throw GitHubFailure(step, status);
    final state = _state(repository);
    if (state != GitHubSpaceState.usable) return space(state);
    final files = await _files(path, repository['default_branch']);
    return isNotiumSpace(files)
        ? space(GitHubSpaceState.usable, hasNotes: holdsNotes(files))
        : space(GitHubSpaceState.foreign);
  }

  Future<List<String>> _files(String path, Object? branch) async {
    const step = 'space content';
    // 404 when nothing was ever sent (checked with GitHub on 23/12/2026).
    final (status, _) = await _call(step, 'GET', '$path/contents/');
    if (status == 404) return const [];
    if (status != 200 || branch is! String) throw GitHubFailure(step, status);
    final (treeStatus, tree) = await _call(
      step,
      'GET',
      '$path/git/trees/${Uri.encodeComponent(branch)}?recursive=1',
    );
    if (treeStatus != 200 || tree is! Map || tree['tree'] is! List) {
      throw GitHubFailure(step, treeStatus);
    }
    return [
      for (final entry in tree['tree'] as List)
        if (entry case {'type': 'blob', 'path': final String file}) file,
    ];
  }

  @override
  Future<GitHubSpace> createSpace(String name) async {
    const step = 'space creation';
    final owner = await account();
    final (status, body) = await _call(step, 'POST', '/user/repos', {
      'name': name,
      'private': true,
      'auto_init': false,
    });
    if (status == 201 && body is Map) {
      return GitHubSpace(
        body['private'] == true
            ? GitHubSpaceState.usable
            : GitHubSpaceState.public,
        owner: owner,
        name: name,
      );
    }
    if (status == 422 && '$body'.contains('already exists')) {
      return GitHubSpace(
        GitHubSpaceState.unreachable,
        owner: owner,
        name: name,
      );
    }
    throw GitHubFailure(step, status);
  }

  @override
  Future<({AddKeyResult result, String title})> addKey(
    GitHubSpace space, {
    required String title,
    required String publicKey,
  }) async {
    const step = 'key';
    final path = '/repos/${space.owner}/${space.name}/keys';
    // GitHub drops the comment at the end of the key.
    final key = publicKey.trim().split(' ').take(2).join(' ');
    final (listStatus, keys) = await _call(step, 'GET', '$path?per_page=100');
    if (listStatus != 200 || keys is! List) {
      throw GitHubFailure(step, listStatus);
    }
    for (final one in keys.whereType<Map<String, Object?>>()) {
      final same = '${one['key']}'.trim().split(' ').take(2).join(' ') == key;
      if (same && one['read_only'] == false) {
        return (
          result: AddKeyResult.alreadyThere,
          title: switch (one['title']) {
            final String known => known,
            _ => title,
          },
        );
      }
    }
    final (status, body) = await _call(step, 'POST', path, {
      'title': title,
      'key': key,
      'read_only': false,
    });
    if (status == 201) return (result: AddKeyResult.added, title: title);
    if (status == 422 && '$body'.contains('already in use')) {
      return (result: AddKeyResult.usedElsewhere, title: title);
    }
    throw GitHubFailure(step, status);
  }
}

/// Whether a space that holds [files] can be taken over (S13): it has at least
/// one note or a Notium folder, or nothing but hidden files.
bool isNotiumSpace(List<String> files) =>
    files.any((file) {
      final parts = file.split('/');
      return NoteFilename.pattern.hasMatch(parts.last) ||
          const {
            '.notium_img',
            '.notium_voice',
            '.trash',
          }.contains(parts.first);
    }) ||
    files.every((file) => file.split('/').any((part) => part.startsWith('.')));

/// Whether [files] hold at least one note, the trash aside.
bool holdsNotes(List<String> files) => files.any((file) {
  final parts = file.split('/');
  return parts.first != '.trash' && NoteFilename.pattern.hasMatch(parts.last);
});
