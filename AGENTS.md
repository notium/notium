# AGENTS.md — Notium

Consignes pour tout agent de développement (Qwen Code, Claude Code ou autre) qui travaille dans ce dépôt. À lire en entier avant la première modification.

Notium est une application de prise de notes en Markdown, en **Flutter**, pour **Android**, puis **Linux**, puis **Windows 11**. Les notes sont des fichiers `.md` dans un dépôt Git local, synchronisable par SSH. Interface en français et en anglais, selon la langue du système (anglais si elle n'est ni l'une ni l'autre), thème sombre uniquement. Licence CeCILL v2.1.

Bertrand est le propriétaire et le product manager : il décide du comportement, l'agent s'occupe de la technique. **Lui répondre en français, simplement, le résultat d'abord.**

## 1. Règles à toujours respecter

- **Ne jamais perdre une note.** Écriture atomique, commit avant toute suppression, aucune version détruite en cas de conflit ou d'erreur.
- **Vie privée.** Le journal (`lib/core/log/app_log.dart`) ne contient jamais de contenu ni de nom de note, et reste local. Aucun service de rapport d'erreurs.
- **Couches séparées.** `lib/core/` ne dépend jamais de `lib/ui/`. Chaque choix technique (Git, index, coffre…) reste derrière une interface de `lib/core/`.
- **Un seul comportement sur toutes les plateformes**, thème sombre uniquement, et vocabulaire Git masqué hors des écrans de synchronisation.
- **Le nom d'un fichier de note ne change pas** quand on modifie la note. Le Markdown enregistré est celui qui a été saisi.
- **Ne pas utiliser les vraies notes** pour un essai. `tool/run_prototype_test.sh` utilise un dossier et un trousseau temporaires.
- **Tests obligatoires** pour chaque bug signalé et chaque critère d'acceptation : voir la partie « Tests ».
- **Chaînes d'interface** : jamais de texte en dur dans un écran. Voir la recette 5.2.
- **Dépendances** : ne rien ajouter sans l'accord de Bertrand. Chaque dépendance directe vient d'un fork sous l'organisation `notium`, figé sur un commit. Seul Bertrand crée les forks : lui donner le lien du dépôt source et attendre le nom exact du fork.
- **Règle des 10 jours** : n'utiliser qu'une version stable publiée depuis au moins 10 jours, pour toute dépendance ajoutée ou mise à jour, transitives comprises. Elle protège d'une version publiée par un acteur malveillant après la compromission d'une dépendance. `dart run tool/check_dependency_age.dart` le vérifie (lancé par la CI). Règle demandée par Bertrand le 22/12/2026, sans exception sauf accord de sa part.
- **Forks** : ils se synchronisent avec `dart run tool/sync_forks.dart` (voir `README.md`), jamais avec le bouton « Sync fork » de GitHub, qui prend aussi le code non publié.
- **SBOM à jour.** Tout ajout, mise à jour ou retrait d'une dépendance, transitives comprises, passe par `dart run tool/generate_sbom.dart`, qui réécrit `SBOM.csv` et les droits d'auteur de `licenses/`. Committer ces fichiers avec `pubspec.lock`, sans les modifier à la main. Une police ou une autre ressource tierce qui n'est pas un paquet s'ajoute d'abord dans `tool/sbom/extra_resources.csv`, et ses droits d'auteur dans `licenses/` s'écrivent à la main. Si le script s'arrête sur une licence non reconnue, demander à Bertrand. `test/repo/sbom_test.dart` vérifie l'ensemble.
- **APK publié** : toujours nommé `notium-<version>.apk` (exemple : `notium-1.5.0.apk`), et construit pour arm64 seulement avec la commande de la recette 5.4 (décision de Bertrand du 22/12/2026). Ne retirer aucune de ses options et ne pas ajouter `--split-debug-info` : voir « APK publié » dans `README.md`. L'APK de Notium dev se construit avec les mêmes options.
- **Avant de pousser** : format, analyse et tests (section 2), tous verts.
- **Travailler sur une branche**, ouvrir une pull request, attendre la CI. Ne fusionner dans `main` et ne publier une version que si Bertrand le demande.
- **Ne jamais** afficher, copier ou committer `android/key.properties`, un fichier `.jks` ou une clé SSH.
- **Ne jamais** sauter, désactiver ou affaiblir un test pour le faire passer.
- **`git add` fichier par fichier**, jamais `git add -A` ni `git add .` : des fichiers locaux ne sont ni suivis ni ignorés (`android/build/`, par exemple) et ce dépôt est public.
- En cas de doute sur le comportement attendu, poser la question à Bertrand, avec des options et une recommandation, au lieu de deviner.
- **Dire ce qui n'a pas été vérifié.** Ne jamais écrire qu'un test passe sans l'avoir lancé.
- **Pas de code copié** d'un autre projet sans l'accord de Bertrand : sa licence doit être compatible avec la CeCILL v2.1.
- Commits, pull requests et documentation en français.
- **Guide du mainteneur à jour** : `../notium-docs/notium-docs/howto-notium.md` (dépôt privé, voir la section 7). Toute modification qui change ce qu'il décrit (libellés, logos, polices, thème, workflows, commandes, publication, secrets, dépendances…) le met à jour en même temps, par une pull request dans `notium-docs`. Sans accès à ce dépôt, dire à Bertrand ce qui est à changer. Règle demandée par Bertrand le 29/12/2026.

## Tests

- **Chaque bug signalé reçoit un test de non-régression** (unitaire ou de widget), qui échoue avant la correction et passe après. Son nom mentionne le bug et sa date : `testWidgets('bug du 18/12/2026 : la sélection n\'a que deux actions', …)`.
- Chaque critère d'acceptation de la spécification (`CA-…`) est couvert par un test qui le cite.

## 2. Commandes

Flutter **3.50.3** (Dart 3.14), canal stable. Pour les tests sous Linux : `git` et `openssh-server`.

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test tool integration_test
flutter analyze        # attendu : No issues found!
flutter test           # attendu : All tests passed!
```

Pendant le travail, ne lancer que les tests utiles :

```sh
flutter test test/ui/editor_test.dart
flutter test test/ui/editor_test.dart --plain-name 'CA-S03-1'
```

Lancer l'application **sans toucher aux vraies notes** : toujours la variante « Notium dev », qui a ses propres données.

```sh
flutter run -d linux --dart-define=NOTIUM_CHANNEL=dev
```

## 3. Où se trouve quoi

| Je veux changer… | Code | Tests |
|---|---|---|
| Éditeur de note (S03) | `lib/ui/screens/editor_screen.dart`, `editor_bars_controller.dart` | `test/ui/editor_test.dart` |
| Clavier à l'ouverture après un démarrage à froid (Android), double tap sur un texte | `lib/app/window_focus.dart` et `MainActivity.kt`, `lib/ui/widgets/text_double_tap.dart` | `test/ui/editor_test.dart` |
| Rendu Markdown pendant la saisie | `lib/core/notes/live_markdown.dart` (analyse), `lib/ui/widgets/live_markdown_controller.dart` (affichage) | `test/core/live_markdown_test.dart`, `test/ui/live_markdown_editor_test.dart` |
| Listes à puces et numérotées | `lib/core/notes/list_editing.dart` | `test/core/list_editing_test.dart` |
| Liste de tâches (S04) | `lib/ui/screens/checklist_editor_screen.dart`, `lib/core/notes/checklist.dart` | `test/ui/checklist_editor_test.dart`, `test/core/checklist_test.dart` |
| Liste des notes, recherche (S05, S06, S17) | `lib/ui/screens/notes_list_screen.dart`, `lib/core/notes/note_preview.dart`, `lib/core/index/` | `test/ui/notes_flow_test.dart`, `notes_selection_test.dart`, `search_test.dart`, `test/core/search_index_test.dart` |
| Recherche dans la barre du haut (notes, dossiers, tags) : champ, raccourcis, bouton retour | `lib/ui/widgets/list_search.dart`, `lib/core/notes/names.dart` | `test/ui/list_search_test.dart`, `test/core/names_test.dart` |
| Dossiers, tags, corbeille (S07, S09, S16) | `lib/ui/screens/{folders,tags,trash}_screen.dart`, `lib/core/notes/{tags,trash_purge}.dart` | `test/ui/folders_screen_test.dart`, `trash_actions_test.dart`, `test/core/trash_purge_test.dart` |
| Menu latéral (S10), réglages (S11) | `lib/ui/widgets/app_drawer.dart`, `lib/ui/screens/settings_screen.dart`, `lib/app/settings/` | `test/ui/navigation_test.dart`, `settings_test.dart` |
| Synchronisation (S12, S13) et conflits (S14) | `lib/app/notes_controller.dart`, `lib/core/git/`, `lib/core/ssh/`, `lib/ui/screens/{sync_settings,sync_setup,conflict}_screen.dart` | `test/core/git_ssh_test.dart`, `test/app/notes_controller_test.dart`, `test/ui/conflict_screen_test.dart` |
| Assistant de synchronisation (S13) : étapes, mise en place chez GitHub, choix de l'espace, accès perdu (D-57 à D-60, D-65, D-66) | `lib/ui/screens/sync_{setup,github,manual}_screen.dart`, `lib/ui/widgets/space_choice.dart`, `lib/app/github_setup.dart` (déroulement), `lib/core/github/` (dialogue avec GitHub), `lib/app/device_info.dart` | `test/ui/sync_assistant_test.dart`, `test/app/github_setup_test.dart`, `test/core/github_client_test.dart`, `test/app/device_info_test.dart` |
| Images et leur compression, suppression des images et vocaux inutilisés | `lib/core/notes/note_images.dart`, `image_compression.dart`, `note_files.dart` | `test/core/note_images_test.dart`, `note_files_test.dart`, `image_compression_test.dart` |
| Emplacement d'une image ou d'un vocal ajouté | `lib/core/notes/embed_insertion.dart` | `test/core/embed_insertion_test.dart` |
| Enregistrements vocaux | `lib/app/voice*.dart`, `lib/app/opus.dart`, `lib/core/audio/`, `lib/ui/widgets/voice_widgets.dart` | `test/ui/voice_test.dart`, `test/core/voice_linux_test.dart`, `test/app/voice_android_test.dart` |
| Partage en PDF | `lib/core/pdf/note_pdf.dart`, `lib/app/note_sharing.dart` | `test/core/note_pdf_test.dart`, `test/app/note_sharing_test.dart` |
| Annonce des nouvelles versions (§8.5) | `lib/core/updates/`, `lib/app/update_check.dart`, `lib/ui/widgets/app_drawer.dart` ; fichier lu : dépôt `notium-web` | `test/core/latest_version_test.dart`, `test/app/update_check_test.dart`, `test/ui/update_notice_test.dart` |
| Couleurs, thème | `lib/app/theme.dart` | `test/app/accent_color_test.dart`, `test/ui/button_text_test.dart` |
| Raccourcis clavier | `lib/ui/shortcuts.dart` | `test/ui/shortcuts_test.dart` |
| Dépendances, SBOM, licences | `pubspec.yaml`, `SBOM.csv`, `licenses/`, `tool/generate_sbom.dart`, `tool/sbom/`, `tool/forks/` | `test/repo/` |

Trois couches, dans ce sens seulement : `lib/ui/` (écrans) → `lib/app/` (contrôleur, réglages, services de l'appareil) → `lib/core/` (logique sans interface).

- `NotesController` (`lib/app/notes_controller.dart`) relie tout. Chaque opération : écrire le fichier, faire **un** commit local, recharger, synchroniser si un service distant est relié.
- Les écrans lisent l'état par `NotesScope.of(context)` et `SettingsScope.of(context)`. Pas de `provider`, `bloc` ni `riverpod`.
- Git, l'index, les clés SSH, la voix et le partage sont derrière des interfaces. Les doublures de test sont écrites à la main dans `test/fakes.dart` ; pas de bibliothèque de mocks.
- Tests d'écran : partir de `pumpScreen(...)` ou `pumpNotium(...)` et des libellés `fr` de `test/ui/helpers.dart`.

## 4. Invariants

- Les fichiers `.md` font foi. L'index SQLite est jetable et reste hors du dépôt des notes.
- Toute écriture de note passe par `NoteStore`, qui écrit de façon atomique, et chaque opération fait son commit local.
- Une action groupée = un seul commit, dont le message ne contient que des noms de fichiers.
- Aucune télémétrie ni envoi réseau de diagnostic.
- Formats de fichier à ne pas changer, car des notes existantes en dépendent :
  - notes : `AAAAMMJJ_HHMMSS_NNNNNN.md`, date et heure UTC, jamais renommées ;
  - images : `.notium_img/AAAA/MM/JJ/`, ligne `![Image]({{notium_img}}/AAAA/MM/JJ/<nom>)` ;
  - vocaux : `.notium_voice/AAAA/MM/JJ/`, ligne `{{Voice}}({{notium_voice}}/AAAA/MM/JJ/<nom>)` ;
  - corbeille : `.trash/<chemin d'origine>` ;
  - transcription : `<nom du vocal>.transcript.json`, à côté du vocal.
- Le format des vocaux et des transcriptions est partagé avec [Notium BG](https://github.com/notium/notium-bg), l'application compagnon qui transcrit les vocaux. Un changement ici en demande un là-bas.
- L'accès au compte GitHub, obtenu par l'assistant, reste en mémoire et est oublié dès que la clé est déposée (D-58). Notium ne contient aucun secret : seul le Client ID, public, est dans le code.
- La clé SSH privée reste dans le coffre du système ; seule la clé publique s'affiche.
- Pas de brouillon automatique (décision D-47) : ne pas le proposer ni l'ajouter.

## 5. Recettes

### 5.1 Corriger un bug

1. Reproduire le bug par un test nommé `bug du JJ/MM/AAAA : <symptôme>` dans le fichier de test de la section 3.
2. Lancer ce test et vérifier qu'il **échoue** pour la bonne raison.
3. Corriger la cause avec le plus petit changement possible.
4. Relancer ce test, puis tous les contrôles de la section 2.

### 5.2 Ajouter ou changer un texte d'interface

1. Modifier `lib/l10n/app_fr.arb` (avec sa `description`) **et** `lib/l10n/app_en.arb`.
2. Lancer `flutter gen-l10n`. Ne pas modifier `app_localizations*.dart` à la main, mais les committer.
3. Dans l'écran : `AppLocalizations.of(context).maCle`.

### 5.3 Ajouter ou mettre à jour une dépendance

Nouvelle dépendance :

1. Obtenir l'accord de Bertrand et le nom de son fork.
2. Dans `pubspec.yaml` : version exacte dans `dependencies`, dépôt et commit dans `dependency_overrides`. Ajouter la source du fork dans `tool/forks/sources.yaml`.

Mise à jour : `dart run tool/sync_forks.dart` donne un rapport sans rien changer ; `--apply` avance les forks et `pubspec.yaml`. Voir « Synchroniser les forks » dans `README.md`.

Dans les deux cas, ensuite :

```sh
flutter pub get
dart run tool/check_dependency_age.dart
dart run tool/generate_sbom.dart
flutter test test/repo/sbom_test.dart test/repo/forks_test.dart test/repo/forks_sync_test.dart
```

### 5.4 Préparer une version

1. Changer la version à trois endroits : `pubspec.yaml` (`x.y.z+N`, avec `N` augmenté de 1), `lib/app/app_version.dart` (`x.y.z-dev`), exemples de `README.md`.
2. Pull request, CI verte, fusion quand Bertrand le demande.
3. Construire sur le PC de Bertrand, qui a la clé de signature :

```sh
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  -P force-version-code-ignoring-abi=true \
  --dart-define=NOTIUM_VERSION=x.y.z
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk build/notium-x.y.z.apk
flutter build linux --release --dart-define=NOTIUM_VERSION=x.y.z
```

4. Bertrand publie la release sur GitHub, avec l'APK et l'archive Linux. GitHub ajoute le zip Windows, puis écrit le numéro dans le site : les applications installées l'annoncent (`windows-release.yml`, §8.5). Une « pre-release » n'est pas annoncée.

## 6. Pièges connus

- **`material_ui`, pas `package:flutter/material.dart`.** Les écrans importent `package:material_ui/material_ui.dart`. Les deux bibliothèques ont des classes de même nom mais différentes : les mélanger casse les thèmes et les tests.
- **Syntaxe Dart récente.** `required this._store` (paramètre nommé privé, appelé `store:`), `[?valeur]` (élément ignoré s'il est nul) et `switch` en expression sont valides ici. Ne pas les « corriger ». `flutter analyze` fait foi.
- **Tests SSH « Incorrect credentials »** : la variable `USER` est vide, ce qui arrive dans un conteneur. Lancer `USER=$(id -un) flutter test`.
- **Tests de widget** : une vraie entrée-sortie asynchrone n'y aboutit pas. Utiliser `FakeNotesController`, des appels synchrones ou `tester.runAsync`.
- **Tests vocaux ignorés** (« libopus absente ») : normal sur une machine sans `libopus.so.0`, comme la CI.
- **Le dépôt du code est au format Git SHA-256** (empreintes de 64 caractères). `actions/checkout` ne sait pas le récupérer, d'où le clone direct dans `.github/workflows/ci.yml` : ne pas le remplacer. À l'inverse, le dépôt des **notes** doit être en SHA-1, car `git2dart` ne synchronise pas le SHA-256.
- **Identifiants dans les commentaires** (`S03`, `B-04`, `CA-S03-1`, `D-21`, `§8.3`) : ils renvoient à la spécification des écrans. Les conserver.

## 7. Spécification

La spécification (`notium-specifications-ecrans.md`), le brief et `PASSATION.md` ne sont pas dans ce dépôt public. Ils sont dans un dépôt privé, cloné à côté de celui-ci : `../notium-docs/notium-docs/`, chemin donné depuis la racine de ce dépôt. S'ils manquent, demander à Bertrand. Ne jamais les copier ici.

La spécification est longue : chercher la section utile au lieu de tout lire.

```sh
grep -n '^##' ../notium-docs/notium-docs/notium-specifications-ecrans.md          # sommaire
grep -n 'CA-S03-7\|D-47' ../notium-docs/notium-docs/notium-specifications-ecrans.md
```

En cas d'écart entre la spécification et le code, lire d'abord la liste des écarts connus dans `../notium-docs/notium-docs/PASSATION.md`. Si l'écart n'y est pas, demander à Bertrand. Une décision nouvelle s'ajoute à la spécification sous le numéro `D-` suivant.

## 8. Terminé quand

- [ ] les contrôles de la section 2 sont verts ;
- [ ] le bug ou le critère `CA-…` a son test ;
- [ ] les textes existent en français et en anglais ;
- [ ] `git diff` ne contient que les changements demandés ;
- [ ] le guide du mainteneur est à jour, si la modification le concerne ;
- [ ] le compte rendu à Bertrand dit ce qui change pour lui, ce qui a été vérifié et ce qui ne l'a pas été.

`CLAUDE.md` ne fait qu'importer ce fichier : une règle nouvelle s'écrit ici.
