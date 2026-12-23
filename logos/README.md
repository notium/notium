# Logos de Notium

Toutes les images de logo et d'icône utilisées par l'application et par les paquets de chaque plateforme (spec §5.3, D-38).

**Tous droits réservés** : ces images ne sont pas couvertes par la licence CeCILL v2.1 du logiciel. Voir « Licence » dans le `README.md` du dépôt.

Pour remplacer un fichier : **même nom, mêmes dimensions, même format**, puis mettre à jour la colonne « Statut ».

Origine : `source/logo-master-vector.svg`, fourni par Bertrand le 18/12/2026 (vague, trait `#530070`). Toutes les autres images en sont dérivées par un script, sans retouche manuelle du tracé :
- **logos larges** : tracé et épaisseur de trait d'origine, seule la couleur change (blanc ou noir) ;
- **icônes** : vague **blanche**, trait épaissi à 7 % de la largeur du motif (contre 1,9 % dans l'original) pour rester lisible aux petites tailles ; fond `#303030` (couleur de l'application) quand un fond est nécessaire.

| Fichier | Rôle | Format | Statut |
|---|---|---|---|
| `source/logo-master-vector.svg` | Logo maître vectoriel (original) | SVG | définitif |
| `source/logo-wide-white-on-transparent_1024x348.png` | Logo large, blanc sur transparent (application) | PNG 1024 × 348 | définitif |
| `source/logo-wide-black-on-transparent_1024x348.png` | Logo large, noir sur transparent | PNG 1024 × 348 | définitif |
| `android/android-adaptive-foreground_432x432.png` | Icône adaptative, premier plan ; motif dans le cercle central de 264 px | PNG transparent 432 × 432 | définitif |
| `android/android-adaptive-background_432x432.png` | Icône adaptative, arrière-plan uni `#303030` | PNG 432 × 432 | définitif |
| `android/android-adaptive-monochrome_432x432.png` | Icône monochrome (icônes thématiques) ; motif dans le cercle de 264 px | PNG transparent 432 × 432 | définitif |
| `android/android-google-play-store_512x512.png` | Icône Google Play, fond `#303030` plein | PNG 512 × 512 | définitif |
| `android/android-splash-screen-icon_1152x1152.png` | Icône de l'écran de démarrage ; motif dans le cercle de 768 px | PNG transparent 1152 × 1152 | définitif |
| `linux/linux-app-icon_<taille>x<taille>.png` | Icône d'application (16, 24, 32, 48, 64, 128, 256, 512) : tuile arrondie `#303030`, vague blanche | PNG carrés | définitif |
| `linux/linux-app-icon_scalable.svg` | Icône d'application vectorielle | SVG carré | définitif |
| `linux-dev/linux-app-icon_<taille>x<taille>.png`, `linux-dev/linux-app-icon_scalable.svg` | Icônes de Notium dev sur PC : celles de `linux/`, fond `#D9A33A` et vague `#303030` (`tool/make_dev_icons.py`) | PNG carrés, SVG | définitif |
| `android-dev/android-adaptive-foreground_432x432.png` | Premier plan de l'icône adaptative de Notium dev : celui d'`android/`, vague `#303030` (`tool/make_dev_icons.py`) ; fond `#D9A33A` dans `colors.xml` | PNG transparent 432 × 432 | définitif |
| `windows/windows-app-icon_multi-size.ico` | Icône d'application ; tailles 16, 24, 32, 48, 64, 128, 256 | ICO | définitif |
