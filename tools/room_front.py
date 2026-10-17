"""Front layer of the painted rooms: only the bed and the desk, cut out by shape (final, 15.10).

    python tools/room_front.py     # assets/hires/room/front-gen-<stage>@3x.png (+ _check.png), then tools/sync_app_art.py

The room backgrounds (gen-<stage>@3x.png) have the furniture painted in. When Finni walks behind the bed or the desk,
the scene draws those pieces again over him. It used to draw the whole slot RECTANGLE of the background, and the
rectangle also holds the floor around the bed: Finni standing beside the bed lost his body to a box of floor
(bug report from the task chat, 15.10). This makes a full-size transparent image holding only the furniture pixels.

A pixel of a slot counts as floor when its colour is close to the floor of the same row outside the furniture (planks
run horizontally, so a row keeps its colours). The rest is furniture; small specks are dropped, holes filled.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
ROOM = ROOT / "assets" / "hires" / "room"
LAYOUT = ROOT / "content" / "room_layout.json"
SLOTS = ("bed", "desk_chair")
# Clear floor to sample each row from, share of the width (between the bed and the desk in all three rooms).
SAMPLE = (0.40, 0.70)
NEAR = 26  # max colour distance (RGB, Euclidean) to a floor sample of the same row
GROW = 0.02  # slot grown by this share of the side: painted pieces stick out a little


def floor_mask(img: np.ndarray, x0: int, y0: int, x1: int, y1: int, w: int) -> np.ndarray:
    """True where the slot pixel looks like the floor of its row."""
    s0, s1 = int(SAMPLE[0] * w), int(SAMPLE[1] * w)
    out = np.zeros((y1 - y0, x1 - x0), bool)
    for y in range(y0, y1):
        ref = img[max(0, y - 2):y + 3, s0:s1].reshape(-1, 3)[::3]  # ~ a hundred samples of nearby rows
        row = img[y, x0:x1]
        d = np.sqrt(((row[:, None, :] - ref[None, :, :]) ** 2).sum(-1)).min(1)
        out[y - y0] = d <= NEAR
    return out


def main() -> None:
    layout = json.loads(LAYOUT.read_text(encoding="utf-8"))
    for stage, st in layout["stages"].items():
        src = Image.open(ROOM / f"gen-{stage}@3x.png").convert("RGBA")
        img = np.asarray(src.convert("RGB")).astype(float)
        h, w = img.shape[:2]
        alpha = np.zeros((h, w), bool)
        floor_y = int(layout["floor_y"] * h)
        for slot in SLOTS:
            r = st["slots"][slot]
            g = int(GROW * w)
            x0, y0 = max(0, int(r["x"] * w) - g), max(0, int(r["y"] * h) - g)
            x1, y1 = min(w, int((r["x"] + r["w"]) * w) + g), min(h, int((r["y"] + r["h"]) * h) + g)
            y0 = max(y0, floor_y)  # above the floor line it is wall: never "in front"
            furn = ~floor_mask(img, x0, y0, x1, y1, w)
            furn = ndimage.binary_opening(furn, iterations=2)
            lab, n = ndimage.label(furn)
            if n:
                sizes = ndimage.sum(furn, lab, range(1, n + 1))
                keep = np.isin(lab, 1 + np.flatnonzero(sizes >= 0.02 * furn.size))
                furn = ndimage.binary_fill_holes(ndimage.binary_closing(keep, iterations=3))
            alpha[y0:y1, x0:x1] |= furn
        a = np.asarray(src).copy()
        a[..., 3] = np.where(alpha, 255, 0)
        Image.fromarray(a).save(ROOM / f"front-gen-{stage}@3x.png", optimize=True)
        # Check image (not shipped): the cut-out over magenta.
        chk = Image.new("RGBA", src.size, (255, 0, 255, 255))
        chk.alpha_composite(Image.fromarray(a))
        chk.convert("RGB").resize((w // 3, h // 3)).save(ROOT / "assets" / "gen-test" / f"front-gen-{stage}_check.png")
        print(f"front-gen-{stage}@3x.png: {alpha.mean():.1%} of the room")


if __name__ == "__main__":
    main()
