"""Logos de Notium dev (demandes de Bertrand du 19 et du 21/12/2026).

Même dessin que Notium, couleurs inversées : fond #D9A33A (la couleur
d'accent) et vague #303030 (le fond de l'application), à la place du fond
#303030 et de la vague blanche.

- PC : reprend logos/linux/ ; chaque gris entre #303030 (fond) et le blanc
  (vague) devient le mélange correspondant entre #D9A33A et #303030, ce qui
  garde l'anticrénelage. Sortie : logos/linux-dev/, mêmes noms et dimensions.
- Android : premier plan de l'icône adaptative, vague blanche sur
  transparent, repeint en #303030 avec la même transparence. Sortie :
  logos/android-dev/ et sa copie dans les ressources Android
  (ic_launcher_dev_foreground.png) ; le fond vient de colors.xml.

    python3 tool/make_dev_icons.py
"""
import pathlib
import shutil

from PIL import Image

BACKGROUND = (0xD9, 0xA3, 0x3A)
WAVE = (0x30, 0x30, 0x30)
OLD_BACKGROUND = 0x30


def recolor_tile(pixel):
    r, g, b, a = pixel
    t = max(0.0, min(1.0, (r - OLD_BACKGROUND) / (255 - OLD_BACKGROUND)))
    return tuple(
        round(bg * (1 - t) + w * t) for bg, w in zip(BACKGROUND, WAVE)
    ) + (a,)


def recolor_wave(pixel):
    return WAVE + (pixel[3],)


def recolor_png(src, dst, recolor):
    im = Image.open(src).convert('RGBA')
    im.putdata([recolor(p) for p in im.getdata()])
    im.save(dst, optimize=True)


# PC.
src = pathlib.Path('logos/linux')
dst = pathlib.Path('logos/linux-dev')
dst.mkdir(exist_ok=True)
for png in sorted(src.glob('*.png')):
    recolor_png(png, dst / png.name, recolor_tile)
svg = (src / 'linux-app-icon_scalable.svg').read_text()
assert svg.count('fill="#303030"') == 1 and svg.count('stroke="#ffffff"') == 1
(dst / 'linux-app-icon_scalable.svg').write_text(
    svg.replace('fill="#303030"', 'fill="#D9A33A"')
    .replace('stroke="#ffffff"', 'stroke="#303030"'))

# Android.
android = pathlib.Path('logos/android-dev')
android.mkdir(exist_ok=True)
foreground = android / 'android-adaptive-foreground_432x432.png'
recolor_png('logos/android/android-adaptive-foreground_432x432.png',
            foreground, recolor_wave)
shutil.copyfile(
    foreground,
    'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_dev_foreground.png')
