// Clé du serveur de synchronisation (bug signalé par Bertrand le
// 19/12/2026 : « the server key has changed » alors que github.com n'avait
// pas changé de clé ; seul le type de clé demandé avait changé, après
// l'ajout de github.com à ~/.ssh/known_hosts).
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/git/git_engine.dart';

void main() {
  const ecdsa = 'p2QAMXNIC1TJYWeIOttrVc98/R1BUFWu3/LiyKgUfQM=';
  const ed25519 = '+DiY3wvvV6TuJJhbpZisF/zLDA0zPMSvHdkr4UvCOqU=';

  test('bug du 19/12/2026 : une autre clé du même serveur, reconnue par '
      '~/.ssh/known_hosts, est acceptée', () {
    expect(
      trustHostKey(known: ecdsa, seen: ed25519, inKnownHosts: true),
      isTrue,
    );
  });

  test('une clé différente et inconnue de ~/.ssh/known_hosts est refusée', () {
    expect(
      trustHostKey(known: ecdsa, seen: ed25519, inKnownHosts: false),
      isFalse,
    );
  });

  test('la clé déjà vue est acceptée, avec ou sans known_hosts', () {
    expect(
      trustHostKey(known: ecdsa, seen: ecdsa, inKnownHosts: false),
      isTrue,
    );
    expect(trustHostKey(known: ecdsa, seen: ecdsa, inKnownHosts: true), isTrue);
  });

  test('première connexion : la clé est acceptée', () {
    expect(trustHostKey(known: null, seen: ecdsa, inKnownHosts: false), isTrue);
  });
}
