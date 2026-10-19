"""Recolour the raccoon's hoodie for looks 2-4 (night4 #3, 0.1.3 candidate).

The four raccoon looks (finni-a2) came from four generations of one prompt and
all wear the same blue hoodie, so "Какой будет Финни?" offered four identical
choices. This script keeps the art (fur, face, outline, shading) and swaps only
the hue of the hoodie pixels: look 1 stays blue, looks 2-4 take colours from the
world palette tokens (`lib/core/world_theme.dart`).

Mask: pixels whose HLS hue is the hoodie blue (190-240 deg), saturation >= 0.3,
lightness 0.22-0.85. Outline (dark violet, hue 250+, L <= 0.2), fur and skin
(hue 20-40) are outside the mask. Each masked pixel gets the target hue, its
saturation and lightness scaled by target/mean-of-hoodie, so the shading steps
survive.

Ratify: the hoodie palette is Denis's taste call; rollback = revert the commit.

Usage (from repo root):
    python tools/recolor_raccoon.py            # recolour assets/ and app copy
    python tools/recolor_raccoon.py --check    # print hoodie colours only

Idempotent only on the original art: it recolours look-N frames in place, so run
it once on the 6af7ef72 files (a second run sees no blue in looks 2-4 and
changes nothing).
"""
from __future__ import annotations

import argparse
import colorsys
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
TREES = [ROOT / "assets", ROOT / "app" / "finlit" / "assets" / "art"]

# Look -> palette token (world_theme.dart). Look 1 keeps the original blue.
TARGETS = {
    2: ("needs/sage", 0xA9CB8C),
    3: ("wants/coral", 0xF2A98E),
    4: ("gold", 0xFFCF74),
}
# Hoodie must stay darker than the light fur (L ~0.8) to read as clothes.
MAX_L = 0.62

HUE_LO, HUE_HI = 190 / 360, 240 / 360
S_MIN, L_LO, L_HI = 0.30, 0.22, 0.85

# Mean of the hoodie mask on look 1 (hires), measured on 6af7ef72.
S0, L0 = 0.52, 0.47


def _hls(rgb: int) -> tuple[float, float, float]:
    r, g, b = (rgb >> 16) & 255, (rgb >> 8) & 255, rgb & 255
    return colorsys.rgb_to_hls(r / 255, g / 255, b / 255)


def in_mask(r: int, g: int, b: int, a: int) -> bool:
    if a < 16:
        return False
    h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
    return HUE_LO <= h <= HUE_HI and s >= S_MIN and L_LO <= l <= L_HI


def recolour_box(im: Image.Image, box: tuple[int, int, int, int], look: int) -> int:
    th, tl, ts = _hls(TARGETS[look][1])
    tl = min(tl, MAX_L)
    px = im.load()
    x0, y0, x1, y1 = box
    n = 0
    for y in range(y0, y1):
        for x in range(x0, x1):
            r, g, b, a = px[x, y]
            if not in_mask(r, g, b, a):
                continue
            _, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
            nl = max(0.0, min(1.0, l * tl / L0))
            ns = max(0.0, min(1.0, s * ts / S0))
            nr, ng, nb = colorsys.hls_to_rgb(th, nl, ns)
            px[x, y] = (round(nr * 255), round(ng * 255), round(nb * 255), a)
            n += 1
    return n


def _frames_by_look(data: Path, prefix: str) -> dict[int, list[tuple[int, int, int, int]]]:
    d = json.loads(data.read_text(encoding="utf-8"))
    frames = d["frames"]
    out: dict[int, list[tuple[int, int, int, int]]] = {}
    for t in d["meta"]["frameTags"]:
        name = t["name"]
        if not name.startswith(prefix):
            continue
        look = int(name.rsplit("-", 1)[1])
        if look not in TARGETS:
            continue
        for i in range(t["from"], t["to"] + 1):
            f = frames[i]["frame"]
            out.setdefault(look, []).append((f["x"], f["y"], f["x"] + f["w"], f["y"] + f["h"]))
    return out


def run(tree: Path) -> list[str]:
    log: list[str] = []
    # Whole-image looks (hires and lowres previews).
    for pattern in ("hires/finni/finni-a2-{n}@4x.png", "finni/gpt/finni-a2-{n}.png"):
        for look in TARGETS:
            p = tree / pattern.format(n=look)
            im = Image.open(p).convert("RGBA")
            n = recolour_box(im, (0, 0, im.width, im.height), look)
            im.save(p)
            log.append(f"{p.relative_to(ROOT)} look {look}: {n} px")
    # Sheets: only the frames of looks 2-4 (by tag).
    sheets = [
        ("hires/finni/finni-a2_sheet@4x", "idle-"),
        ("finni/gpt/finni-a2_sheet", "idle-"),
        ("hires/night/finni/finni-a2_walk@4x", "walk-"),
        ("hires/night/finni/finni-a2_poses@4x", "sleep-"),
        ("hires/night/finni/finni-a2_poses@4x", "joy-"),
    ]
    for stem, prefix in sheets:
        png, data = tree / f"{stem}.png", tree / f"{stem}.json"
        im = Image.open(png).convert("RGBA")
        total = 0
        for look, boxes in _frames_by_look(data, prefix).items():
            for box in boxes:
                total += recolour_box(im, box, look)
        im.save(png)
        log.append(f"{png.relative_to(ROOT)} {prefix}2..4: {total} px")
    return log


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true")
    args = ap.parse_args()
    if args.check:
        for look in (1, 2, 3, 4):
            im = Image.open(TREES[0] / f"hires/finni/finni-a2-{look}@4x.png").convert("RGBA")
            blue = sum(1 for p in im.getdata() if in_mask(*p))
            print(f"look {look}: blue hoodie px {blue}")
        return
    for tree in TREES:
        for line in run(tree):
            print(line)


if __name__ == "__main__":
    main()
