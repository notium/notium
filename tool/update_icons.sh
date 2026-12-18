#!/usr/bin/env bash
# Recopie les icônes de logos/ dans les ressources Android et Windows (§5.3, CA-5.3-2).
# À relancer après tout remplacement d'un fichier de logos/.
# Les icônes Android « anciennes » (Android 7 et moins, hors icône adaptative)
# sont réduites depuis logos/linux/linux-app-icon_512x512.png avec ImageMagick.
# Linux lit directement logos/linux/ (voir linux/CMakeLists.txt).
set -euo pipefail
cd "$(dirname "$0")/.."
res=android/app/src/main/res
cp logos/android/android-adaptive-foreground_432x432.png "$res/drawable-xxxhdpi/ic_launcher_foreground.png"
cp logos/android/android-adaptive-background_432x432.png "$res/drawable-xxxhdpi/ic_launcher_background.png"
cp logos/android/android-adaptive-monochrome_432x432.png "$res/drawable-xxxhdpi/ic_launcher_monochrome.png"
cp logos/android/android-splash-screen-icon_1152x1152.png "$res/drawable-xxxhdpi/splash_icon.png"
for pair in mdpi:48 hdpi:72 xhdpi:96 xxhdpi:144 xxxhdpi:192; do
  density=${pair%%:*}
  size=${pair##*:}
  convert logos/linux/linux-app-icon_512x512.png -filter Lanczos -resize "${size}x${size}" \
    -strip "PNG32:$res/mipmap-$density/ic_launcher.png"
done
cp logos/windows/windows-app-icon_multi-size.ico windows/runner/resources/app_icon.ico
echo "Icônes mises à jour depuis logos/."
