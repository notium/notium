// Mise en place automatisée chez GitHub (S13, D-57 à D-60).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/github_setup.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/github/github_api.dart';
import 'package:notium/core/log/app_log.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/ssh/reachability.dart';
import 'package:notium/core/ssh/ssh_address.dart';

import '../fakes.dart';
import 'notes_controller_test.dart' show syncSettled;

class _Network implements Reachability {
  bool reachable = true;

  @override
  Future<bool> canReach(SshAddress address) async => reachable;
}

void main() {
  late Directory temp;
  late FakeGit git;
  late MemoryKeyStore keys;
  late MemoryPreferencesStore prefs;
  late AppSettings settings;
  late MemoryAppLog log;
  late _Network network;
  late NotesController notes;
  late FakeGitHub github;
  GitHubSetup? setup;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('notium_github');
    git = FakeGit();
    keys = MemoryKeyStore();
    prefs = MemoryPreferencesStore();
    settings = await AppSettings.load(prefs);
    log = MemoryAppLog();
    network = _Network();
    github = FakeGitHub();
    notes = NotesController(
      store: NoteStore(notesDirectory(temp)),
      git: git,
      keys: keys,
      settings: settings,
      log: log,
      reachability: network,
    );
    await notes.start();
  });
  tearDown(() {
    setup?.dispose();
    setup = null;
    notes.dispose();
    temp.deleteSync(recursive: true);
  });

  GitHubSetup start({bool reconnecting = false}) => setup = GitHubSetup(
    api: github,
    notes: notes,
    device: FakeDevice(),
    reconnecting: reconnecting,
    installCheck: const Duration(milliseconds: 10),
    keyRetry: const Duration(milliseconds: 1),
  );

  Future<void> until(GitHubStep step) async {
    for (var i = 0; i < 300 && setup!.step != step; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(setup!.step, step);
  }

  test('CA-S13-5 : sans espace, Notium le crée, y dépose la clé de l\'appareil '
      'et synchronise', () async {
    await notes.save('un');
    await start().askCode();
    expect(setup!.code!.userCode, 'ABCD-0001');
    await until(GitHubStep.done);

    expect(github.calls, ['code', 'chercher', 'créer', 'clé']);
    expect(github.keys.single, ('Notium, Galaxy A54', keys.pair!.publicKey));
    expect(settings.syncAddress, 'git@github.com:moi/notium-notes.git');
    expect(settings.syncWithGitHub, isTrue);
    expect(git.remotes.last.keys.publicKey, keys.pair!.publicKey);
  });

  test('CA-S13-6 : un espace déjà là est repris, pas recréé', () async {
    github.space = GitHubSpaceState.usable;
    await start().askCode();
    await until(GitHubStep.done);
    expect(github.calls, ['code', 'chercher', 'clé']);
    expect(git.remotes, hasLength(1));
  });

  for (final (state, step, name) in [
    (GitHubSpaceState.public, GitHubStep.publicSpace, 'CA-S13-7 : public'),
    (GitHubSpaceState.foreign, GitHubStep.foreignSpace, 'CA-S13-8 : autre'),
  ]) {
    test('$name : rien n\'est déposé ni envoyé, et réessayer suffit', () async {
      github.space = state;
      await start().askCode();
      await until(step);
      expect(github.keys, isEmpty);
      expect(git.remotes, isEmpty);
      expect(notes.syncConfigured, isFalse);

      github.space = GitHubSpaceState.usable;
      await setup!.prepare();
      expect(setup!.step, GitHubStep.done);
      expect(github.codes, 1, reason: 'pas de nouveau code');
    });
  }

  test('CA-S13-7 : un espace créé public ne reçoit rien', () async {
    github.created = GitHubSpaceState.public;
    await start().askCode();
    await until(GitHubStep.publicSpace);
    expect(
      setup!.spaceSettingsPage,
      'https://github.com/moi/notium-notes/settings',
    );
    expect(github.keys, isEmpty);
    expect(git.remotes, isEmpty);
  });

  test('un espace que Notium ne voit pas est signalé à part', () async {
    github.created = GitHubSpaceState.unreachable;
    await start().askCode();
    await until(GitHubStep.unreachableSpace);
    expect(github.keys, isEmpty);
  });

  test(
    'l\'installation est attendue, puis la mise en place continue',
    () async {
      github.installed = false;
      await start().askCode();
      await until(GitHubStep.install);
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(setup!.step, GitHubStep.install);
      github.installed = true;
      await until(GitHubStep.done);
    },
  );

  group('CA-S13-9 : l\'accès au compte est oublié', () {
    test(
      'réussite : avant la première synchronisation, et sans trace',
      () async {
        await start().askCode();
        await until(GitHubStep.done);
        expect(github.forgotten, isTrue);
        expect('${prefs.values}', isNot(contains('secret')));
        final logged = [for (final e in log.entries) '${e.toJson()}'].join();
        expect(logged, isNot(contains('secret')));
        expect(logged, isNot(contains('moi')));
      },
    );

    test('abandon : en quittant l\'écran', () async {
      github.space = GitHubSpaceState.foreign;
      await start().askCode();
      await until(GitHubStep.foreignSpace);
      setup!.dispose();
      setup = null;
      expect(github.forgotten, isTrue);
    });

    test('échec : en quittant l\'écran, sans rien dans le journal', () async {
      github.failures['créer'] = const GitHubFailure('space creation', 500);
      await start().askCode();
      await until(GitHubStep.failed);
      setup!.dispose();
      setup = null;
      expect(github.forgotten, isTrue);
      expect(log.entries.last.detail, 'GitHubFailure: space creation (500)');
    });
  });

  test('CA-S13-10 : un code expiré est remplacé', () async {
    github.answers.addAll([const CodePending(), const CodeExpired()]);
    // Le deuxième code reste en attente le temps de le lire.
    github.answers.addAll(List.filled(1000, const CodePending()));
    await start().askCode();
    for (var i = 0; i < 100 && !setup!.codeRenewed; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    await until(GitHubStep.code);
    expect(setup!.code!.userCode, 'ABCD-0002');
    github.answers.clear();
    await until(GitHubStep.done);
  });

  test('CA-S13-11 : un refus ramène au début, sans rien créer', () async {
    github.answers.add(const CodeRefused());
    await start().askCode();
    for (var i = 0; i < 100 && !setup!.refused; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    expect(setup!.step, GitHubStep.account);
    expect(github.calls, ['code']);
    await setup!.askCode();
    expect(setup!.refused, isFalse);
    await until(GitHubStep.done);
  });

  test('CA-S13-12 : interrompue après la création, la mise en place reprend le '
      'même espace', () async {
    github.failures['clé'] = const GitHubFailure('key', 502);
    await start().askCode();
    await until(GitHubStep.failed);
    setup!.dispose();

    await start().askCode();
    await until(GitHubStep.done);
    expect(github.calls.where((c) => c == 'créer'), hasLength(1));
    expect(github.keys, hasLength(1));
  });

  test(
    'une coupure de réseau pendant l\'attente ne fait pas échouer',
    () async {
      github.failures['attente'] = const GitHubFailure('access');
      await start().askCode();
      await until(GitHubStep.done);
      expect(github.codeChecks, 2);
    },
  );

  test('un accès expiré redemande un code', () async {
    github.failures['chercher'] = const GitHubFailure('space', 401);
    await start().askCode();
    await until(GitHubStep.failed);
    expect(github.forgotten, isTrue);
    await setup!.prepare();
    await until(GitHubStep.done);
    expect(github.codes, 2);
  });

  test('CA-S13-2 : si la première synchronisation échoue, réessayer ne '
      'redemande ni code ni clé', () async {
    git.failure = const GitFailure('coupure');
    await start().askCode();
    await until(GitHubStep.failed);
    expect(notes.syncConfigured, isFalse);
    git.failure = null;
    await setup!.prepare();
    expect(setup!.step, GitHubStep.done);
    expect(github.calls, ['code', 'chercher', 'créer', 'clé']);
  });

  group('clé déjà utilisée par un autre espace', () {
    late String old;
    setUp(() async {
      old = await notes.publicKey();
      github.takenKeys.add(old);
    });

    test('une nouvelle clé la remplace après la synchronisation', () async {
      await start().askCode();
      await until(GitHubStep.done);
      expect(keys.pair!.publicKey, isNot(old));
      expect(github.keys.single.$2, keys.pair!.publicKey);
    });

    test('l\'ancienne est gardée si la synchronisation échoue', () async {
      git.failure = const GitFailure('coupure');
      await start().askCode();
      await until(GitHubStep.failed);
      expect(keys.pair!.publicKey, old);
    });
  });

  group('accès perdu (D-60)', () {
    setUp(() async {
      github.space = GitHubSpaceState.usable;
      await start().askCode();
      await until(GitHubStep.done);
      setup!.dispose();
      setup = null;
      github.calls.clear();
      git.failure = const AccessDenied('refus');
    });

    test('CA-S12-4 : le refus est reconnu, les notes restent', () async {
      await notes.save('gardée');
      await syncSettled(notes);
      expect(notes.accessLost, isTrue);
      expect(notes.notes.single.text, 'gardée');
      expect(git.commits, hasLength(1));
    });

    test('CA-S12-5 : sans réseau, l\'accès n\'est pas dit perdu', () async {
      git.failure = const GitFailure('failed to resolve address');
      network.reachable = false;
      await notes.sync();
      expect(notes.syncStatus, SyncStatus.offline);
      expect(notes.accessLost, isFalse);
    });

    test('reconnecter demande tout de suite un code et remet la clé', () async {
      await notes.sync();
      github.keys.clear();
      git.failure = null;
      start(reconnecting: true);
      await until(GitHubStep.done);
      expect(github.calls, ['code', 'chercher', 'clé']);
      expect(github.keys, hasLength(1));
      expect(notes.accessLost, isFalse);
    });

    test(
      'CA-S12-6 : un espace disparu n\'est recréé qu\'après confirmation',
      () async {
        github.space = GitHubSpaceState.missing;
        github.keys.clear();
        git.failure = null;
        start(reconnecting: true);
        await until(GitHubStep.confirmCreate);
        expect(github.calls, ['code', 'chercher']);
        await setup!.createSpace();
        expect(setup!.step, GitHubStep.done);
        expect(github.calls, contains('créer'));
      },
    );
  });

  test('dissocier oublie que GitHub était relié', () async {
    await start().askCode();
    await until(GitHubStep.done);
    await notes.disconnect();
    expect(settings.syncWithGitHub, isFalse);
  });
}
