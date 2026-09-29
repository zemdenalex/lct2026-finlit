"""Clear the background pockets left inside Finni sprites (between the legs, under an arm, in a tail loop).

    python tools/finni_cutout.py            # every Finni png of the registry, in place under assets/
    python tools/finni_cutout.py --dry      # only report
    python tools/sync_app_art.py

The cut-out tools remove the background by a flood fill from the image border, so background that the
figure encloses (the ground shadow closes the gap between the feet) stays opaque: cream pixels between the
legs. Here, per frame: the background colour is the cream of the source images; connected regions of
pixels within TOL of it are cleared when they are flat (almost all pixels very close to it) and sit in the
lower part of the figure or are large, so light parts of the character (a raccoon's muzzle, white
sneakers: shaded, and brighter than the background) survive. Then one pass clears the 1 px halo: edge
pixels next to transparency that are close to the background colour.
"""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
BG = np.array([238, 232, 221])  # the cream behind every ChatGPT upload (corners of the G7 grids)
TOL = 10  # max channel difference to count as background
FLAT = 5  # "very close" for the flatness test
HALO = 14


def near(rgb: np.ndarray, tol: int) -> np.ndarray:
    return np.abs(rgb - BG).max(axis=-1) <= tol


def clean(im: Image.Image) -> tuple[Image.Image, int, int]:
    """Returns (cleaned, opaque before, opaque after)."""
    a = np.array(im.convert("RGBA")).astype(int)
    op = a[..., 3] > 0
    before = int(op.sum())
    if before == 0:
        return im, 0, 0
    ys, xs = np.nonzero(op)
    top, bottom = ys.min(), ys.max()
    h = bottom - top + 1
    k = max(1, round(h / 117))  # px per logical px (sprites are ~117 logical px tall)
    rgb = a[..., :3]
    cand = op & near(rgb, TOL)
    lab, n = ndimage.label(cand)
    clear = np.zeros_like(op)
    for i, sl in enumerate(ndimage.find_objects(lab), 1):
        m = lab[sl] == i
        area = int(m.sum())
        if area < 4 * k * k:
            continue
        flat = near(rgb[sl][m], FLAT).mean()
        cy = (sl[0].start + sl[0].stop) / 2
        low = (cy - top) / h > 0.45
        if flat >= 0.8 and (low or area >= 60 * k * k):
            clear[sl] |= m
    a[clear, 3] = 0
    # halo: opaque pixels next to transparency, close to the background colour
    op2 = a[..., 3] > 0
    edge = op2 & ndimage.binary_dilation(~op2) & near(rgb, HALO)
    a[edge, 3] = 0
    out = Image.fromarray(a.astype(np.uint8), "RGBA")
    return out, before, int((a[..., 3] > 0).sum())


def targets(reg: dict) -> list[tuple[str, str | None]]:
    """(png, json or None) of every Finni picture the app can show."""
    out: dict[str, str | None] = {}

    def walk(node):
        if isinstance(node, dict):
            png, data = node.get("sheet"), node.get("data")
            if isinstance(png, str):
                out[png] = data if isinstance(data, str) else None
            for key, v in node.items():
                if key not in ("sheet", "data"):
                    walk(v)
        elif isinstance(node, list):
            for v in node:
                walk(v)
        elif isinstance(node, str) and node.endswith(".png"):
            out.setdefault(node, None)

    for group in ("finni", "finni_walk", "finni_poses"):
        walk(reg.get(group, {}))
    return sorted(out.items())


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--dry", action="store_true")
    a = ap.parse_args()
    reg = json.loads((ASSETS / "registry.json").read_text(encoding="utf-8"))
    for png, data in targets(reg):
        path = ASSETS / png
        if not path.exists():
            continue
        im = Image.open(path).convert("RGBA")
        rects = []
        if data and (ASSETS / data).exists():
            d = json.loads((ASSETS / data).read_text(encoding="utf-8"))
            rects = {(f["frame"]["x"], f["frame"]["y"], f["frame"]["w"], f["frame"]["h"]) for f in d["frames"]}
        if not rects:
            rects = {(0, 0, im.width, im.height)}
        tb = ta = 0
        worst = 0.0
        for x, y, w, h in sorted(rects):
            fr = im.crop((x, y, x + w, y + h))
            c, b, af = clean(fr)
            tb, ta = tb + b, ta + af
            if b:
                worst = max(worst, 1 - af / b)
            im.paste(c, (x, y))
        print(f"{png}: opaque {tb} -> {ta} (-{100 * (1 - ta / max(tb, 1)):.2f} %, worst frame -{100 * worst:.2f} %)")
        if not a.dry:
            im.save(path, optimize=True)


if __name__ == "__main__":
    main()
