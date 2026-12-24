// Dialogue avec GitHub pour l'assistant de synchronisation (S13, D-58),
// contre un faux GitHub sur 127.0.0.1.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/github/github_api.dart';
import 'package:notium/core/github/github_client.dart';

typedef Answer = (int, Object?);

void main() {
  late HttpServer server;
  late GitHubClient client;

  /// Réponses par « MÉTHODE chemin », et requêtes reçues.
  late Map<String, Answer> answers;
  late List<(String route, String? token, Object? body)> requests;

  setUp(() async {
    server = await HttpServer.bind('127.0.0.1', 0);
    requests = [];
    answers = {
      'POST /login/device/code': (
        200,
        {
          'device_code': 'DEVICE',
          'user_code': 'ABCD-1234',
          'verification_uri': 'https://github.com/login/device',
          'expires_in': 900,
          'interval': 7,
        },
      ),
      'POST /login/oauth/access_token': (200, {'access_token': 'TOKEN'}),
      'GET /user': (200, {'login': 'moi'}),
    };
    server.listen((request) async {
      final route = '${request.method} ${request.uri}';
      final body = await utf8.decodeStream(request);
      requests.add((
        route,
        request.headers.value('authorization'),
        body.isEmpty ? null : jsonDecode(body),
      ));
      final (status, answer) = answers[route] ?? (404, {'message': 'absent'});
      request.response
        ..statusCode = status
        ..write(answer is String ? answer : jsonEncode(answer));
      await request.response.close();
    });
    final url = Uri.parse('http://127.0.0.1:${server.port}');
    client = GitHubClient(web: url, api: url);
  });
  tearDown(() => server.close(force: true));

  Future<GitHubAccess> access() async {
    final answer = await client.checkCode(await client.requestCode());
    return (answer as CodeAccepted).access;
  }

  const space = '/repos/moi/notium-notes';
  void repository({bool private = true, bool archived = false}) =>
      answers['GET $space'] = (
        200,
        {'private': private, 'archived': archived, 'default_branch': 'main'},
      );
  void files(List<String> paths) {
    answers['GET $space/contents/'] = (200, <Object>[]);
    answers['GET $space/git/trees/main?recursive=1'] = (
      200,
      {
        'tree': [
          for (final path in paths) {'type': 'blob', 'path': path},
        ],
      },
    );
  }

  test('le code est demandé sans aucun secret (SEC-01)', () async {
    final code = await client.requestCode();
    expect(code.userCode, 'ABCD-1234');
    expect(code.interval, const Duration(seconds: 7));
    expect(requests.single.$3, {'client_id': GitHubClient.clientId});
    expect('$code', isNot(contains('DEVICE')));
  });

  test('réponses à l\'attente du code', () async {
    final code = await client.requestCode();
    Future<CodeAnswer> withError(String error) {
      answers['POST /login/oauth/access_token'] = (200, {'error': error});
      return client.checkCode(code);
    }

    expect(await withError('authorization_pending'), isA<CodePending>());
    final slow = await withError('slow_down');
    expect((slow as CodePending).slowDown, isTrue);
    expect(await withError('expired_token'), isA<CodeExpired>());
    expect(await withError('access_denied'), isA<CodeRefused>());
    await expectLater(
      withError('device_flow_disabled'),
      throwsA(isA<GitHubFailure>()),
    );
  });

  test(
    'installé seulement si Notium l\'est sur le compte de la personne',
    () async {
      final github = await access();
      void installations(List<Object> list) =>
          answers['GET /user/installations?per_page=100'] = (
            200,
            {'installations': list},
          );
      installations([]);
      expect(await github.isInstalled(), isFalse);
      installations([
        {
          'id': 1,
          'account': {'login': 'son-entreprise'},
          'suspended_at': null,
        },
      ]);
      expect(await github.isInstalled(), isFalse);
      installations([
        {
          'id': 2,
          'account': {'login': 'moi'},
          'suspended_at': '2026-12-24T10:00:00Z',
        },
      ]);
      expect(await github.isInstalled(), isFalse, reason: 'suspendu');
      installations([
        {
          'id': 2,
          'account': {'login': 'moi'},
          'suspended_at': null,
        },
      ]);
      expect(await github.isInstalled(), isTrue);
    },
  );

  test('CA-S13-17, CA-S13-18 : liste des espaces du compte, sur plusieurs '
      'pages, sans ceux des autres', () async {
    answers['GET /user/installations?per_page=100'] = (
      200,
      {
        'installations': [
          {
            'id': 1,
            'account': {'login': 'son-entreprise'},
            'suspended_at': null,
          },
          {
            'id': 2,
            'account': {'login': 'moi'},
            'suspended_at': null,
            'repository_selection': 'selected',
          },
        ],
      },
    );
    Map<String, Object> one(
      String name, {
      String owner = 'moi',
      bool private = true,
      bool archived = false,
    }) => {
      'name': name,
      'owner': {'login': owner},
      'private': private,
      'archived': archived,
    };
    const list = 'GET /user/installations/2/repositories?per_page=100&page=';
    answers['${list}1'] = (
      200,
      {
        'repositories': [for (var i = 0; i < 100; i++) one('n$i')],
      },
    );
    answers['${list}2'] = (
      200,
      {
        'repositories': [
          one('travail'),
          one('vitrine', private: false),
          one('vieux', archived: true),
          one('ailleurs', owner: 'son-entreprise'),
        ],
      },
    );
    final (:spaces, :complete) = await (await access()).listSpaces();
    expect(complete, isFalse, reason: 'seulement certains espaces');
    expect(spaces, hasLength(103));
    expect(
      [for (final space in spaces.skip(100)) (space.name, space.state)],
      [
        ('travail', GitHubSpaceState.usable),
        ('vitrine', GitHubSpaceState.public),
        ('vieux', GitHubSpaceState.archived),
      ],
    );
    expect(spaces[100].address, 'git@github.com:moi/travail.git');

    // « All repositories » : rien ne peut manquer.
    ((answers['GET /user/installations?per_page=100']!.$2
                as Map)['installations']
            as List)[1]['repository_selection'] =
        'all';
    expect((await (await access()).listSpaces()).complete, isTrue);

    // Une page en erreur ne passe pas pour la fin de la liste.
    answers['${list}2'] = (500, {'message': 'panne'});
    final github = await access();
    await expectLater(github.listSpaces(), throwsA(isA<GitHubFailure>()));
  });

  group('espace existant', () {
    Future<GitHubSpaceState> state() async =>
        (await (await access()).findSpace('notium-notes')).state;

    test('absent, ou renommé', () async {
      expect(await state(), GitHubSpaceState.missing);
      answers['GET $space'] = (301, {'message': 'Moved Permanently'});
      expect(await state(), GitHubSpaceState.missing);
    });

    test('CA-S13-7 : public', () async {
      repository(private: false);
      expect(await state(), GitHubSpaceState.public);
    });

    test('privé et vide', () async {
      repository();
      expect(await state(), GitHubSpaceState.usable);
    });

    test('CA-S13-6 : des notes, même seulement dans un dossier', () async {
      repository();
      files(['Boîte/20261223_180000_123456.md', 'autre.txt']);
      expect(await state(), GitHubSpaceState.usable);
    });

    test('CA-S13-8 : autre contenu, ou espace archivé', () async {
      repository();
      files(['lib/main.dart', 'README.md']);
      expect(await state(), GitHubSpaceState.foreign);
      repository(archived: true);
      expect(await state(), GitHubSpaceState.archived);
    });

    test(
      'une erreur de GitHub n\'est jamais prise pour un espace vide',
      () async {
        repository();
        answers['GET $space/contents/'] = (500, {'message': 'panne'});
        await expectLater(state(), throwsA(isA<GitHubFailure>()));
        answers['GET $space'] = (403, {'message': 'refus'});
        await expectLater(state(), throwsA(isA<GitHubFailure>()));
      },
    );
  });

  test('CA-S13-20 : l\'espace dit s\'il contient déjà des notes', () async {
    Future<bool> hasNotes() async =>
        (await (await access()).findSpace('notium-notes')).hasNotes;
    repository();
    expect(await hasNotes(), isFalse);
    files(['.trash/20261223_180000_123456.md']);
    expect(await hasNotes(), isFalse, reason: 'corbeille');
    files(['Boîte/20261223_180000_123456.md']);
    expect(await hasNotes(), isTrue);
  });

  test('noms que GitHub garde tels quels', () {
    for (final name in ['notium-notes-2', 'Mes_notes.perso', 'a']) {
      expect(isGitHubSpaceName(name), isTrue, reason: name);
    }
    for (final name in [
      '',
      'a b',
      'été',
      'a/b',
      '.',
      '..',
      'a.git',
      'a' * 101,
    ]) {
      expect(isGitHubSpaceName(name), isFalse, reason: name);
    }
  });

  test('espace Notium reconnu à ses fichiers', () {
    expect(isNotiumSpace([]), isTrue);
    expect(isNotiumSpace(['.gitattributes']), isTrue);
    expect(isNotiumSpace(['.trash/vieux.md']), isTrue);
    expect(isNotiumSpace(['.notium_img/2026/12/23/a.jpg', 'x.txt']), isTrue);
    expect(isNotiumSpace(['README.md']), isFalse);
    expect(isNotiumSpace(['.gitignore', 'main.py']), isFalse);
  });

  group('création', () {
    test('CA-S13-5 : l\'espace est demandé privé et vide', () async {
      answers['POST /user/repos'] = (201, {'private': true});
      final created = await (await access()).createSpace('notium-notes');
      expect(created.state, GitHubSpaceState.usable);
      expect(created.address, 'git@github.com:moi/notium-notes.git');
      expect(requests.last.$3, {
        'name': 'notium-notes',
        'private': true,
        'auto_init': false,
      });
    });

    test(
      'CA-S13-7 : créé public malgré tout, il n\'est pas utilisable',
      () async {
        answers['POST /user/repos'] = (201, {'private': false});
        final created = await (await access()).createSpace('notium-notes');
        expect(created.state, GitHubSpaceState.public);
      },
    );

    test('nom déjà pris par un espace que Notium ne voit pas', () async {
      answers['POST /user/repos'] = (
        422,
        {
          'message': 'Repository creation failed.',
          'errors': [
            {'message': 'name already exists on this account'},
          ],
        },
      );
      final created = await (await access()).createSpace('notium-notes');
      expect(created.state, GitHubSpaceState.unreachable);
    });
  });

  group('clé', () {
    const key = 'ssh-ed25519 AAAA notium';
    Future<({AddKeyResult result, String title})> add() async =>
        (await access()).addKey(
          const GitHubSpace(GitHubSpaceState.usable, owner: 'moi'),
          title: 'Notium, A54',
          publicKey: key,
        );

    test('déposée avec le droit d\'écriture', () async {
      answers['GET $space/keys?per_page=100'] = (200, <Object>[]);
      answers['POST $space/keys'] = (201, {});
      expect((await add()).result, AddKeyResult.added);
      expect(requests.last.$3, {
        'title': 'Notium, A54',
        'key': 'ssh-ed25519 AAAA',
        'read_only': false,
      });
    });

    test('CA-S13-12 : déjà là, elle n\'est pas ajoutée deux fois', () async {
      answers['GET $space/keys?per_page=100'] = (
        200,
        [
          {
            'title': 'ajoutée à la main',
            'key': 'ssh-ed25519 AAAA',
            'read_only': false,
          },
        ],
      );
      // Bug du 24/12/2026 : elle garde son nom, que Notium doit connaître.
      expect(await add(), (
        result: AddKeyResult.alreadyThere,
        title: 'ajoutée à la main',
      ));
      expect(requests.where((r) => r.$1 == 'POST $space/keys'), isEmpty);
    });

    test('prise par un autre espace', () async {
      answers['GET $space/keys?per_page=100'] = (200, <Object>[]);
      answers['POST $space/keys'] = (
        422,
        {
          'errors': [
            {'message': 'key is already in use'},
          ],
        },
      );
      expect((await add()).result, AddKeyResult.usedElsewhere);
    });
  });

  test('CA-S13-9 : une fois oublié, l\'accès ne sert plus', () async {
    final github = await access();
    await github.findSpace('notium-notes');
    expect(requests.last.$2, 'Bearer TOKEN');
    github.forget();
    final before = requests.length;
    await expectLater(
      github.findSpace('notium-notes'),
      throwsA(isA<GitHubFailure>()),
    );
    expect(requests, hasLength(before));
  });

  test(
    'sans réseau ou avec une réponse illisible : une erreur sans secret',
    () async {
      answers['POST /login/device/code'] = (200, '<html>');
      await expectLater(client.requestCode(), throwsA(isA<GitHubFailure>()));
      await server.close(force: true);
      await expectLater(
        client.requestCode(),
        throwsA(isA<GitHubFailure>().having((e) => e.status, 'statut', isNull)),
      );
    },
  );

  test('page des clés d\'un espace', () {
    expect(
      githubKeysPage('git@github.com:moi/notium-notes.git'),
      'https://github.com/moi/notium-notes/settings/keys',
    );
    expect(githubKeysPage('git@example.org:moi/notes.git'), isNull);
  });
}
