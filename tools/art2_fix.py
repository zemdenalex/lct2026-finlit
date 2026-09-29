"""Art track 2 (29.09 day): two fixes after tools/night_art.py build, found in the critique rounds.

    python tools/art2_fix.py

1. room_desk_moscow, room_desk_town: SDXL drew a second object (a lamp on a stool) beside the desk -> keep the biggest opaque part.
2. room_bed_town: three SDXL tries gave a top-down bed on a floor tile (background not removable) -> the town bed is
   the Moscow bed with the green blanket recoloured orange (hue shift of the green pixels only), so the stages differ
   by blanket and headboard, not by camera angle.
"""
import colorsys
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
HI = ROOT / "assets" / "hires"
REG = ROOT / "assets" / "registry.json"


def biggest_part(path: Path) -> tuple[int, int]:
    a = np.array(Image.open(path).convert("RGBA"))
    lab, n = ndimage.label(a[:, :, 3] > 0)
    if n > 1:
        sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
        keep = int(np.argmax(sizes)) + 1
        a[lab != keep] = 0
    im = Image.fromarray(a)
    im = im.crop(im.getchannel("A").getbbox())
    im.save(path)
    return im.width // 4, im.height // 4


def green_to_orange(src: Path, dst: Path) -> tuple[int, int]:
    im = Image.open(src).convert("RGBA")
    a = np.array(im).astype(float)
    out = a.copy()
    for y in range(a.shape[0]):
        for x in range(a.shape[1]):
            r, g, b, al = a[y, x]
            if not al:
                continue
            h, s, v = colorsys.rgb_to_hsv(r / 255, g / 255, b / 255)
            if 0.15 <= h <= 0.55 and s > 0.06:  # green blanket (pale checks too)
                r2, g2, b2 = colorsys.hsv_to_rgb(0.07, min(1.0, max(s * 2.5, 0.5)), v)
                out[y, x, :3] = (r2 * 255, g2 * 255, b2 * 255)
    Image.fromarray(out.astype(np.uint8)).save(dst)
    return im.width // 4, im.height // 4


def main() -> None:
    reg = json.loads(REG.read_text(encoding="utf-8"))
    night = reg["night_items"]
    for iid in ("room_desk_moscow", "room_desk_town"):
        size = biggest_part(HI / "night" / "room" / f"{iid}@4x.png")
        night[iid]["size_px"] = list(size)
        night[iid]["source"] += " Second object (lamp on a stool) removed: biggest opaque part kept (tools/art2_fix.py)."
    dst = HI / "night" / "room" / "room_bed_town@4x.png"
    size = green_to_orange(HI / "night" / "room" / "room_bed_moscow@4x.png", dst)
    e = dict(night["room_bed_moscow"])
    e["image"] = "hires/night/room/room_bed_town@4x.png"
    e["size_px"] = list(size)
    e["source"] = ("PLACEHOLDER (29.09 day): room_bed_moscow with the green blanket recoloured orange (tools/art2_fix.py); "
                   "three SDXL tries for a town bed drew it top-down on a floor tile. Moscow source: " + e["source"])
    night["room_bed_town"] = e
    REG.write_text(json.dumps(reg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print("ok")


if __name__ == "__main__":
    main()
