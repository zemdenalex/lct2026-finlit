"""Clean up a ChatGPT "pixel art" image into a real pixel sprite.

GPT draws pixel art at ~1024 px with a wobbly grid, soft edges and hundreds of
near-identical colours. This snaps it back to a grid, cuts the palette and makes
the background transparent.

    python tools/pixel_clean.py in.png                 # grid size guessed
    python tools/pixel_clean.py in.png --px 16 --colors 24
    python tools/pixel_clean.py folder/                # every png in a folder

Writes next to the input: <name>_px.png (true size) and <name>_px4.png (x4 preview).
Needs Pillow (pip install pillow).
"""
import argparse
import sys
from collections import Counter
from pathlib import Path

from PIL import Image


def guess_px(im: Image.Image) -> int:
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
        return 8
    scores = {}
    for n in range(3, 49):
        hist = Counter(e % n for e in edges)
        scores[n] = max(hist[k] + hist[(k - 1) % n] + hist[(k + 1) % n] for k in range(n)) / len(edges)
        # a random grid of n would catch 3/n of the edges; only the excess counts
        scores[n] -= 3 / n
    best = max(scores.values())
    return max(n for n, s in scores.items() if s >= 0.85 * best)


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


def clean(path: Path, px: int | None, colors: int, tol: int, keep_bg: bool) -> None:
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
    print(f"{path.name}: grid {n}px -> {out.width}x{out.height}, {colors} colours")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--px", type=int, help="size of one GPT 'pixel' in source pixels (guessed if omitted)")
    ap.add_argument("--colors", type=int, default=32)
    ap.add_argument("--tol", type=int, default=60, help="background colour tolerance")
    ap.add_argument("--keep-bg", action="store_true", help="for rooms and scenes")
    a = ap.parse_args()
    src = Path(a.src)
    files = sorted(p for p in src.glob("*.png") if not p.stem.endswith(("_px", "_px4"))) if src.is_dir() else [src]
    if not files:
        sys.exit("no png files")
    for f in files:
        clean(f, a.px, a.colors, a.tol, a.keep_bg)


if __name__ == "__main__":
    main()
