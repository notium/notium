// Demandé par Bertrand le 18/12/2026 : sans connexion, l'icône de
// synchronisation l'indique, et la synchronisation reprend d'elle-même quand
// la connexion revient.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/log/app_log.dart';
import 'package:notium/core/notes/note_store.dart';
import 'package:notium/core/ssh/reachability.dart';
import 'package:notium/core/ssh/ssh_address.dart';

import '../fakes.dart';
import 'notes_controller_test.dart' show syncSettled;

class FakeReachability implements Reachability {
  bool reachable = true;
  int probes = 0;

  @override
  Future<bool> canReach(SshAddress address) async {
    probes++;
    return reachable;
  }
}

void main() {
  late Directory temp;
  late FakeGit git;
  late FakeReachability network;
  late MemoryAppLog log;
  late NotesController notes;
  final address = SshAddress.tryParse('git@example.org:moi/notes.git')!;
  const retry = Duration(milliseconds: 40);

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('notium_offline');
    git = FakeGit();
    network = FakeReachability();
    log = MemoryAppLog();
    notes = NotesController(
      store: NoteStore(notesDirectory(temp)),
      git: git,
      keys: MemoryKeyStore(),
      settings: await AppSettings.load(MemoryPreferencesStore()),
      log: log,
      reachability: network,
      offlineRetry: retry,
    );
    await notes.start();
    await notes.connect(address);
  });
  tearDown(() {
    notes.dispose();
    temp.deleteSync(recursive: true);
  });

  /// Coupe la connexion, puis lance une synchronisation qui échoue.
  Future<void> goOffline() async {
    network.reachable = false;
    git.failure = const GitFailure('failed to resolve address');
    await notes.sync();
  }

  test('un échec sans connexion donne l\'état « hors connexion », pas une '
      'erreur', () async {
    await goOffline();
    expect(notes.syncStatus, SyncStatus.offline);
    expect(log.entries.last.event, 'hors connexion');
    expect(log.entries.where((e) => e.level == 'error'), isEmpty);
  });

  test('un échec avec connexion reste une erreur', () async {
    git.failure = const GitFailure('refus');
    await notes.sync();
    expect(notes.syncStatus, SyncStatus.failed);
  });

  test('hors connexion, une opération ne relance pas la synchronisation et '
      'l\'icône ne bouge pas', () async {
    await goOffline();
    final syncs = git.remotes.length;
    final states = <SyncStatus>[];
    notes.addListener(() => states.add(notes.syncStatus));

    await notes.save('pendant la coupure');
    await syncSettled(notes);

    expect(git.remotes, hasLength(syncs));
    expect(states, isNot(contains(SyncStatus.running)));
    expect(notes.syncStatus, SyncStatus.offline);
    expect(git.commits.last, isNotEmpty, reason: 'le commit local est fait');
  });

  test('au retour de la connexion, la synchronisation reprend seule et '
      'l\'état revient à la normale', () async {
    await goOffline();
    final syncs = git.remotes.length;
    await Future<void>.delayed(retry * 3);
    expect(notes.syncStatus, SyncStatus.offline);
    expect(network.probes, greaterThan(1), reason: 'essais réguliers');

    network.reachable = true;
    git.failure = null;
    await Future<void>.delayed(retry * 3);
    await syncSettled(notes);

    expect(notes.syncStatus, SyncStatus.idle);
    expect(git.remotes.length, syncs + 1);
    expect(log.entries.map((e) => e.event), contains('connexion rétablie'));

    // Plus d'essais une fois la connexion revenue.
    final probes = network.probes;
    await Future<void>.delayed(retry * 3);
    expect(network.probes, probes);
    expect(git.remotes.length, syncs + 1);
  });

  test('dissocier hors connexion arrête les essais', () async {
    await goOffline();
    await notes.disconnect();
    expect(notes.syncStatus, SyncStatus.idle);
    final probes = network.probes;
    await Future<void>.delayed(retry * 3);
    expect(network.probes, probes);
  });

  group('SocketReachability', () {
    test('joint un serveur qui écoute', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(server.close);
      server.listen((client) => client.destroy());
      final local = SshAddress.tryParse(
        'ssh://git@127.0.0.1:${server.port}/notes.git',
      )!;
      expect(await const SocketReachability().canReach(local), isTrue);
    });

    test('ne joint pas un port fermé', () async {
      final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final port = server.port;
      await server.close();
      final local = SshAddress.tryParse('ssh://git@127.0.0.1:$port/notes.git')!;
      expect(await const SocketReachability().canReach(local), isFalse);
    });
  });

  test('le port SSH vaut 22, sauf s\'il est donné', () {
    expect(SshAddress.tryParse('git@github.com:moi/notes.git')!.port, 22);
    expect(SshAddress.tryParse('ssh://git@hote/notes.git')!.port, 22);
    expect(SshAddress.tryParse('ssh://git@hote:2222/notes.git')!.port, 2222);
  });
}
