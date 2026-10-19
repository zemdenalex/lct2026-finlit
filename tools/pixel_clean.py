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

    python tools/pixel_clean.py tile.png --hires --audit     # write nothing, print artefact counters

Background removal (remove_bg, 19.10 fix): flat-background core flood from the border (+1 px),
closed background holes cleared, light halo unmixed off the edge; nothing is ever painted over.
Tests: python -m pytest tools/test_pixel_clean.py
Needs Pillow, numpy, scipy.
"""
import argparse
import math
import sys
from collections import Counter
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage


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


RING = 3  # border band that seeds the background: the edge + 2 inset rings (GPT draws a thin frame)
FLAT_D = 15  # "exactly the background": L1 distance a flat GPT background stays within (noise +-3..5)


BG_BAND = 15  # how deep into the tile the background colour is sampled


def border_bg(rgb: np.ndarray, tol: int) -> np.ndarray:
    """The background colour: the dominant 4-bit bucket of a BG_BAND-px border band, refined to the median
    of the band pixels near it. The bucket centre alone is up to 8 per channel off (24 of the L1 tolerance).
    The band is deeper than RING because a tile cut from a grid often keeps a 3 px lighter separator line
    on some sides (F-22 v1-4, 19.10): in the outer 3 px that line is the majority, in 15 px it is not."""
    h, w = rgb.shape[:2]
    k = max(1, min(BG_BAND, h // 4, w // 4))
    band = np.zeros((h, w), bool)
    band[:k] = band[-k:] = True
    band[:, :k] = band[:, -k:] = True
    b = rgb[band]
    q = (b >> 4).astype(np.int64)
    keys = q[:, 0] * 256 + q[:, 1] * 16 + q[:, 2]
    vals, cnt = np.unique(keys, return_counts=True)
    k = int(vals[cnt.argmax()])
    ref = np.array([k // 256 * 16 + 8, k // 16 % 16 * 16 + 8, k % 16 * 16 + 8])
    close = b[np.abs(b - ref).sum(-1) <= tol // 2]
    return np.median(close, axis=0) if len(close) else ref.astype(float)


def _shift(m: np.ndarray, dy: int, dx: int, fill) -> np.ndarray:
    """m moved by (dy, dx): out[y, x] = m[y - dy, x - dx], `fill` where that falls outside."""
    out = np.full_like(m, fill)
    h, w = m.shape[:2]
    out[max(dy, 0):h + min(dy, 0), max(dx, 0):w + min(dx, 0)] = m[max(-dy, 0):h + min(-dy, 0), max(-dx, 0):w + min(-dx, 0)]
    return out


def halo_mask(rgb: np.ndarray, clear: np.ndarray, bg: np.ndarray, tol: int) -> np.ndarray:
    """Edge pixels that are mostly background: the soft rim GPT paints between the object and the cream.

    Such a pixel p is a mix bg + a * (q - bg) of the background and the object colour q just inside it.
    For each opaque pixel touching `clear` (8 directions, so rim corners are reached too) we take q two
    pixels further inward (the most object-like of the directions that face the background), estimate the
    mix a by projection and drop the pixel when 0 <= a < 0.5 (-0.15 for noise) and p really lies on that
    mix line (residual <= 1/4 of its own distance to the background: a grey ground shadow next to a blue
    object is a darkening, not a blue mix, and stays). A pixel lighter than the background (a < 0: a white
    sticker outline, a highlight) is not a mix and stays. Guards: q must differ clearly from the background
    (L1 >= 2 * tol), otherwise light objects (white sneakers, a cream wall) would be eroded; a dark
    outline projects to a >= 1 and is never touched. Known limit: a warm shadow next to a red object does
    look like a red mix, so at full resolution 1-2 px of such a shadow edge can go (invisible at that
    scale); on grid sprites the halo pass is off by default for that reason (see remove_bg).
    """
    rgb = rgb.astype(np.float64)
    opaque = ~clear
    best_q = np.zeros_like(rgb)
    best_s = np.full(clear.shape, -1.0)
    edge = np.zeros_like(clear)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (1, -1), (-1, 1), (-1, -1)):
        # neighbour on the background side is clear; the pixel 2 steps on the other side is opaque
        bg_side = _shift(clear, -dy, -dx, True)
        q = _shift(rgb, 2 * dy, 2 * dx, 0.0)
        q_ok = _shift(opaque, 2 * dy, 2 * dx, False)
        cand = opaque & bg_side
        edge |= cand
        s = np.abs(q - bg).sum(-1)
        take = cand & q_ok & (s > best_s)
        best_s[take] = s[take]
        best_q[take] = q[take]
    v = best_q - bg
    p = rgb - bg
    vv = (v * v).sum(-1)
    a = np.where(vv > 0, (p * v).sum(-1) / np.maximum(vv, 1e-9), 1.0)
    resid = np.abs(p - a[..., None] * v).sum(-1)
    return edge & (best_s >= 2 * tol) & (a > -0.15) & (a < 0.5) & (resid <= np.maximum(8, 0.25 * np.abs(p).sum(-1)))


def specks_mask(rgb: np.ndarray, clear: np.ndarray, bg: np.ndarray, tol: int) -> np.ndarray:
    """Light pixels left hanging on the contour: the white dots of 19.10.

    GPT often draws a 1 px white line outside the dark outline. Most of it is within `tol` and goes with the
    background, but in the steps of a diagonal outline single pixels of it survive. A pixel brighter than
    the background with >= 2 transparent 4-neighbours, or any light pixel (L1 <= 2 * tol from the
    background) with >= 3, is such a speck — unless one of its opaque 4-neighbours is itself brighter than
    the background (then it is part of a bright object)."""
    opaque = ~clear
    d = np.abs(rgb - bg).sum(-1)
    brighter = rgb.sum(-1) > bg.sum() + 10
    n4 = ((0, 1), (0, -1), (1, 0), (-1, 0))
    n_clear = sum(_shift(clear, dy, dx, True).astype(np.int8) for dy, dx in n4)
    # a speck hangs off a non-bright body (the dark outline); a corner of a bright mass (white sneaker,
    # steam, a white icon) has a bright opaque neighbour and stays
    bright_nb = sum((_shift(opaque & brighter, dy, dx, False)).astype(np.int8) for dy, dx in n4)
    return opaque & (bright_nb == 0) & (((n_clear >= 2) & brighter) | ((n_clear >= 3) & (d <= 2 * tol)))


SPRITE_SIDE = 256  # below this the image is a grid-snapped sprite: one pixel = one GPT "pixel"


def remove_bg(im: Image.Image, tol: int, *, core: int = 24, grow: int | None = None, holes: bool = True,
              halo: int | None = None, hole_mean: float = 12, hole_flat: float = 0.75) -> Image.Image:
    """Background off: what is connected to the border band and close to the border's background colour.

    1. Background colour = border_bg (dominant bucket of the border band, refined by the median).
    2. Outer background, two thresholds: the core is the 4-connected "L1 distance <= core" region touching
       the border band (GPT's background is flat: 95 % of border pixels are within 3-4); it then grows at
       most `grow` px into pixels within `tol` — that takes the noisy edge of the background, but a light
       ground patch or shadow (distance 25..60, drawn as part of the object) is no longer eaten half-way,
       which left ragged islands. Gaps open to the outside (between legs, under a handle) are part of it and become
       transparent. core >= tol gives the old single-threshold flood.
    3. Enclosed holes (`holes`): a component of the `tol` mask that does NOT touch the border — background
       seen through a closed loop (a collar, a leash handle, legs closed by the ground shadow). Cleared only
       when it is flat background: mean distance <= hole_mean and >= hole_flat of its pixels within FLAT_D.
       Light parts of the object (cream walls, a face, white sneakers) are shaded and fail this test
       (measured on the 19.10 batch: holes mean 7-9 / flat 0.84-0.88, object parts mean >= 18 / flat <= 0.56).
    4. Halo (`halo` passes): halo_mask — rim pixels that are more background than object; then specks_mask —
       light pixels left hanging on the contour (the remains of GPT's white outline).
    Nothing is ever filled with colour: pixels only go from opaque to transparent.

    grow defaults to 1: wider growth ate thin light structures (cage bars, P-04 19.10) — the rim towards a
    dark object is the halo pass's job. halo defaults by scale: 2 passes on full-resolution GPT tiles, 0 on a
    grid-snapped sprite (longest side < SPRITE_SIDE: grid mode, pet_anim) — downscale_mode already picked
    each cell's dominant colour, and a halo pass there bit whole cells out of a warm ground shadow next to a
    red object (the leash, 19.10).
    """
    a = np.array(im.convert("RGBA"))
    rgb = a[..., :3].astype(np.int32)
    h, w = rgb.shape[:2]
    sprite = max(h, w) < SPRITE_SIDE
    grow = 1 if grow is None else grow
    halo = (0 if sprite else 2) if halo is None else halo
    bg = border_bg(rgb, tol)
    d = np.abs(rgb - bg).sum(-1)
    near = d <= tol
    band = np.zeros((h, w), bool)
    band[:RING] = band[-RING:] = True
    band[:, :RING] = band[:, -RING:] = True
    tight = d <= min(core, tol)
    # the band itself goes where it is near the background (a separator line, a soft frame); the core
    # flood starts from it, so a background behind such a frame is still reached
    edge_bg = band & near
    clbl, _ = ndimage.label(tight)
    cseeds = np.unique(clbl[ndimage.binary_dilation(edge_bg) & tight])
    clear = np.isin(clbl, cseeds[cseeds > 0]) | edge_bg
    for _ in range(grow if core < tol else 0):
        clear |= ndimage.binary_dilation(clear) & near
    if holes:
        # judged on whole tol-components: the core mask breaks a shaded light surface into small flat
        # fragments that would pass the flatness test one by one
        lbl, n = ndimage.label(near)
        on_border = np.zeros(n + 1, bool)
        on_border[np.unique(lbl[band & near])] = True
        min_area = max(4, round(3e-5 * h * w))
        for i, sl in enumerate(ndimage.find_objects(lbl), 1):
            if sl is None or on_border[i]:
                continue
            m = lbl[sl] == i
            if int(m.sum()) < min_area:
                continue
            dd = d[sl][m]
            if dd.mean() <= hole_mean and (dd <= FLAT_D).mean() >= hole_flat:
                clear[sl] |= m
    clear |= a[..., 3] == 0
    for _ in range(halo):
        ring = halo_mask(rgb, clear, bg, tol)
        if not ring.any():
            break
        clear |= ring
    for _ in range(halo):
        dots = specks_mask(rgb, clear, bg, tol)
        if not dots.any():
            break
        clear |= dots
    a[clear] = 0
    return Image.fromarray(a, "RGBA")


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
    """A single pixel whose 4 neighbours agree on another colour is noise, not detail.

    Only opaque pixels are touched: a transparent pixel is a gap (between an arm and the body, inside a
    loop), and painting it with its neighbours' colour was the "filled gaps" artefact of grid mode.
    """
    px = im.load()
    w, h = im.size
    out = im.copy()
    op = out.load()
    has_alpha = im.mode == "RGBA"
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if has_alpha and px[x, y][3] == 0:
                continue
            n4 = [px[x - 1, y], px[x + 1, y], px[x, y - 1], px[x, y + 1]]
            c = Counter(n4).most_common(1)[0]
            if c[1] >= 3 and px[x, y] not in n4:
                op[x, y] = c[0]
    return out


def cut_grid(im: Image.Image, px: float | None, colors: int, tol: int, keep_bg: bool) -> tuple[Image.Image, float]:
    """Grid mode in memory: snap to the GPT grid, background off, palette cut, orphans dropped, trimmed."""
    im = im.convert("RGBA")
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
    return out, n


def clean(path: Path, px: float | None, colors: int, tol: int, keep_bg: bool) -> None:
    out, n = cut_grid(Image.open(path), px, colors, tol, keep_bg)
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
    a = np.array(im)
    labels, n = ndimage.label(a[:, :, 3] > 0)
    if n < 2:
        return im
    sizes = ndimage.sum(np.ones_like(labels), labels, range(1, n + 1))
    small = [i + 1 for i, sz in enumerate(sizes) if sz < keep * sizes.max()]
    a[np.isin(labels, small)] = 0
    return Image.fromarray(a)


def cut_hires(im: Image.Image, tol: int, keep_bg: bool, max_side: int) -> Image.Image:
    """Hires mode in memory: background off, strays dropped, trimmed, longest side <= max_side."""
    im = im.convert("RGBA")
    if not keep_bg:
        im = drop_strays(remove_bg(im, tol))
        bbox = im.getchannel("A").point(lambda a: 255 if a > 0 else 0).getbbox()
        if bbox:
            im = im.crop(bbox)
    if max(im.size) > max_side:
        k = max_side / max(im.size)
        im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    return im


def clean_hires(path: Path, tol: int, keep_bg: bool, max_side: int) -> None:
    """Background off, trimmed, full resolution kept (no grid snap, no palette cut)."""
    im = cut_hires(Image.open(path), tol, keep_bg, max_side)
    out = path.with_name(f"{path.stem}_hi.png")
    im.save(out, optimize=True)
    print(f"{path.name}: -> {out.name} {im.width}x{im.height}")


def audit(im: Image.Image, bg, tol: int = 60) -> dict:
    """Count cut-out artefacts in a result. Deliberately looser than remove_bg's own tests, so "after"
    is not zero by construction:

    singles  opaque pixels with >= 3 of 4 neighbours transparent (hanging dots, any colour);
    halo     opaque pixels touching transparency within 1.5 * tol (L1) of the background colour —
             light rim; legit light edges (white sneakers, cream walls) count too;
    holes    opaque pixels within 20 of the background inside near-background islands (<= tol) that are
             at least half "exactly background" — background left inside the object.
    `bg` is the background colour of the SOURCE (border_bg of the raw tile): the result is trimmed.
    """
    a = np.array(im.convert("RGBA"))
    op = a[..., 3] > 0
    rgb = a[..., :3].astype(np.int32)
    d = np.abs(rgb - np.asarray(bg, dtype=np.float64)).sum(-1)
    pad = np.pad(op, 1, constant_values=False)
    n_clear = sum((~pad[1 + dy:pad.shape[0] - 1 + dy, 1 + dx:pad.shape[1] - 1 + dx]).astype(int)
                  for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)))
    singles = int((op & (n_clear >= 3)).sum())
    halo = int((op & (n_clear >= 1) & (d <= 1.5 * tol)).sum())
    near = op & (d <= tol)
    lbl, n = ndimage.label(near)
    holes = 0
    for i, sl in enumerate(ndimage.find_objects(lbl), 1):
        m = lbl[sl] == i
        if int(m.sum()) < 4:
            continue
        flat = d[sl][m] <= 20
        if flat.mean() >= 0.5:
            holes += int(flat.sum())
    return {"opaque": int(op.sum()), "singles": singles, "halo": halo, "holes": holes}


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
    ap.add_argument("--audit", action="store_true",
                    help="write no results: print artefact counters (singles, halo, holes) of each tile "
                         "(--grid/--cols still save the cut tiles, as without --audit)")
    a = ap.parse_args()
    src = Path(a.src)
    files = sorted(p for p in src.glob("*.png") if not p.stem.endswith(("_px", "_px4", "_hi")) and not p.stem[-2:-1] == "-") if src.is_dir() else [src]
    if not files:
        sys.exit("no png files")
    for f in files:
        split = a.grid > 1 or (a.cols or 1) > 1
        for tile in split_grid(f, a.grid, a.cols) if split else [f]:
            if a.audit:
                src_im = Image.open(tile).convert("RGBA")
                bg = border_bg(np.array(src_im)[..., :3].astype(np.int32), a.tol)
                res = cut_hires(src_im, a.tol, a.keep_bg, a.max) if a.hires else                     cut_grid(src_im, a.px, a.colors, a.tol, a.keep_bg)[0]
                print(tile.name, audit(res, bg, a.tol))
            elif a.hires:
                clean_hires(tile, a.tol, a.keep_bg, a.max)
            else:
                clean(tile, a.px, a.colors, a.tol, a.keep_bg)


if __name__ == "__main__":
    main()
