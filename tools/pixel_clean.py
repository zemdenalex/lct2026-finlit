"""Clean up a ChatGPT "pixel art" image into a real pixel sprite.

GPT draws pixel art at ~1024 px with a wobbly grid, soft edges and hundreds of
near-identical colours. This snaps it back to a grid, cuts the palette and makes
the background transparent.

    python tools/pixel_clean.py in.png                 # grid size guessed
    python tools/pixel_clean.py in.png --px 16 --colors 24
    python tools/pixel_clean.py folder/                # every png in a folder
    python tools/pixel_clean.py grid.png --grid 2      # a 2x2 batch answer -> 4 tiles

Writes next to the input: <name>_px.png (true size) and <name>_px4.png (x4 preview).
Needs Pillow (pip install pillow).
"""
import argparse
import math
import sys
from collections import Counter
from pathlib import Path

from PIL import Image


def guess_px(im: Image.Image) -> float:
    """GPT's "pixel" size = the period of colour edges along rows and columns.

    Edges of a pixel grid land on multiples of the cell size. For each candidate n we
    find the best phase and count how many edges fall within +-1 of the grid; divisors
    of the true size score as well, so the largest n close to the best score wins.
    """
    g = im.convert("RGB")
    w, h = g.size
    px = g.load()
    edges = []
    for y in range(0, h, max(1, h // 96)):
        for x in range(1, w):
            if sum(abs(a - b) for a, b in zip(px[x, y], px[x - 1, y])) > 60:
                edges.append(x)
    for x in range(0, w, max(1, w // 96)):
        for y in range(1, h):
            if sum(abs(a - b) for a, b in zip(px[x, y], px[x, y - 1])) > 60:
                edges.append(y)
    if len(edges) < 50:
        return 8.0
    # GPT's grid is often fractional (12.8 px), so search periods in 0.1 steps. For each period the
    # edges are wrapped onto a circle; if they sit on a grid, their phases line up (Rayleigh test).
    step = max(1, len(edges) // 4000)
    sample = edges[::step]
    scores = {}
    for i in range(30, 481):
        n = i / 10
        c = sum(math.cos(2 * math.pi * e / n) for e in sample)
        s = sum(math.sin(2 * math.pi * e / n) for e in sample)
        scores[n] = math.hypot(c, s) / len(sample)
    best = max(scores.values())
    # Divisors of the true period score too; the largest period close to the best wins.
    return max(n for n, sc in scores.items() if sc >= 0.85 * best)


def remove_bg(im: Image.Image, tol: int) -> Image.Image:
    """Flood-fill from the four corners; everything close to the corner colour becomes transparent."""
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    seen = set()
    stack = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
    ref = [px[p] for p in stack]
    while stack:
        x, y = stack.pop()
        if (x, y) in seen or not (0 <= x < w and 0 <= y < h):
            continue
        seen.add((x, y))
        c = px[x, y]
        if min(sum(abs(a - b) for a, b in zip(c[:3], r[:3])) for r in ref) > tol:
            continue
        px[x, y] = (0, 0, 0, 0)
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    return im


def split_grid(path: Path, n: int) -> list[Path]:
    """ChatGPT answers the batch prompts with an n x n grid; cut it into tiles first."""
    im = Image.open(path).convert("RGBA")
    tw, th = im.width // n, im.height // n
    out = []
    for r in range(n):
        for c in range(n):
            tile = path.with_name(f"{path.stem}-{r * n + c + 1}.png")
            im.crop((c * tw, r * th, (c + 1) * tw, (r + 1) * th)).save(tile)
            out.append(tile)
    return out


def clean(path: Path, px: float | None, colors: int, tol: int, keep_bg: bool) -> None:
    im = Image.open(path).convert("RGBA")
    n = px or guess_px(im)
    w, h = max(1, round(im.width / n)), max(1, round(im.height / n))
    # BOX takes the average of each cell, which kills the soft anti-aliased edges.
    small = im.resize((w, h), Image.BOX)
    if not keep_bg:
        small = remove_bg(small, tol)
    alpha = small.getchannel("A").point(lambda a: 255 if a > 128 else 0)
    rgb = small.convert("RGB").quantize(colors=colors, method=Image.Quantize.MEDIANCUT).convert("RGB")
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    bbox = out.getbbox()
    if bbox:
        out = out.crop(bbox)
    stem = path.with_suffix("")
    out.save(f"{stem}_px.png")
    out.resize((out.width * 4, out.height * 4), Image.NEAREST).save(f"{stem}_px4.png")
    print(f"{path.name}: grid {n:g}px -> {out.width}x{out.height}, {colors} colours")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--px", type=float, help="size of one GPT 'pixel' in source pixels (guessed if omitted)")
    ap.add_argument("--colors", type=int, default=32)
    ap.add_argument("--tol", type=int, default=60, help="background colour tolerance")
    ap.add_argument("--keep-bg", action="store_true", help="for rooms and scenes")
    ap.add_argument("--grid", type=int, default=1, help="cut an N x N grid into tiles first (batch prompts give 2)")
    a = ap.parse_args()
    src = Path(a.src)
    files = sorted(p for p in src.glob("*.png") if not p.stem.endswith(("_px", "_px4")) and not p.stem[-2:-1] == "-") if src.is_dir() else [src]
    if not files:
        sys.exit("no png files")
    for f in files:
        for tile in split_grid(f, a.grid) if a.grid > 1 else [f]:
            clean(tile, a.px, a.colors, a.tol, a.keep_bg)


if __name__ == "__main__":
    main()
