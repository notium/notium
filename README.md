# Notium

Notium est une application de prise de notes simple, sans distraction et respectueuse de la vie privée. Les notes sont des fichiers Markdown (`.md`) gérés dans un dépôt Git local, synchronisable avec le service de votre choix.

Plateformes, par ordre de priorité : **Android**, puis **Linux** (Ubuntu 26.04 LTS), puis **Windows 11**. Langues : **français** et **anglais (US)**, selon la langue du système ; anglais si elle n'est ni l'une ni l'autre. Thème : **sombre uniquement**.

> État : versions publiées pour Android, Linux et Windows ([releases](https://github.com/notium/notium/releases)). La synchronisation par SSH est vérifiée sur ces trois plateformes. Le dépôt des notes doit être au format SHA-1 : `git2dart` ne synchronise pas encore le format SHA-256.
>
> Pour développer, avec ou sans assistant IA : lire [`AGENTS.md`](AGENTS.md).

## Windows et éditions « N »

Le zip Windows contient tout ce qu'il faut pour lancer Notium : il suffit de le décompresser et d'ouvrir `notium.exe`.

Les éditions « N » de Windows (par exemple Windows 11 Professionnel N) sont livrées sans les fonctions multimédias de Microsoft (Media Foundation), dont l'enregistrement vocal a besoin. Sur ces éditions, Notium fonctionne, mais **le bouton du micro n'apparaît pas**. L'écoute des enregistrements existants n'en dépend pas.

Pour enregistrer des messages vocaux, installer le « Media Feature Pack » de Microsoft (nom affiché en anglais, même sur un Windows en français) : Paramètres > Système > Fonctionnalités facultatives > Afficher les fonctionnalités ([page de Microsoft](https://support.microsoft.com/fr-FR/Windows/Experience/Platform-variants/media-feature-pack-list-for-windows-n-editions)). Relancer ensuite Notium.

L'édition de Windows est indiquée dans Paramètres > Système > Informations système.

## Prérequis

- Flutter **3.50.3** (canal stable), Dart 3.14
- Android : Android Studio et le SDK Android
- Linux : `clang`, `cmake`, `ninja-build`, `pkg-config`, `libgtk-3-dev`, `libsecret-1-dev` ; `git` et `openssh-server` pour les tests
- Windows : Visual Studio 2022 avec la charge de travail « Développement Desktop en C++ »

## Commandes

```sh
flutter pub get          # dépendances (pubspec.lock est versionné)
flutter test             # tous les tests, à lancer avant chaque construction
flutter analyze          # analyse statique
tool/run_prototype_test.sh   # scénario complet dans la vraie application (Linux)
flutter run -d linux     # lancer sur Linux (ou -d windows, ou un appareil Android)

# Construction avec la version affichée dans les réglages
# APK publié, arm64 seulement : voir « APK publié » plus bas
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  -P force-version-code-ignoring-abi=true \
  --dart-define=NOTIUM_VERSION=2.2.2
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk notium-2.2.2.apk
flutter build linux --dart-define=NOTIUM_VERSION=2.2.2
build/linux/x64/release/bundle/install-desktop-entry.sh  # menu et logo dans le dock (Linux)
flutter build windows --dart-define=NOTIUM_VERSION=2.2.2
```

### Notium dev

Ajouter `--dart-define=NOTIUM_CHANNEL=dev` construit « Notium dev » :
identifiant Android `org.notium.notium.dev`, logo à vague `#303030` sur fond `#D9A33A` (Android,
et sous Linux icônes de `logos/linux-dev/`, générés par
`tool/make_dev_icons.py`) et nom « Notium dev » dans l'application. Elle
s'installe à côté de Notium, avec ses propres données (notes, réglages,
synchronisation, clé SSH), sur Android comme sous Linux (identifiant
`org.notium.notium.dev`, dossier `~/.local/share/org.notium.notium.dev`,
entrée de menu « Notium dev » posée par `install-desktop-entry.sh`) et sous
Windows (dossier `%APPDATA%\Notium\Notium dev`, avec l'icône de Notium). L'APK
se construit comme l'APK publié, pour arm64 seulement (voir « APK publié »),
et son chemin est le même :

```sh
flutter build apk --release --split-per-abi --target-platform android-arm64 \
  -P force-version-code-ignoring-abi=true \
  --dart-define=NOTIUM_CHANNEL=dev --dart-define=NOTIUM_VERSION=2.2.2-dev
cp build/app/outputs/flutter-apk/app-arm64-v8a-release.apk notium-dev-2.2.2.apk
```

## Éditeur de note : rendu en direct

Le Markdown d'une note est rendu pendant la saisie, façon Typora : titres,
gras, italique, barré, code, liens, listes, cases de tâche, citations,
filets, images et enregistrements vocaux s'affichent mis en forme. Sur la
ligne du curseur (ou de la sélection), les marques (`**`, `# `,
`![…](…)`…) réapparaissent, estompées, pour être modifiées. Il n'y a plus de
mode lecture séparé ni de raccourci Ctrl+Tab. Le fichier enregistré reste le
Markdown saisi, caractère pour caractère : le champ garde le texte source,
seul son affichage change (`lib/core/notes/live_markdown.dart` pour
l'analyse, `lib/ui/widgets/live_markdown_controller.dart` pour l'affichage).
Dans une liste à puces ou numérotée, Tab indente l'élément (Maj+Tab le
désindente) et un retour à la ligne ouvre l'élément suivant (« 1. » pour une
liste numérotée : les numéros sont calculés à l'affichage) ; un second
retour à la ligne, sur l'élément vide, termine la liste. Un tap sur une image
ou un lecteur d'enregistrement place le curseur en fin de sa ligne. Les
écrans de liste de tâches (S04) ne sont pas concernés.

## Partage d'une note

Menu ⋮ › Partager, dans l'éditeur ou une liste de tâches : la note devient un
PDF A4 en texte (sélectionnable, polices de l'application embarquées), écrit
par `lib/core/pdf/note_pdf.dart` avec le paquet `pdf`. Les images de la note
y sont, et chaque enregistrement vocal y est joint (trombone à sa place dans
la note, à ouvrir depuis un lecteur PDF qui gère les pièces jointes).

- **Android** : le PDF part au partage natif (FileProvider déclaré dans le
  manifeste, canal `org.notium.notium/share` dans `MainActivity.kt`).
- **PC** : le PDF est enregistré dans `~/notium` (`%USERPROFILE%\notium` sous
  Windows), sans écraser un export précédent. Un message de l'application
  propose d'ouvrir le dossier ; sous Linux, une notification du bureau
  (`notify-send`) le propose aussi.

## APK publié

L'APK publié, `notium-<version>.apk`, ne contient que les bibliothèques
arm64 : environ 32,5 Mo au lieu de 93 (taille calculée à partir de l'APK 1.5.1).
Il ne s'installe pas sur un téléphone 32 bits ni sur un appareil x86. Les
options de la commande de construction vont ensemble :

- `--split-per-abi --target-platform android-arm64` : arm64 seulement. Sans
  `--split-per-abi`, les bibliothèques des dépendances pour les autres
  processeurs restent dans l'APK.
- `-P force-version-code-ignoring-abi=true` : garde le numéro interne de
  `pubspec.yaml`. Sans cette option, Flutter y ajoute 2000, et Android
  refuserait ensuite une mise à jour dont le numéro est plus petit.

Ne pas ajouter `--split-debug-info` : l'APK garde ses données de débogage
(environ 1,5 Mo), pour que les traces d'erreur restent lisibles sans fichier à
part.

## Signature Android

Les versions publiées sont signées avec la clé de release, décrite dans
`android/key.properties` (ignoré par git, comme les fichiers `.jks`) :

```properties
storeFile=/chemin/vers/notium-release.jks
storePassword=…
keyAlias=notium
keyPassword=…
```

Sans ce fichier (CI, développement), `flutter build apk` signe avec la clé
de debug. Gardez une copie de la clé et de ses mots de passe hors de la
machine : sans elles, une version installée ne peut plus être mise à jour.

## Organisation du dépôt

| Chemin | Contenu |
|---|---|
| `lib/app/` | Racine de l'application : thème, langues, routes, réglages |
| `lib/ui/` | Écrans et composants d'interface |
| `lib/core/` | Logique métier (notes, tags, Git…) derrière des interfaces, sans dépendance à l'interface |
| `lib/l10n/` | Traductions (`app_fr.arb` modèle, `app_en.arb`) ; le code Dart est généré par `flutter gen-l10n` |
| `fonts/` | Polices, nommées par rôle (voir `fonts/README.md`) |
| `licenses/` | Texte de chaque licence tierce, suivi des droits d'auteur des dépendances concernées |
| `SBOM.csv` | Liste des dépendances embarquées : nom, version, licence (SPDX) |
| `tool/` | Outils de développement (SBOM, synchronisation des forks) |
| `test/` | Tests unitaires et de widgets ; chaque critère d'acceptation de la spécification a son test |

Les identifiants entre parenthèses dans le code et les tests (`S03`, `B-04`, `CA-S03-1`, `D-21`…) renvoient à la spécification des écrans.

## Traductions

Toute chaîne d'interface est dans `lib/l10n/`. Pour ajouter un texte : ajoutez la clé dans `app_fr.arb` (avec sa description) **et** dans `app_en.arb`, puis lancez `flutter gen-l10n`. Un test vérifie que les deux fichiers ont les mêmes clés.

## Dépendances, SBOM et licences

Les dépendances sont limitées à la liste validée de la spécification (Annexe C.4). Chaque dépendance directe est prise dans son fork sous l'organisation `notium`, figé sur un commit : la version publiée est écrite dans `dependencies`, la source (dépôt et commit) dans `dependency_overrides`, qui s'impose aussi aux paquets du SDK Flutter. Le test `test/repo/forks_test.dart` le vérifie ; pour monter de version, voir « Synchroniser les forks ». Dans `SBOM.csv`, la version d'un paquet pris dans un fork s'écrit `version@commit`.

Après tout ajout ou mise à jour de dépendance :

```sh
flutter pub get
dart run tool/generate_sbom.dart
```

Le script met à jour `SBOM.csv` et les sections de droits d'auteur de `licenses/`. Il s'arrête si une licence n'est pas reconnue : elle doit alors être revue à la main avant l'ajout. Le test `test/repo/sbom_test.dart` échoue si le SBOM ou les licences ne correspondent plus aux dépendances résolues. Les ressources qui ne sont pas des paquets Dart (polices) sont déclarées dans `tool/sbom/extra_resources.csv`.

### Synchroniser les forks

Une fois par semaine, les forks sont mis à jour depuis leur source. **Règle : n'utiliser qu'une version stable publiée depuis au moins 10 jours**, pour laisser le temps de repérer une version publiée par un acteur malveillant.

```sh
dart run tool/sync_forks.dart            # rapport seul, ne change rien
dart run tool/sync_forks.dart --apply    # avance les forks et pubspec.yaml
```

- L'âge d'une version est celui de sa publication sur pub.dev : les dates de Git peuvent être falsifiées.
- Le commit retenu est celui dont le contenu est identique à l'archive publiée sur pub.dev (exemples, tests et documents mis à part). Un tag déplacé après coup est donc sans effet.
- Le fork avance jusqu'à ce commit, pas plus loin, et n'est jamais réécrit. Ne pas utiliser le bouton « Sync fork » de GitHub, qui prend aussi le code non publié.
- Une anomalie (contenu introuvable, historique de la source réécrit, version retirée) laisse la dépendance en l'état et demande un avis humain.

`--apply` demande le droit d'écriture sur les forks. Ensuite :

```sh
flutter pub get
dart run tool/check_dependency_age.dart
dart run tool/generate_sbom.dart
```

`check_dependency_age.dart` applique la règle à toutes les dépendances changées, transitives comprises ; la CI le lance sur chaque pull request. S'il refuse une dépendance transitive, écrire une version plus ancienne dans `dependency_overrides`, lancer `flutter pub get`, retirer cette ligne et relancer `flutter pub get` : `pubspec.lock` garde la version choisie. Si ce n'est pas possible, reporter la mise à jour d'une semaine.

La source de chaque fork est écrite dans `tool/forks/sources.yaml`, à compléter à chaque nouveau fork.

## Polices et logos

Les polices de `fonts/` sont IBM Plex Sans ExtraLight pour le texte et IBM Plex Mono Light pour le code. Pour en remplacer une, suivez `fonts/README.md`. Un test affiche un avertissement tant qu'une police est provisoire, sans jamais faire échouer la construction.

Les logos et icônes sont dans `logos/` (voir `logos/README.md`). Après un remplacement, lancer `tool/update_icons.sh`, et `tool/make_dev_icons.py` pour les icônes de Notium dev.

## Licence

Copyright © 2026 les auteurs de Notium.

Notium est un logiciel libre distribué sous la licence **CeCILL v2.1** (texte dans [`LICENSE`](LICENSE), version anglaise ; les versions française et anglaise font également foi, voir https://cecill.info). Les composants tiers conservent leur propre licence : voir `SBOM.csv` et `licenses/`.

**Le nom « Notium » et le logo (la vague, sous toutes ses formes et couleurs) ne sont pas couverts par cette licence : tous droits réservés.** Ils peuvent servir à désigner Notium, par exemple dans un article, et être redistribués avec une copie non modifiée du logiciel. Une version modifiée doit porter un autre nom et un autre logo.

*The name “Notium” and the logo (the wave, in all its forms and colors) are not covered by the CeCILL license: all rights reserved. They may be used to refer to Notium and redistributed with unmodified copies of the software. Modified versions must use another name and another logo.*
