"""Draws the app icon (a bowl and what rises from it) and writes every platform size.

Two shapes, two colours, the same numbers as lib/app/mark.dart, on a board of 100 by 100.
Run from the project root: python3 tool/make_icon.py. Pure Pillow, no paid service, reproducible.
"""
import json
import os
from PIL import Image, ImageDraw

S = 4096  # drawn large, then scaled down: smooth edges without an SVG renderer
GREEN, CREAM, MANGO = (0x1E, 0x5B, 0x45), (0xFF, 0xFC, 0xF4), (0xF8, 0xB2, 0x42)


def mark(scale=1.0):
    """The mark on a transparent layer; [scale] around the centre, for the safe zones of Android."""
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    at = lambda v: (50 + (v - 50) * scale) * S / 100

    def half(cx, cy, r, colour, top, bottom):
        shape = Image.new("L", (S, S), 0)
        ImageDraw.Draw(shape).ellipse([at(cx - r), at(cy - r), at(cx + r), at(cy + r)], fill=255)
        keep = Image.new("L", (S, S), 0)
        ImageDraw.Draw(keep).rectangle([0, at(top) if top else 0, S, at(bottom) - 1 if bottom else S], fill=255)
        layer.paste(Image.new("RGBA", (S, S), colour + (255,)), (0, 0), Image.composite(shape, Image.new("L", (S, S), 0), keep))

    half(59, 43.8, 22, MANGO, None, 43.8)
    half(50, 45.5, 34, CREAM, 47.2, None)
    return layer


def on_green(scale=1.0):
    img = Image.new("RGBA", (S, S), GREEN + (255,))
    img.alpha_composite(mark(scale))
    return img


def save(img, path, px):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((px, px), Image.LANCZOS).save(path)


if __name__ == "__main__":
    icon = on_green()
    flat = icon.convert("RGB")  # iOS refuses transparency
    save(flat, "assets/brand/app-icon-1024.png", 1024)
    # iOS: every size listed in the asset catalogue, then the launch screen.
    ios = "ios/Runner/Assets.xcassets"
    for entry in json.load(open(f"{ios}/AppIcon.appiconset/Contents.json"))["images"]:
        if "filename" in entry:
            save(flat, f"{ios}/AppIcon.appiconset/{entry['filename']}", round(float(entry["size"].split("x")[0]) * int(entry["scale"].rstrip("x"))))
    for suffix, k in {"": 1, "@2x": 2, "@3x": 3}.items():
        save(mark(), f"{ios}/LaunchImage.imageset/LaunchImage{suffix}.png", 168 * k)
    # Android legacy icons, then the adaptive icon (the foreground stays inside the 66 % safe zone).
    foreground, launch = mark(0.72), mark()
    for folder, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        res = f"android/app/src/main/res/mipmap-{folder}"
        save(icon, f"{res}/ic_launcher.png", px)
        save(foreground, f"{res}/ic_launcher_foreground.png", round(px * 108 / 48))
        save(launch, f"{res}/launch_mark.png", round(px * 168 / 48))
    # Web.
    save(icon, "web/icons/Icon-192.png", 192)
    save(icon, "web/icons/Icon-512.png", 512)
    maskable = on_green(0.8)
    save(maskable, "web/icons/Icon-maskable-192.png", 192)
    save(maskable, "web/icons/Icon-maskable-512.png", 512)
    save(icon, "web/favicon.png", 48)
    print("ok")
