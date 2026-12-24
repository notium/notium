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

  /// Se connecte et va jusqu'au choix de l'espace (D-65).
  Future<void> toChoice() async {
    await start().askCode();
    await until(GitHubStep.choose);
  }

  test(
    'CA-S13-5, CA-S13-14 : sans aucun espace, rien n\'est créé avant '
    'l\'accord, puis Notium crée notium-notes sans demander de nom',
    () async {
      await notes.save('un');
      await start().askCode();
      expect(setup!.code!.userCode, 'ABCD-0001');
      await until(GitHubStep.choose);
      expect(setup!.account, 'moi');
      expect(setup!.selected, isNull);
      expect(setup!.nameNeeded, isFalse);
      expect(github.calls, ['code', 'lister']);
      expect(git.remotes, isEmpty);

      await setup!.useSelected();
      expect(setup!.step, GitHubStep.done);
      expect(github.calls, ['code', 'lister', 'créer notium-notes', 'clé']);
      expect(github.keys.single, ('Notium, Galaxy A54', keys.pair!.publicKey));
      expect(settings.syncAddress, 'git@github.com:moi/notium-notes.git');
      expect(settings.syncWithGitHub, isTrue);
      expect(git.remotes.last.keys.publicKey, keys.pair!.publicKey);
    },
  );

  test('CA-S13-6 : notium-notes est choisi d\'avance, et repris', () async {
    github.space = GitHubSpaceState.usable;
    await toChoice();
    expect(setup!.selected, 'notium-notes');
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.done);
    expect(github.calls.where((c) => c.startsWith('créer')), isEmpty);
    expect(git.remotes, hasLength(1));
  });

  test('CA-S13-15 : un autre espace peut être choisi', () async {
    github.spaces.addAll({
      'notium-notes': GitHubSpaceState.usable,
      'Travail': GitHubSpaceState.usable,
      'école': GitHubSpaceState.usable,
      'archives': GitHubSpaceState.usable,
    });
    await toChoice();
    expect(
      [for (final space in setup!.otherSpaces) space.name],
      ['archives', 'école', 'Travail'],
    );
    setup!.select('Travail');
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.done);
    expect(github.keySpaces, ['Travail']);
    expect(settings.syncAddress, 'git@github.com:moi/Travail.git');
  });

  for (final state in [GitHubSpaceState.public, GitHubSpaceState.archived]) {
    test('CA-S13-7, CA-S13-17 : un espace ${state.name} ne peut pas être '
        'choisi', () async {
      github.spaces.addAll({'notium-notes': state, 'autre': state});
      await toChoice();
      expect(setup!.usualSpace!.state, state);
      expect(setup!.selected, isNull, reason: 'en créer un autre');
      setup!.select('autre');
      setup!.select('notium-notes');
      expect(setup!.selected, isNull);
      expect(github.keys, isEmpty);
      expect(git.remotes, isEmpty);
    });
  }

  test('CA-S13-8 : un espace qui contient autre chose est refusé', () async {
    github.spaces.addAll({
      'notium-notes': GitHubSpaceState.foreign,
      'code': GitHubSpaceState.foreign,
    });
    await toChoice();
    // notium-notes est vérifié d'avance, les autres quand on les choisit.
    expect(setup!.usualSpace!.state, GitHubSpaceState.foreign);
    expect(setup!.selected, isNull);
    setup!.select('code');
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.choose);
    expect(setup!.problem, GitHubChoiceProblem.foreign);
    expect(github.keys, isEmpty);
    expect(git.remotes, isEmpty);
    expect(notes.syncConfigured, isFalse);
  });

  test('un espace rendu public après l\'affichage est refusé', () async {
    github.spaces['travail'] = GitHubSpaceState.usable;
    await toChoice();
    setup!.select('travail');
    github.spaces['travail'] = GitHubSpaceState.public;
    await setup!.useSelected();
    expect(setup!.problem, GitHubChoiceProblem.unavailable);
    expect(setup!.otherSpaces.single.state, GitHubSpaceState.public);
    expect(setup!.selected, isNull);
    expect(github.keys, isEmpty);
  });

  test('CA-S13-7 : un espace créé public ne reçoit rien', () async {
    github.created = GitHubSpaceState.public;
    await toChoice();
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.publicSpace);
    expect(
      setup!.spaceSettingsPage,
      'https://github.com/moi/notium-notes/settings',
    );
    expect(github.keys, isEmpty);
    expect(git.remotes, isEmpty);
  });

  group('CA-S13-16 : nom d\'un nouvel espace', () {
    setUp(() {
      github.spaces.addAll({
        'notium-notes': GitHubSpaceState.usable,
        'notium-notes-2': GitHubSpaceState.usable,
      });
    });

    test('demandé si notium-notes existe, avec un nom libre', () async {
      await toChoice();
      expect(setup!.nameNeeded, isTrue);
      expect(setup!.suggestedName, 'notium-notes-3');
      setup!.select(null);
      await setup!.useSelected(name: ' travail ');
      expect(setup!.step, GitHubStep.done);
      expect(settings.syncAddress, 'git@github.com:moi/travail.git');
    });

    test('refusé s\'il est pris ou si GitHub le changerait', () async {
      await toChoice();
      setup!.select(null);
      for (final name in ['', 'mes notes', 'école', '..', 'notes.git']) {
        await setup!.useSelected(name: name);
        expect(setup!.problem, GitHubChoiceProblem.invalidName, reason: name);
      }
      await setup!.useSelected(name: 'Notium-Notes-2');
      expect(setup!.problem, GitHubChoiceProblem.takenName);
      expect(github.calls.where((c) => c.startsWith('créer')), isEmpty);
      // Pris par un espace que Notium ne voit pas.
      github.hidden.add('perso');
      await setup!.useSelected(name: 'perso');
      expect(setup!.step, GitHubStep.choose);
      expect(setup!.problem, GitHubChoiceProblem.takenName);
      expect(github.keys, isEmpty);
    });
  });

  test('CA-S13-16, CA-S13-19 : notium-notes caché à Notium est signalé, puis '
      'proposé une fois autorisé', () async {
    github.hidden.add('notium-notes');
    await toChoice();
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.choose);
    expect(setup!.problem, GitHubChoiceProblem.hiddenSpace);
    expect(setup!.nameNeeded, isTrue);
    expect(github.keys, isEmpty);

    github.hidden.clear();
    github.space = GitHubSpaceState.usable;
    setup!.resumed();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(setup!.selected, 'notium-notes');
    expect(setup!.problem, isNull);
  });

  test('CA-S13-19 : au retour de GitHub, la liste est relue sans perdre le '
      'choix, même après une coupure', () async {
    github.spaces.addAll({
      'notium-notes': GitHubSpaceState.usable,
      'travail': GitHubSpaceState.usable,
    });
    await toChoice();
    setup!.select('travail');
    github.failures['lister'] = const GitHubFailure('space list');
    setup!.resumed();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(setup!.step, GitHubStep.choose);

    github.spaces['nouveau'] = GitHubSpaceState.usable;
    setup!.resumed();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    expect(
      [for (final space in setup!.otherSpaces) space.name],
      ['nouveau', 'travail'],
    );
    expect(setup!.selected, 'travail');
  });

  group('CA-S13-20, CA-S13-21 : notes des deux côtés', () {
    setUp(() {
      github.space = GitHubSpaceState.usable;
      github.withNotes.add('notium-notes');
    });

    test('rien ne part avant la confirmation', () async {
      await notes.save('locale');
      await toChoice();
      await setup!.useSelected();
      expect(setup!.step, GitHubStep.confirmMerge);
      expect(setup!.noteCount, 1);
      expect(setup!.spaceName, 'notium-notes');
      expect(github.keys, isEmpty);
      expect(git.remotes, isEmpty);

      setup!.backToChoice();
      expect(setup!.step, GitHubStep.choose);
      expect(setup!.selected, 'notium-notes');
      expect(github.keys, isEmpty);

      await setup!.useSelected();
      await setup!.merge();
      expect(setup!.step, GitHubStep.done);
      expect(git.remotes, hasLength(1));
      expect(notes.notes.single.text, 'locale');
    });

    test('pas de question si l\'appareil est sans note', () async {
      await toChoice();
      await setup!.useSelected();
      expect(setup!.step, GitHubStep.done);
    });

    test('pas de question si l\'espace est vide', () async {
      github.withNotes.clear();
      await notes.save('locale');
      await toChoice();
      await setup!.useSelected();
      expect(setup!.step, GitHubStep.done);
    });

    test('pas de question pour l\'espace déjà relié', () async {
      await notes.save('locale');
      await settings.setSyncRemote(
        'git@github.com:moi/notium-notes.git',
        withGitHub: true,
      );
      await toChoice();
      await setup!.useSelected();
      expect(setup!.step, GitHubStep.done);
    });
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
      await until(GitHubStep.choose);
    },
  );

  group('CA-S13-9 : l\'accès au compte est oublié', () {
    test(
      'réussite : avant la première synchronisation, et sans trace',
      () async {
        await toChoice();
        await setup!.useSelected();
        expect(setup!.step, GitHubStep.done);
        expect(github.forgotten, isTrue);
        expect('${prefs.values}', isNot(contains('secret')));
        final logged = [for (final e in log.entries) '${e.toJson()}'].join();
        expect(logged, isNot(contains('secret')));
        expect(logged, isNot(contains('moi')));
      },
    );

    test('abandon : en quittant l\'écran', () async {
      await toChoice();
      setup!.dispose();
      setup = null;
      expect(github.forgotten, isTrue);
    });

    test('échec : en quittant l\'écran, sans rien dans le journal', () async {
      github.failures['créer notium-notes'] = const GitHubFailure(
        'space creation',
        500,
      );
      await toChoice();
      await setup!.useSelected();
      expect(setup!.step, GitHubStep.failed);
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
    await until(GitHubStep.choose);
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
    await until(GitHubStep.choose);
  });

  test('CA-S13-12 : interrompue après la création, la mise en place reprend le '
      'même espace', () async {
    github.failures['clé'] = const GitHubFailure('key', 502);
    await toChoice();
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.failed);
    // Réessayer propose l'espace qui vient d'être créé…
    await setup!.prepare();
    expect(setup!.step, GitHubStep.choose);
    expect(setup!.selected, 'notium-notes');
    setup!.dispose();

    // … et recommencer l'assistant aussi.
    await toChoice();
    expect(setup!.selected, 'notium-notes');
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.done);
    expect(github.calls.where((c) => c.startsWith('créer')), hasLength(1));
    expect(github.keys, hasLength(1));
  });

  test('CA-S13-12 : créé malgré une réponse perdue, l\'espace est proposé, au '
      'lieu d\'en créer un second', () async {
    github.failures['créer notium-notes'] = const GitHubFailure('coupure');
    await toChoice();
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.failed);
    github.space = GitHubSpaceState.usable;
    await setup!.prepare();
    expect(setup!.step, GitHubStep.choose);
    expect(setup!.selected, 'notium-notes');
  });

  test(
    'une coupure de réseau pendant l\'attente ne fait pas échouer',
    () async {
      github.failures['attente'] = const GitHubFailure('access');
      await start().askCode();
      await until(GitHubStep.choose);
      expect(github.codeChecks, 2);
    },
  );

  test('un accès expiré redemande un code', () async {
    github.failures['lister'] = const GitHubFailure('space list', 401);
    await start().askCode();
    await until(GitHubStep.failed);
    expect(github.forgotten, isTrue);
    await setup!.prepare();
    await until(GitHubStep.choose);
    expect(github.codes, 2);
  });

  test('CA-S13-2 : si la première synchronisation échoue, réessayer ne '
      'redemande ni code ni clé', () async {
    git.failure = const GitFailure('coupure');
    await toChoice();
    await setup!.useSelected();
    expect(setup!.step, GitHubStep.failed);
    expect(notes.syncConfigured, isFalse);
    git.failure = null;
    await setup!.prepare();
    expect(setup!.step, GitHubStep.done);
    expect(github.calls, ['code', 'lister', 'créer notium-notes', 'clé']);
  });

  group('clé déjà utilisée par un autre espace', () {
    late String old;
    setUp(() async {
      old = await notes.publicKey();
      github.takenKeys.add(old);
    });

    test('une nouvelle clé la remplace après la synchronisation', () async {
      await toChoice();
      await setup!.useSelected();
      expect(setup!.step, GitHubStep.done);
      expect(keys.pair!.publicKey, isNot(old));
      expect(github.keys.single.$2, keys.pair!.publicKey);
    });

    test('l\'ancienne est gardée si la synchronisation échoue', () async {
      git.failure = const GitFailure('coupure');
      await toChoice();
      await setup!.useSelected();
      expect(setup!.step, GitHubStep.failed);
      expect(keys.pair!.publicKey, old);
    });
  });

  group('accès perdu (D-60)', () {
    setUp(() async {
      // Un autre nom, alors qu'un notium-notes existe aussi (CA-S12-9).
      github.spaces.addAll({
        'notium-notes': GitHubSpaceState.usable,
        'travail': GitHubSpaceState.usable,
      });
      await toChoice();
      setup!.select('travail');
      await setup!.useSelected();
      expect(setup!.step, GitHubStep.done);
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

    test('CA-S12-9 : reconnecter demande tout de suite un code et remet la '
        'clé sur l\'espace relié, sans redemander lequel', () async {
      await notes.save('locale');
      await syncSettled(notes);
      github.withNotes.add('travail');
      github.keys.clear();
      github.keySpaces.clear();
      git.failure = null;
      start(reconnecting: true);
      await until(GitHubStep.done);
      expect(github.calls, ['code', 'chercher travail', 'clé']);
      expect(github.keySpaces, ['travail']);
      expect(settings.syncAddress, 'git@github.com:moi/travail.git');
      expect(notes.accessLost, isFalse);
    });

    test('un autre compte GitHub ne relie rien, et réessayer redemande un '
        'code', () async {
      github
        ..login = 'quelqu-un'
        ..installed = false;
      github.keys.clear();
      start(reconnecting: true);
      await until(GitHubStep.otherAccount);
      expect(setup!.linkedAccount, 'moi');
      expect(github.calls, ['code']);
      expect(github.forgotten, isTrue);
      github
        ..login = 'Moi'
        ..installed = true;
      git.failure = null;
      await setup!.prepare();
      await until(GitHubStep.done);
      expect(github.codes, 3);
    });

    for (final (state, step) in [
      (GitHubSpaceState.public, GitHubStep.publicSpace),
      (GitHubSpaceState.foreign, GitHubStep.foreignSpace),
      (GitHubSpaceState.archived, GitHubStep.foreignSpace),
    ]) {
      test('l\'espace relié est devenu ${state.name} : aucune clé', () async {
        github.spaces['travail'] = state;
        github.keys.clear();
        git.failure = null;
        start(reconnecting: true);
        await until(step);
        expect(setup!.spaceName, 'travail');
        expect(github.keys, isEmpty);
        github.spaces['travail'] = GitHubSpaceState.usable;
        await setup!.prepare();
        expect(setup!.step, GitHubStep.done);
      });
    }

    test('CA-S12-10 : après une dissociation, un autre espace peut être '
        'relié', () async {
      git.failure = null;
      await notes.disconnect();
      await toChoice();
      expect(setup!.selected, 'notium-notes');
      await setup!.useSelected();
      expect(settings.syncAddress, 'git@github.com:moi/notium-notes.git');
      expect(github.spaces, contains('travail'));
    });

    test(
      'CA-S12-6 : un espace disparu n\'est recréé qu\'après confirmation',
      () async {
        github.spaces.remove('travail');
        github.keys.clear();
        git.failure = null;
        start(reconnecting: true);
        await until(GitHubStep.confirmCreate);
        expect(github.calls, ['code', 'chercher travail']);
        await setup!.recreateSpace();
        expect(setup!.step, GitHubStep.done);
        expect(github.calls, contains('créer travail'));
      },
    );
  });

  test('dissocier oublie que GitHub était relié', () async {
    await toChoice();
    await setup!.useSelected();
    await notes.disconnect();
    expect(settings.syncWithGitHub, isFalse);
  });
}
