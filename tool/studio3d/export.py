"""PNG renders to the WebP files shipped with the app."""
import sys
from pathlib import Path

from PIL import Image


def faded(im):
    """The shadow runs to the edge of the picture: let it die out there instead of being cut."""
    w, h = im.size
    alpha, soft = im.getchannel("A").load(), im.copy()
    px, margin = soft.load(), w * 0.16
    for y in range(h):
        for x in range(w):
            edge = min(x, y, w - 1 - x, h - 1 - y) / margin
            if edge < 1 and max(px[x, y][:3]) < 40 and alpha[x, y] < 200:
                px[x, y] = (*px[x, y][:3], int(alpha[x, y] * edge * edge * (3 - 2 * edge)))
    return soft


work = Path(sys.argv[1])
room, appliances = Path("assets/kitchen"), Path("assets/appliances")
room.mkdir(exist_ok=True)
appliances.mkdir(exist_ok=True)
for f in sorted((work / "room").glob("f*.png")):
    Image.open(f).convert("RGB").save(room / f"{f.stem}.webp", quality=84, method=6)
for f in sorted((work / "room").glob("atlas_*.png")):
    Image.open(f).save(room / f"{f.stem.removeprefix('atlas_')}.webp", quality=84, method=6)
for f in sorted((work / "icons").glob("*.png")):
    im = Image.open(f)
    box = im.getchannel("A").point(lambda a: 255 if a > 90 else 0).getbbox()
    # Same optical size for all: the object fills the square, the shadow may run to the edge.
    side = int(max(box[2] - box[0], box[3] - box[1]) * 1.16)
    cx, cy = (box[0] + box[2]) // 2, (box[1] + box[3]) // 2
    im = im.crop((cx - side // 2, cy - side // 2, cx + side // 2, cy + side // 2)).resize((360, 360), Image.LANCZOS)
    im = faded(im)
    im.save(appliances / f"{f.stem}.webp", quality=86, method=6)
total = sum(f.stat().st_size for d in (room, appliances) for f in d.glob("*.webp"))
print(f"{total / 1e6:.1f} MB")
