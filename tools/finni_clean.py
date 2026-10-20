"""Finni sheets: take the baked shadow pill from under the feet and the soft rim off the contour.

Denis 20.10 11:51: «Финни все еще плохо обрезан». The sheets (idle, walk, poses, look tiles) carry what ChatGPT
painted: a flat grey pill under the feet, opaque, and a half-transparent rim of the old cream background around
the figure. The game draws its own soft shadow under Finni (room painter, `IsoColors.contact`), so the pill is
a second, hard shadow.

What this does, per frame, in place (sheet size, frame rects and order unchanged — animation and tests keep
their numbers):

1. Shadow off: in the bottom band of the frame, flood from the transparent pixels into neighbours of the
   shadow's colour (low saturation, mid grey). The shoes are closed by a dark outline, so the flood stops
   there and the soles stay.
2. Rim off: alpha is made binary (pixel art): < ALPHA_CUT → 0, else 255. Then contour pixels that are light
   and unsaturated (the cream of the old background), outside the dark outline, are dropped, twice.
3. Specks: opaque islands smaller than SPECK px are dropped.

    python tools/finni_clean.py --check      # counts only, nothing written
    python tools/finni_clean.py              # rewrites the PNGs listed in TARGETS

Pure numpy + Pillow, deterministic.
"""
from __future__ import annotations

import argparse
import json
from collections import deque
from pathlib import Path

import numpy as np
from PIL import Image

ART = Path(__file__).resolve().parents[1] / "app" / "finlit" / "assets" / "art"

# Sheets with a json of frames, and single look tiles (one frame = whole image).
SHEETS = [
    "hires/finni/finni-a1_sheet@4x", "hires/finni/finni-a2_sheet@4x",
    "hires/night/finni/finni-a1_walk@4x", "hires/night/finni/finni-a2_walk@4x", "hires/night/finni/finni-a3_walk@4x",
    "hires/night/finni/finni-a1_poses@4x", "hires/night/finni/finni-a2_poses@4x",
    "hires/night/finni/finni-a3_poses@4x",
]
LOOKS = [f"hires/finni/finni-a{s}-{n}@4x.png" for s in (1, 2) for n in range(1, 5)] + \
        [f"finni/gpt/finni-a3-{n}.png" for n in range(1, 5)]

BAND = 0.18          # bottom share of a frame where the pill lies
SHADOW_SAT = 24      # max(r,g,b) - min(r,g,b) of the pill
SHADOW_LUM = (110, 200)
ALPHA_CUT = 128
RIM_LUM = 205
RIM_SAT = 48
SPECK = 6
STRAY = 0.03


def _frames(sheet: str) -> list[tuple[int, int, int, int]]:
    d = json.loads((ART / f"{sheet}.json").read_text(encoding="utf-8"))
    fr = d["frames"] if isinstance(d["frames"], list) else list(d["frames"].values())
    return [(f["frame"]["x"], f["frame"]["y"], f["frame"]["w"], f["frame"]["h"]) for f in fr]


def shadow_mask(rgba: np.ndarray) -> np.ndarray:
    """Pill pixels of one frame: shadow-coloured, in the bottom band, reached from the transparent outside."""
    h, w = rgba.shape[:2]
    rgb = rgba[..., :3].astype(int)
    a = rgba[..., 3]
    sat = rgb.max(-1) - rgb.min(-1)
    lum = rgb.mean(-1)
    top = int(h * (1 - BAND))
    like = (a > 0) & (sat <= SHADOW_SAT) & (lum >= SHADOW_LUM[0]) & (lum <= SHADOW_LUM[1])
    like[:top] = False
    seen = np.zeros_like(like)
    q: deque[tuple[int, int]] = deque()
    clear = a == 0
    for y in range(top, h):
        for x in range(w):
            if like[y, x] and (
                    (y > 0 and clear[y - 1, x]) or (y + 1 < h and clear[y + 1, x]) or
                    (x > 0 and clear[y, x - 1]) or (x + 1 < w and clear[y, x + 1]) or
                    y == h - 1 or x == 0 or x == w - 1):
                seen[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if top <= ny < h and 0 <= nx < w and like[ny, nx] and not seen[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    return seen


def rim_mask(rgba: np.ndarray) -> np.ndarray:
    """Light, unsaturated contour pixels: the old cream background left on the edge."""
    rgb = rgba[..., :3].astype(int)
    a = rgba[..., 3]
    clear = a == 0
    near = np.zeros_like(clear)
    near[1:] |= clear[:-1]
    near[:-1] |= clear[1:]
    near[:, 1:] |= clear[:, :-1]
    near[:, :-1] |= clear[:, 1:]
    sat = rgb.max(-1) - rgb.min(-1)
    lum = rgb.mean(-1)
    return (~clear) & near & (lum >= RIM_LUM) & (sat <= RIM_SAT)


def drop_specks(a: np.ndarray) -> np.ndarray:
    """Alpha with opaque islands smaller than SPECK px, or than STRAY of the largest island, cleared (the rim
    of a floating shadow under a jump is a thin line of its own)."""
    h, w = a.shape
    seen = np.zeros((h, w), bool)
    out = a.copy()
    comps: list[list[tuple[int, int]]] = []
    for y in range(h):
        for x in range(w):
            if a[y, x] and not seen[y, x]:
                comp = [(y, x)]
                seen[y, x] = True
                i = 0
                while i < len(comp):
                    cy, cx = comp[i]
                    i += 1
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < h and 0 <= nx < w and a[ny, nx] and not seen[ny, nx]:
                            seen[ny, nx] = True
                            comp.append((ny, nx))
                comps.append(comp)
    big = max((len(c) for c in comps), default=0)
    for comp in comps:
        if len(comp) < max(SPECK, STRAY * big):
            for cy, cx in comp:
                out[cy, cx] = 0
    return out


def clean_frame(rgba: np.ndarray) -> tuple[np.ndarray, dict]:
    f = rgba.copy()
    sh = shadow_mask(f)
    f[sh] = 0
    semi = (f[..., 3] > 0) & (f[..., 3] < 255)
    f[..., 3] = np.where(f[..., 3] >= ALPHA_CUT, 255, 0).astype(np.uint8)
    f[f[..., 3] == 0] = 0
    rim = 0
    for _ in range(2):
        m = rim_mask(f)
        rim += int(m.sum())
        f[m] = 0
    a = drop_specks(f[..., 3] > 0)
    specks = int(((f[..., 3] > 0) & ~a).sum())
    f[~a] = 0
    return f, {"shadow": int(sh.sum()), "semi": int(semi.sum()), "rim": rim, "specks": specks}


def process(path: Path, rects: list[tuple[int, int, int, int]] | None, write: bool) -> dict:
    im = Image.open(path).convert("RGBA")
    arr = np.array(im)
    if rects is None:
        rects = [(0, 0, arr.shape[1], arr.shape[0])]
    tot: dict = {"shadow": 0, "semi": 0, "rim": 0, "specks": 0}
    for x, y, w, h in rects:
        out, st = clean_frame(arr[y:y + h, x:x + w])
        arr[y:y + h, x:x + w] = out
        for k in tot:
            tot[k] += st[k]
    if write:
        Image.fromarray(arr, "RGBA").save(path, optimize=True)
    return tot


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--check", action="store_true", help="count only, write nothing")
    args = ap.parse_args()
    for s in SHEETS:
        print(s, process(ART / f"{s}.png", _frames(s), not args.check))
    for p in LOOKS:
        print(p, process(ART / p, None, not args.check))


if __name__ == "__main__":
    main()
