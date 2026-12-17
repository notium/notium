# Polices de Notium

Ce répertoire contient **toutes** les polices embarquées dans l'application.
Les fichiers sont nommés par **rôle** (et non par nom de police) : pour changer de police, il suffit de remplacer le fichier, sans toucher à la configuration.

## Fichiers

| Fichier | Rôle | Contenu actuel | Cible | Statut |
|---|---|---|---|---|
| `text/app-text-regular.ttf` | Texte de l'application, droit | IBM Plex Sans **ExtraLight** v3.1 (graisse 200) | IBM Plex Sans **Light** (graisse 300) | **placeholder** |
| `text/app-text-italic.ttf` | Texte de l'application, italique | IBM Plex Sans **ExtraLight Italic** v3.1 | IBM Plex Sans Light Italic | **placeholder** |
| `code/app-code-regular.ttf` | Texte à chasse fixe (code), droit | IBM Plex Mono Light v2.000 | identique | définitif |
| `code/app-code-italic.ttf` | Texte à chasse fixe (code), italique | IBM Plex Mono Light Italic v2.000 | identique | définitif |
| `OFL.txt` | Licence des polices IBM Plex (SIL Open Font License 1.1) | — | — | définitif |

La police ExtraLight est celle utilisée par l'application existante.

## Comment remplacer un fichier
1. Prenez le vrai fichier de police au format **TrueType (`.ttf`)**.
2. Donnez-lui **exactement le nom** du fichier à remplacer et écrasez-le.
3. Passez le statut de la ligne à `définitif`, et mettez à jour la colonne « Contenu actuel ».
4. Si la police change de famille ou de licence : mettez à jour `SBOM.csv` et `licenses/` (nom, version, licence, droits d'auteur) et remplacez `OFL.txt` si besoin.

## Déclaration prévue dans la configuration du projet
```yaml
flutter:
  fonts:
    - family: AppText
      fonts:
        - asset: fonts/text/app-text-regular.ttf
        - asset: fonts/text/app-text-italic.ttf
          style: italic
    - family: AppCode
      fonts:
        - asset: fonts/code/app-code-regular.ttf
        - asset: fonts/code/app-code-italic.ttf
          style: italic
```
L'aspect (fin, épais) est celui du fichier lui-même ; aucune graisse n'est à régler dans le code.

## Licence
Les polices IBM Plex sont sous licence SIL Open Font License 1.1 (copyright IBM Corp. : 2018 pour IBM Plex Sans v3.1, 2017 pour IBM Plex Mono v2.000, d'après les métadonnées des fichiers). Le nom réservé « Plex » interdit de diffuser une version **modifiée** de ces polices sous ce nom ; les fichiers sont ici utilisés sans modification.
