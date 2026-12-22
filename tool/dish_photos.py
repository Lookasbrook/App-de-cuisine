#!/usr/bin/env python3
"""Download, crop and grade the dish photos listed in tool/dish_photos.json (Wikimedia Commons, free licences only).

Only the food: never a person, not even a hand (Guy's rule, 22 Dec 2026). Each entry was chosen by eye. `crop` is optional: [centre x, centre y, zoom], fractions of the picture;
`recrop` crops that result once more.
Writes assets/photos/<id>.jpg (4:3, 960 x 720) and assets/photos/credits.json, which the app shows.
Existing pictures are kept: pass ids to rebuild some of them. Then run tool/seed_dishes.py.
"""
import io
import json
import re
import sys
import time
import urllib.parse
import urllib.request
from pathlib import Path

from PIL import Image, ImageEnhance, ImageOps, ImageStat

ROOT = Path(__file__).resolve().parent.parent
PHOTOS = ROOT / 'assets/photos'
UA = {'User-Agent': 'RecipePhotoTool/1.0 (python-urllib)'}
SIZE = (960, 720)


def fetch(title):
    url = 'https://commons.wikimedia.org/w/index.php?' + urllib.parse.urlencode(
        {'title': 'Special:FilePath/' + title.removeprefix('File:'), 'width': 1280})
    for wait in (0, 15, 40):
        time.sleep(wait)
        try:
            return urllib.request.urlopen(urllib.request.Request(url, headers=UA), timeout=60).read()
        except Exception as error:  # noqa: BLE001
            last = error
    raise SystemExit(f'{title}: {last}')


def grade(im):
    """The same light on every plate: neutral exposure, a little warmth, a little more colour."""
    luma = ImageStat.Stat(im.convert('L')).mean[0]
    im = ImageEnhance.Brightness(im).enhance(max(0.88, min(1.3, 128 / max(luma, 1))))
    im = Image.blend(im, ImageOps.autocontrast(im, cutoff=0.5), 0.5)
    r, g, b = im.split()
    im = Image.merge('RGB', (r.point(lambda v: min(255, int(v * 1.03))), g, b.point(lambda v: int(v * 0.95))))
    im = ImageEnhance.Color(im).enhance(1.12)
    return ImageEnhance.Sharpness(ImageEnhance.Contrast(im).enhance(1.04)).enhance(1.25)


def frame(im, crop):
    cx, cy, zoom = crop or [0.5, 0.5, 1]
    w, h = im.size
    cw = min(w, h * 4 / 3) / zoom
    ch = cw * 3 / 4
    x = min(max(cx * w - cw / 2, 0), w - cw)
    y = min(max(cy * h - ch / 2, 0), h - ch)
    return im.crop((int(x), int(y), int(x + cw), int(y + ch))).resize(SIZE, Image.LANCZOS)


def main():
    entries = json.loads((ROOT / 'tool/dish_photos.json').read_text())
    only = set(sys.argv[1:])
    for dish, e in entries.items():
        if e.get('generated'):  # made by AI, added by hand: see `generated` in the JSON
            continue
        assert re.match(r'(CC0|CC BY( |-SA )[\d.]+|Public domain)', e['licence']), (dish, e['licence'])
        out = PHOTOS / f'{dish}.jpg'
        if e.get('kept') or (dish not in only if only else out.exists()):
            continue
        im = ImageOps.exif_transpose(Image.open(io.BytesIO(fetch(e['titre'])))).convert('RGB')
        im = frame(im, e.get('crop'))
        if e.get('recrop'):
            im = frame(im, e['recrop'])
        grade(im).save(out, quality=80, optimize=True, progressive=True)
        print(dish, out.stat().st_size // 1024, 'kB', flush=True)
        time.sleep(2)
    credits = [
        {'fichier': f'{dish}.jpg', **{k: e[k] for k in ('titre', 'auteur', 'licence', 'page')}}
        for dish, e in sorted(entries.items()) if (PHOTOS / f'{dish}.jpg').exists()
    ]
    lines = [
        '# Crédits des photos', '',
        'Écrit par `tool/dish_photos.py` : ne pas modifier à la main. Les photos viennent de Wikimedia Commons, '
        'sous licence libre, recadrées, redimensionnées et ajustées en couleur, sauf celles marquées « Image créée par IA ». Les photos sous CC BY-SA, une fois '
        'modifiées, restent sous la même licence. La licence complète est liée depuis la page de chaque photo.', '',
        'Ce sont des photos de démonstration : chaque cuisine pourra les remplacer par celles de sa personne ressource.', '',
        '| Fichier | Photo | Auteur | Licence |', '| --- | --- | --- | --- |',
        *(f"| {c['fichier']} | {'[' + c['titre'].removeprefix('File:').replace('|', '-') + '](' + c['page'] + ')' if c['page'] else c['titre']} "
          f"| {c['auteur'].replace('|', '-')} | {c['licence']} |" for c in credits),
    ]
    (PHOTOS / 'CREDITS.md').write_text('\n'.join(lines) + '\n')
    for c in credits:
        c['titre'] = re.sub(r'^File:|\.\w+$', '', c['titre'])
    (PHOTOS / 'credits.json').write_text(json.dumps(credits, ensure_ascii=False, indent=1) + '\n')


if __name__ == '__main__':
    main()
