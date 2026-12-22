"""Draws Ribo's app icon (a calabash with three wisps of steam) and writes every platform size.

Run from the project root: python3 tool/make_icon.py. Pure Pillow, no paid service, reproducible.
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter

S = 4096  # drawn large, then scaled down: smooth edges without an SVG renderer
LEAF_DEEP, LEAF = (0x0E, 0x33, 0x26), (0x23, 0x6A, 0x50)
MANGO, MANGO_DEEP, CREAM, INK = (0xF4, 0xAE, 0x3D), (0xC9, 0x74, 0x12), (0xFC, 0xEB, 0xCB), (0x5A, 0x33, 0x00)


def lerp(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def background(size):
    img = Image.new("RGB", (size, size))
    px = img.load()
    cx, cy = size * 0.5, size * 0.42
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - cx, y - cy) / (size * 0.75)
            px[x, y] = lerp(LEAF, LEAF_DEEP, min(1, d))
    return img


def bezier(p0, p1, p2, p3, n=200):
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        yield (u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0],
               u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1])


def mark(size, scale=1.0):
    """The calabash and steam on a transparent layer, centred, scaled for adaptive-icon safe zones."""
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = size / 2
    k = size * scale
    rim_w, rim_h, rim_y, bottom = 0.60 * k, 0.13 * k, c + 0.06 * k, c + 0.33 * k
    # Body: the lower half of a wide ellipse, shaded from mango to its deep tone.
    body = Image.new("L", (size, size), 0)
    ImageDraw.Draw(body).ellipse([c - rim_w / 2, rim_y - (bottom - rim_y), c + rim_w / 2, bottom], fill=255)
    ImageDraw.Draw(body).rectangle([0, 0, size, rim_y], fill=0)
    shade = Image.new("RGBA", (size, size))
    sd = ImageDraw.Draw(shade)
    for i in range(int(rim_w)):
        x = c - rim_w / 2 + i
        t = abs((i / rim_w) - 0.38) / 0.62
        sd.line([(x, rim_y), (x, bottom)], fill=lerp(MANGO, MANGO_DEEP, min(1, t * 1.15)) + (255,))
    layer.paste(shade, (0, 0), body)
    # Highlight down the left of the body.
    hl = Image.new("L", (size, size), 0)
    ImageDraw.Draw(hl).ellipse([c - rim_w * 0.40, rim_y + 0.03 * k, c - rim_w * 0.22, bottom - 0.06 * k], fill=90)
    hl = hl.filter(ImageFilter.GaussianBlur(0.03 * k))
    hl = Image.composite(hl, Image.new("L", (size, size), 0), body)
    layer.alpha_composite(Image.merge("RGBA", [Image.new("L", (size, size), 255)] * 3 + [hl]))
    # Rim: cream lip, dark inside.
    d.ellipse([c - rim_w / 2, rim_y - rim_h / 2, c + rim_w / 2, rim_y + rim_h / 2], fill=CREAM + (255,))
    inset = 0.035 * k
    d.ellipse([c - rim_w / 2 + inset, rim_y - rim_h / 2 + inset * 0.55, c + rim_w / 2 - inset, rim_y + rim_h / 2 - inset * 0.45],
              fill=INK + (255,))
    # A thin band carved into the calabash, kept inside its body.
    band = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    band_y = rim_y + 0.115 * k
    bw = 0.014 * k
    bd = ImageDraw.Draw(band)
    for i in range(0, 721):
        a = i * math.pi / 720
        x, y = c + math.cos(a) * rim_w * 0.52, band_y + math.sin(a) * 0.055 * k
        bd.ellipse([x - bw / 2, y - bw / 2, x + bw / 2, y + bw / 2], fill=INK + (120,))
    clipped = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    clipped.paste(band, (0, 0), Image.composite(band.getchannel("A"), Image.new("L", (size, size), 0), body))
    layer.alpha_composite(clipped)
    # Steam: three tapered wisps drawn as dense discs, fading as they rise; the middle one tallest.
    for dx, top, sway in [(-0.16, -0.17, 1), (0.0, -0.29, -1), (0.16, -0.17, 1)]:
        x0, y0 = c + dx * k, rim_y - 0.10 * k
        y3 = c + top * k
        s_ = sway * 0.055 * k
        path = list(bezier((x0, y0), (x0 + s_, y0 - (y0 - y3) * 0.35), (x0 - s_, y0 - (y0 - y3) * 0.65), (x0 + s_ * 0.3, y3), 900))
        for i, (px, py) in enumerate(path):
            t = i / (len(path) - 1)
            r = (0.026 - 0.012 * t) * k
            alpha = round(255 * (1 - 0.35 * t))
            d.ellipse([px - r, py - r, px + r, py + r], fill=CREAM + (alpha,))
    return layer


def full_icon(size=S):
    img = background(size // 8).resize((size, size), Image.BICUBIC).convert("RGBA")
    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([size * 0.22, size * 0.30, size * 0.78, size * 0.86], fill=MANGO + (70,))
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(size * 0.08)))
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse([size * 0.30, size * 0.80, size * 0.70, size * 0.88], fill=(0, 0, 0, 90))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(size * 0.025)))
    img.alpha_composite(mark(size, 1.0))
    return img


def save(img, path, px):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.resize((px, px), Image.LANCZOS).save(path)


if __name__ == "__main__":
    icon = full_icon()
    flat = icon.convert("RGB")  # iOS refuses transparency
    save(flat, "assets/brand/ribo-icon-1024.png", 1024)
    save(flat, "assets/brand/ribo-mark.png", 256)  # in-app mark (BrandMark)
    # iOS: every size listed in the asset catalogue.
    import json
    ios = "ios/Runner/Assets.xcassets/AppIcon.appiconset"
    for entry in json.load(open(f"{ios}/Contents.json"))["images"]:
        if "filename" in entry:
            base = float(entry["size"].split("x")[0])
            scale = int(entry["scale"].rstrip("x"))
            save(flat, f"{ios}/{entry['filename']}", round(base * scale))
    # Android legacy icons, then the adaptive icon (background colour + foreground in the 66 % safe zone).
    for folder, px in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        save(icon, f"android/app/src/main/res/mipmap-{folder}/ic_launcher.png", px)
        fg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        fg.alpha_composite(mark(S, 0.62))
        save(fg, f"android/app/src/main/res/mipmap-{folder}/ic_launcher_foreground.png", round(px * 108 / 48))
    # Web.
    save(icon, "web/icons/Icon-192.png", 192)
    save(icon, "web/icons/Icon-512.png", 512)
    maskable = full_icon() if False else None
    m = background(S // 8).resize((S, S), Image.BICUBIC).convert("RGBA")
    m.alpha_composite(mark(S, 0.74))
    save(m, "web/icons/Icon-maskable-192.png", 192)
    save(m, "web/icons/Icon-maskable-512.png", 512)
    save(icon, "web/favicon.png", 48)
    print("ok")
