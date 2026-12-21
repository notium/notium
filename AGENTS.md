# AGENTS.md : Notium

Consignes pour tout assistant de code (Qwen Code, Claude Code…) qui travaille dans ce dépôt. Elles sont valables pour toutes les tâches.

- État de l'ensemble du projet, travaux ouverts et décisions : [PASSATION.md dans notium-bg](https://github.com/notium/notium-bg/blob/main/docs/PASSATION.md). À lire au début d'une reprise.
- Construction, signature, traductions, dépendances : [README.md](README.md).

## Le projet en bref

Notium est une application de prise de notes en Flutter, pour Android d'abord, puis Linux et Windows 11. Une note est un fichier Markdown dans un dépôt Git local, synchronisable par SSH. Principes : simplicité, vie privée, fonctionnement hors ligne, **aucune perte de note**. [Notium BG](https://github.com/notium/notium-bg) est le compagnon qui transcrit les notes vocales sur un poste Linux.

## Travailler avec Bertrand

- Bertrand est product manager : il décide du fonctionnel, pas du détail technique. Répondre **en français**, avec des phrases simples, le résultat d'abord.
- Quand une demande est ambiguë et change le comportement vu par l'utilisateur, poser la question avec des options et une recommandation. Sinon, choisir et le dire.
- Dire franchement ce qui n'a pas été vérifié. Ne jamais écrire qu'un test passe sans l'avoir lancé.
- Commits, pull requests et documentation en français.

## Règles à ne jamais enfreindre

1. **Ne jamais perdre une note.** Écriture atomique, commit avant toute suppression, aucune version détruite en cas de conflit ou d'erreur.
2. **Vie privée.** Le journal (`lib/core/log/app_log.dart`) ne contient jamais de contenu ni de nom de note, et reste local. Aucun service de rapport d'erreurs.
3. **Secrets.** La clé SSH reste dans le coffre du système. Jamais dans un fichier, un journal ou un commit.
4. **Couches séparées.** `lib/core/` ne dépend jamais de `lib/ui/`. Chaque choix technique (Git, index, coffre…) reste derrière une interface de `lib/core/`.
5. **Un seul comportement sur toutes les plateformes**, thème sombre uniquement, et vocabulaire Git masqué hors des écrans de synchronisation.
6. **Le nom d'un fichier de note ne change pas** quand on modifie la note. Le Markdown enregistré est celui qui a été saisi.
7. **Pas de code copié** d'un autre projet sans licence compatible CeCILL v2.1, revue et tracée dans le SBOM.
8. **Ne pas utiliser les vraies notes** pour un essai. `tool/run_prototype_test.sh` utilise un dossier et un trousseau temporaires.

## Commandes

Flutter **3.50.3**, Dart 3.14. Les paquets système sont listés dans le README.

```sh
flutter pub get
flutter test test/core/notes_test.dart                # un seul fichier
flutter test --plain-name "texte du nom du test"      # un seul test
flutter run -d linux --dart-define=NOTIUM_CHANNEL=dev # Notium dev, séparé de la vraie application
```

Avant de pousser, **tout** doit passer :

```sh
dart format --output=none --set-exit-if-changed lib test tool integration_test
flutter analyze
flutter test
```

`test/core/git_ssh_test.dart` démarre un vrai serveur SSH : sans `openssh-server`, ses 12 tests échouent. Installer le paquet plutôt qu'ignorer ces échecs.

## Où se trouve quoi

| Besoin | Fichier |
|---|---|
| Démarrage et assemblage | `lib/main.dart`, `lib/app/notium_app.dart` |
| Lien entre écrans, notes, Git et index | `lib/app/notes_controller.dart` |
| Lecture et écriture des notes, corbeille, dossiers | `lib/core/notes/note_store.dart` |
| Git et synchronisation | `lib/core/git/git_engine.dart` (interface), `git2dart_engine.dart` |
| Recherche | `lib/core/index/` |
| Images : chemins, compression à l'ajout | `lib/core/notes/note_images.dart`, `image_compression.dart` |
| Notes vocales : format partagé avec Notium BG | `lib/core/notes/note_voices.dart`, `lib/app/voice_device.dart` |
| Rendu Markdown pendant la saisie | `lib/core/notes/live_markdown.dart`, `lib/ui/widgets/live_markdown_controller.dart` |
| Écrans | `lib/ui/screens/` |
| Couleurs et thème | `lib/app/theme.dart` |
| Textes français et anglais | `lib/l10n/app_fr.arb`, `app_en.arb` |
| Doubles de test (faux contrôleur, faux Git) | `test/fakes.dart`, `test/ui/helpers.dart` |

## Tests

- **Chaque bug signalé reçoit un test de non-régression** (unitaire ou de widget), qui échoue avant la correction et passe après. Son nom mentionne le bug et sa date : `testWidgets('bug du 18/12/2026 : la sélection n\'a que deux actions', …)`.
- Chaque critère d'acceptation de la spécification (`CA-…`) est couvert par un test qui le cite.
- Ne jamais supprimer, ignorer ni affaiblir un test pour faire passer la suite.

## Références à la spécification

Les identifiants du code (`S03`, `B-04`, `CA-S03-1`, `D-39`, `§8.3`…) renvoient à la spécification des écrans, qui **n'est pas dans ce dépôt**. Version à jour au 21/12/2026 : v0.13, détenue par Bertrand. Ne pas deviner le sens d'une référence : lire le test qui la cite (`git grep 'CA-S03-1'`), puis demander à Bertrand.

## Traductions

Tout texte d'interface va dans `app_fr.arb` (avec sa description) **et** dans `app_en.arb`, puis `flutter gen-l10n`. Ne pas modifier les fichiers `app_localizations*.dart` à la main.

## Dépendances

Les limiter au strict nécessaire. Pour une nouvelle dépendance directe :

1. **S'arrêter et prévenir Bertrand**, avec le lien du dépôt source : il doit créer le fork sous l'organisation `notium`. Attendre le nom qu'il donne ; ne jamais le deviner, un fork peut porter un autre nom que sa source.
2. Écrire la version dans `dependencies`, et le fork avec son commit dans `dependency_overrides` (vérifié par `test/repo/forks_test.dart`).
3. Lancer `flutter pub get`, puis `dart run tool/generate_sbom.dart` (vérifié par `test/repo/sbom_test.dart`). Une licence non reconnue doit être revue avant l'ajout.

## Git et livraison

- Travailler sur une branche, puis ouvrir une pull request vers `main`. Ne pas pousser sur `main`. Bertrand fusionne, ou donne son accord pour le faire.
- Une version change le numéro dans `pubspec.yaml` (avec le numéro de construction après `+`), `lib/app/app_version.dart` et le README.
- Les versions sont publiées par Bertrand. L'APK publié est signé avec une clé qui n'existe que sur son poste ; sans elle, `flutter build apk` signe avec la clé de debug, et cet APK ne doit pas être publié.

## Pièges connus

- Ce dépôt de code utilise des empreintes Git **SHA-256** ; garder le clone direct de la CI. Le dépôt des **notes**, lui, doit rester en SHA-1, car `git2dart` ne synchronise pas le format SHA-256.
- Le format `{{Voice}}` et `.transcript.json` est partagé avec Notium BG (`internal/voicenotes`). Un changement ici en demande un là-bas.
- Les images de `logos/` viennent de Bertrand : ne pas les retoucher sans sa demande. Après un remplacement, lancer `tool/update_icons.sh`.
