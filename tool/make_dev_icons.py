"""Icônes de Notium dev pour le PC (demandes de Bertrand du 19 et du 21/12/2026).

Reprend logos/linux/ en remplaçant le fond #303030 de la tuile par #D9A33A ;
la vague blanche et l'anticrénelage sont gardés tels quels (chaque gris
entre #303030 et le blanc devient le mélange correspondant entre #D9A33A et
le blanc). Sortie : logos/linux-dev/, mêmes noms et dimensions.

    python3 tool/make_dev_icons.py
"""
import pathlib

from PIL import Image

SRC = pathlib.Path('logos/linux')
DST = pathlib.Path('logos/linux-dev')
OLD = 0x30
NEW = (0xD9, 0xA3, 0x3A)


def recolor(pixel):
    r, g, b, a = pixel
    t = max(0.0, min(1.0, (r - OLD) / (255 - OLD)))
    return tuple(round(n * (1 - t) + 255 * t) for n in NEW) + (a,)


DST.mkdir(exist_ok=True)
for png in sorted(SRC.glob('*.png')):
    im = Image.open(png).convert('RGBA')
    im.putdata([recolor(p) for p in im.getdata()])
    im.save(DST / png.name, optimize=True)
svg = (SRC / 'linux-app-icon_scalable.svg').read_text()
assert 'fill="#303030"' in svg
(DST / 'linux-app-icon_scalable.svg').write_text(
    svg.replace('fill="#303030"', 'fill="#D9A33A"', 1))
