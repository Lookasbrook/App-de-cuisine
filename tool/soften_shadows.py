"""Fades the cast shadow of the appliance pictures before it reaches the edge where the render was cut.

Run once on fresh renders: python3 tool/soften_shadows.py assets/appliances/*.webp
Only see-through pixels change: the appliance itself is opaque.
"""

import sys

from PIL import Image


def soften(path: str) -> None:
    picture = Image.open(path).convert("RGBA")
    pixels = picture.load()
    left, _, right, bottom = picture.getchannel("A").point(lambda a: 255 if a > 2 else 0).getbbox()
    reach = (right - left) * 0.24
    for y in range(picture.height):
        for x in range(left, right):
            r, g, b, a = pixels[x, y]
            if 0 < a < 150:
                edge = min(1.0, max(0, min(right - 1 - x, x - left, bottom - 1 - y)) / reach)
                pixels[x, y] = (r, g, b, round(a * edge * edge * (3 - 2 * edge)))
    picture.save(path, quality=90, method=6)


for name in sys.argv[1:]:
    soften(name)
