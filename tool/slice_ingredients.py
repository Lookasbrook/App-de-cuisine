#!/usr/bin/env python3
"""Cut Gemini's 3 x 3 ingredient sheets into one 256 px WebP per ingredient.

    python3 -I tool/slice_ingredients.py            # every sheet found in sources/ingredients/
    python3 -I tool/slice_ingredients.py 3 7        # only sheets 3 and 7

Sheet N holds the ingredients N*9-8 .. N*9 of seed/ingredients.json, in reading order
(see docs/reviews/prompt-gemini-images-ingredients.md). A single redone cell can be dropped in as
sources/ingredients/case-<id>.png and wins over its sheet. Also writes sources/ingredients/contact.png
to check every cell against its name.
"""
import json
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
SRC, OUT = ROOT / "sources/ingredients", ROOT / "assets/ingredients"
BG = (0xFA, 0xF7, 0xF2)
SIZE = 256


def to_app_background(img: Image.Image) -> Image.Image:
    """Shift colours so the cell's corners land exactly on the app background."""
    img = img.convert("RGB")
    w, h = img.size
    corners = [img.getpixel(p) for p in [(4, 4), (w - 5, 4), (4, h - 5), (w - 5, h - 5)]]
    shift = [BG[c] - sorted(px[c] for px in corners)[1] for c in range(3)]
    if max(abs(s) for s in shift) > 40:  # not a flat light background: leave it for a human to look at
        return img
    bands = [b.point(lambda v, s=s: max(0, min(255, v + s))) for b, s in zip(img.split(), shift)]
    return Image.merge("RGB", bands)


def square(img: Image.Image) -> Image.Image:
    w, h = img.size
    side = min(w, h)
    return img.crop(((w - side) // 2, (h - side) // 2, (w + side) // 2, (h + side) // 2))


def save(img: Image.Image, ingredient_id: str) -> Image.Image:
    small = to_app_background(square(img)).resize((SIZE, SIZE), Image.LANCZOS)
    small.save(OUT / f"{ingredient_id}.webp", "WEBP", quality=82, method=6)
    return small


def main(only: set[int]) -> None:
    items = json.loads((ROOT / "seed/ingredients.json").read_text())
    done: list[tuple[str, Image.Image]] = []
    for n in range(1, (len(items) + 8) // 9 + 1):
        sheet_items = items[(n - 1) * 9 : n * 9]
        sheet_path = SRC / f"planche-{n:02d}.png"
        if only and n not in only:
            continue
        sheet = Image.open(sheet_path) if sheet_path.exists() else None
        for k, item in enumerate(sheet_items):
            single = SRC / f"case-{item['id']}.png"
            if single.exists():
                done.append((item["nom"], save(Image.open(single), item["id"])))
            elif sheet:
                w, h = sheet.size
                cell = sheet.crop((k % 3 * w // 3, k // 3 * h // 3, (k % 3 + 1) * w // 3, (k // 3 + 1) * h // 3))
                done.append((item["nom"], save(cell, item["id"])))
        if sheet is None and not any((SRC / f"case-{i['id']}.png").exists() for i in sheet_items):
            print(f"planche {n:02d} : absente")
    if not done:
        return
    cols, thumb = 10, 128
    contact = Image.new("RGB", (cols * thumb, (len(done) + cols - 1) // cols * (thumb + 18)), "white")
    draw = ImageDraw.Draw(contact)
    for i, (name, img) in enumerate(done):
        x, y = i % cols * thumb, i // cols * (thumb + 18)
        contact.paste(img.resize((thumb, thumb)), (x, y))
        draw.text((x + 3, y + thumb + 2), name[:20], fill="black")
    contact.save(SRC / "contact.png")
    print(f"{len(done)} images écrites dans assets/ingredients/, planche de contrôle : sources/ingredients/contact.png")


if __name__ == "__main__":
    main({int(a) for a in sys.argv[1:]})
