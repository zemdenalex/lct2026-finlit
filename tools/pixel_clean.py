"""Clean up a ChatGPT "pixel art" image into a real pixel sprite.

GPT draws pixel art at ~1024 px with a wobbly grid, soft edges and hundreds of
near-identical colours. This snaps it back to a grid, cuts the palette and makes
the background transparent.

    python tools/pixel_clean.py in.png                 # grid size guessed
    python tools/pixel_clean.py in.png --px 16 --colors 24
    python tools/pixel_clean.py folder/                # every png in a folder
    python tools/pixel_clean.py grid.png --grid 2      # a 2x2 batch answer -> 4 tiles
    python tools/pixel_clean.py grid.png --grid 2 --hires          # keep the resolution (see below)
    python tools/pixel_clean.py pair.png --grid 1 --cols 2 --hires --keep-bg   # two rooms side by side

--hires keeps GPT's resolution instead of snapping to the true grid: the grid-snapped sprite is ~60 px
wide and turns into big squares when shown at phone size, which the team found hard on children's eyes
(28.09). Output: <name>_hi.png — background removed (unless --keep-bg), trimmed, longest side <= --max.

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
    runs = []
    for y in range(0, h, max(1, h // 96)):
        last = 0
        for x in range(1, w):
            if sum(abs(a - b) for a, b in zip(px[x, y], px[x - 1, y])) > 60:
                edges.append(x)
                if x - last >= 3:
                    runs.append(x - last)
                last = x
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
    # Multiples and divisors of the true period score high too (harmonics). Break the tie with the
    # runs of one colour: a run spans a whole number of cells, so the short common runs ~ one cell.
    good = [n for n, sc in scores.items() if sc >= 0.8 * best]
    if not runs:
        return max(good)
    runs.sort()
    cell = runs[len(runs) // 5]
    return min(good, key=lambda n: abs(n - cell) / n)


def remove_bg(im: Image.Image, tol: int) -> Image.Image:
    """Flood-fill the background from the whole border, seeded by the border's dominant colour.

    GPT often draws a thin frame around each tile, so starting from the four corners alone misses
    the background inside it. Border pixels near the dominant border colour are the seeds.
    """
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    border = [(x, y) for x in range(w) for y in (0, h - 1)] + [(x, y) for y in range(h) for x in (0, w - 1)]
    for inset in (1, 2):
        border += [(x, y) for x in range(inset, w - inset) for y in (inset, h - 1 - inset)]
        border += [(x, y) for y in range(inset, h - inset) for x in (inset, w - 1 - inset)]
    ref = Counter((px[p][0] >> 4, px[p][1] >> 4, px[p][2] >> 4) for p in border).most_common(1)[0][0]
    ref = tuple(v * 16 + 8 for v in ref)
    near = lambda c: sum(abs(a - b) for a, b in zip(c[:3], ref)) <= tol
    seen = set()
    stack = [p for p in border if near(px[p])]
    while stack:
        x, y = stack.pop()
        if (x, y) in seen or not (0 <= x < w and 0 <= y < h):
            continue
        seen.add((x, y))
        if not near(px[x, y]):
            continue
        px[x, y] = (0, 0, 0, 0)
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    return im


def split_grid(path: Path, n: int, cols: int | None = None) -> list[Path]:
    """ChatGPT answers the batch prompts with an n x n grid; cut it into tiles first.

    `cols` overrides the column count for non-square answers (two rooms side by side: n=1, cols=2).
    """
    im = Image.open(path).convert("RGBA")
    nc = cols or n
    tw, th = im.width // nc, im.height // n
    out = []
    for r in range(n):
        for c in range(nc):
            tile = path.with_name(f"{path.stem}-{r * nc + c + 1}.png")
            # a 3% inset drops the thin frame GPT draws between tiles
            ix, iy = int(tw * 0.03), int(th * 0.03)
            im.crop((c * tw + ix, r * th + iy, (c + 1) * tw - ix, (r + 1) * th - iy)).save(tile)
            out.append(tile)
    return out


def downscale_mode(im: Image.Image, n: float) -> Image.Image:
    """One output pixel per grid cell, taking the cell's DOMINANT colour.

    Averaging (BOX) invents in-between colours from GPT's soft edges; the dominant colour of the
    cell's centre is what the "pixel" was meant to be. Colours are bucketed to 5 bits per channel
    so near-identical noise votes together.
    """
    w, h = max(1, round(im.width / n)), max(1, round(im.height / n))
    src = im.convert("RGBA")
    out = Image.new("RGBA", (w, h))
    op = out.load()
    for gy in range(h):
        for gx in range(w):
            # sample the inner 60% of the cell to stay away from blurred borders
            x0, x1 = gx * n + n * 0.2, gx * n + n * 0.8
            y0, y1 = gy * n + n * 0.2, gy * n + n * 0.8
            box = (int(x0), int(y0), max(int(x0) + 1, int(x1)), max(int(y0) + 1, int(y1)))
            votes = Counter()
            full = {}
            for c in src.crop(box).getdata():
                k = (c[0] >> 3, c[1] >> 3, c[2] >> 3, c[3] >> 7)
                votes[k] += 1
                full.setdefault(k, c)
            op[gx, gy] = full[votes.most_common(1)[0][0]]
    return out


def drop_orphans(im: Image.Image) -> Image.Image:
    """A single pixel whose 4 neighbours agree on another colour is noise, not detail."""
    px = im.load()
    w, h = im.size
    out = im.copy()
    op = out.load()
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            n4 = [px[x - 1, y], px[x + 1, y], px[x, y - 1], px[x, y + 1]]
            c = Counter(n4).most_common(1)[0]
            if c[1] >= 3 and px[x, y] not in n4:
                op[x, y] = c[0]
    return out


def clean(path: Path, px: float | None, colors: int, tol: int, keep_bg: bool) -> None:
    im = Image.open(path).convert("RGBA")
    n = px or guess_px(im)
    small = downscale_mode(im, n)
    if not keep_bg:
        small = remove_bg(small, tol)
    alpha = small.getchannel("A").point(lambda a: 255 if a > 128 else 0)
    rgb = small.convert("RGB").quantize(colors=colors, method=Image.Quantize.MEDIANCUT,
                                        dither=Image.Dither.NONE).convert("RGB")
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    out = drop_orphans(out)
    bbox = out.getbbox()
    if bbox:
        out = out.crop(bbox)
    stem = path.with_suffix("")
    out.save(f"{stem}_px.png")
    out.resize((out.width * 4, out.height * 4), Image.NEAREST).save(f"{stem}_px4.png")
    ncol = len({c for c in out.getdata() if c[3]})
    print(f"{path.name}: grid {n:g}px -> {out.width}x{out.height}, {ncol} colours")


def drop_strays(im: Image.Image, keep: float = 0.08) -> Image.Image:
    """Erase opaque islands smaller than `keep` x the largest one.

    A grid cell of a GPT batch answer often catches the tip of the neighbouring tile (a spire, a roof
    edge) at its border; the trim would then keep that sliver and shrink the real sprite.
    """
    import numpy as np
    from scipy import ndimage

    a = np.array(im)
    labels, n = ndimage.label(a[:, :, 3] > 0)
    if n < 2:
        return im
    sizes = ndimage.sum(np.ones_like(labels), labels, range(1, n + 1))
    small = [i + 1 for i, sz in enumerate(sizes) if sz < keep * sizes.max()]
    a[np.isin(labels, small)] = 0
    return Image.fromarray(a)


def clean_hires(path: Path, tol: int, keep_bg: bool, max_side: int) -> None:
    """Background off, trimmed, full resolution kept (no grid snap, no palette cut)."""
    im = Image.open(path).convert("RGBA")
    if not keep_bg:
        im = drop_strays(remove_bg(im, tol))
        bbox = im.getchannel("A").point(lambda a: 255 if a > 0 else 0).getbbox()
        if bbox:
            im = im.crop(bbox)
    if max(im.size) > max_side:
        k = max_side / max(im.size)
        im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    out = path.with_name(f"{path.stem}_hi.png")
    im.save(out, optimize=True)
    print(f"{path.name}: -> {out.name} {im.width}x{im.height}")


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("--px", type=float, help="size of one GPT 'pixel' in source pixels (guessed if omitted)")
    ap.add_argument("--colors", type=int, default=32)
    ap.add_argument("--tol", type=int, default=60, help="background colour tolerance")
    ap.add_argument("--keep-bg", action="store_true", help="for rooms and scenes")
    ap.add_argument("--grid", type=int, default=1, help="cut an N x N grid into tiles first (batch prompts give 2)")
    ap.add_argument("--cols", type=int, help="columns when the grid is not square (rows = --grid)")
    ap.add_argument("--hires", action="store_true", help="keep resolution: no grid snap, no palette cut")
    ap.add_argument("--max", type=int, default=512, help="--hires: longest side of the output")
    a = ap.parse_args()
    src = Path(a.src)
    files = sorted(p for p in src.glob("*.png") if not p.stem.endswith(("_px", "_px4", "_hi")) and not p.stem[-2:-1] == "-") if src.is_dir() else [src]
    if not files:
        sys.exit("no png files")
    for f in files:
        split = a.grid > 1 or (a.cols or 1) > 1
        for tile in split_grid(f, a.grid, a.cols) if split else [f]:
            if a.hires:
                clean_hires(tile, a.tol, a.keep_bg, a.max)
            else:
                clean(tile, a.px, a.colors, a.tol, a.keep_bg)


if __name__ == "__main__":
    main()
