"""Cut every uploaded sheet into tiles or frames, clean them the way the game's art is cleaned, measure them.

    python -I cut_measure_b.py <downloads root> <pixel_clean.py> <prompts_b.json> <out dir> [--selftest]

Cutting
  grid   2x2 answer: cut at the most background-like line in the middle 35-65 % (sheets are 1536x1024 too)
  strip  F-12…F-19: one row of N frames, frames found by background columns between them
  sheet  P-16…P-23: four rows of 4/4/3/4 frames, rows by background rows, frames by background columns
Cleaning ("as we do it": pixel_clean --hires) = pc.remove_bg + drop_strays + trim, full resolution, no grid snap and
no palette cut. pc = the <pixel_clean.py> given on the command line, loaded by its path (no copy of the algorithm here:
until 19.10 a copy of the old flood fill lived here and the 19.10 fix of pixel_clean did not reach these cuts).
Scenes (views from the window) keep the background. Originals are never written.

Writes <downloads root>/_tiles/<tag>/<file#>-<n>.png (raw), *_cut.png (cleaned), *_wall.png (wall cut-out),
<out dir>/metrics_b.json, <out dir>/sheets/<tag>.png (contact sheet for the eye pass).
"""
from __future__ import annotations

import importlib.util
import json
import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage

REF_BG = (0xEF, 0xE9, 0xDF)
FONT = ImageFont.truetype('C:/Windows/Fonts/arial.ttf', 14)
FONT_B = ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', 18)
IMG_EXT = ('.png', '.jpg', '.jpeg', '.webp')


# ---------- measurements (tested by --selftest) ----------

def natural_k(rgba: np.ndarray, kmax: int = 32, tol: float = 0.002) -> int:
    """Largest k with a k x k single-colour block grid (assets-audit/build_assets_page.py natural_k)."""
    a = rgba.copy()
    a[a[..., 3] == 0] = 0
    h, w = a.shape[:2]
    if h < 2 or w < 2:
        return 1
    v = np.ascontiguousarray(a).view(np.uint32).reshape(h, w)
    bx = (v[:, 1:] != v[:, :-1]).sum(axis=0)
    by = (v[1:, :] != v[:-1, :]).sum(axis=1)
    xs, ys, n = np.arange(1, w), np.arange(1, h), float(w * h)
    best = 1
    for k in range(2, min(kmax, w, h) + 1):
        ox = min(int(bx[xs % k != o].sum()) for o in range(k))
        oy = min(int(by[ys % k != o].sum()) for o in range(k))
        if (ox + oy) / n <= tol:
            best = k
    return best


def grid_period(rgb: np.ndarray) -> tuple[float, float]:
    """(period, strength) of the colour-edge grid, the same Rayleigh test as pixel_clean.guess_px.

    strength = phase coherence of all edges at the best period, 0..1: ~1 crisp pixel grid, < ~0.3 no grid (smooth
    or painterly), so the period is meaningless there.
    """
    a = rgb.astype(np.int32)
    h, w = a.shape[:2]
    if h < 16 or w < 16:
        return 0.0, 0.0
    ys = np.arange(0, h, max(1, h // 96))
    xs = np.arange(0, w, max(1, w // 96))
    dx = np.abs(a[ys, 1:] - a[ys, :-1]).sum(axis=2) > 60
    dy = np.abs(a[1:, xs] - a[:-1, xs]).sum(axis=2) > 60
    e = np.concatenate([np.nonzero(dx)[1] + 1, np.nonzero(dy)[0] + 1]).astype(np.float64)
    if len(e) < 50:
        return 0.0, 0.0
    e = e[:: max(1, len(e) // 4000)]
    ns = np.arange(30, 481) / 10.0
    ph = 2 * np.pi * e[None, :] / ns[:, None]
    sc = np.hypot(np.cos(ph).sum(axis=1), np.sin(ph).sum(axis=1)) / len(e)
    best = sc.max()
    good = ns[sc >= 0.8 * best]
    # runs of one colour along rows: a run spans whole cells, short common runs ~ one cell (as in guess_px)
    runs = []
    for y in ys[:: max(1, len(ys) // 48)]:
        xe = np.nonzero(np.abs(a[y, 1:] - a[y, :-1]).sum(axis=1) > 60)[0] + 1
        d = np.diff(np.concatenate([[0], xe]))
        runs.extend(d[d >= 3].tolist())
    if runs:
        runs.sort()
        cell = runs[len(runs) // 5]
        n = float(min(good, key=lambda g: abs(g - cell) / g))
    else:
        n = float(good.max())
    return n, float(sc[int(round(n * 10)) - 30])


def edge_angles(mask: np.ndarray) -> tuple[float | None, float | None]:
    """Angles (deg) of the left and right lower edges of an isometric footprint, from the bottom profile.

    For each column the lowest opaque row; Theil-Sen-like median slope over the 12-42 % and 58-88 % of the width.
    An exact 2:1 iso footprint gives 26.57 deg on both sides.
    """
    h, w = mask.shape
    cols = np.nonzero(mask.any(axis=0))[0]
    if len(cols) < 20:
        return None, None
    x0, x1 = cols.min(), cols.max()
    W = x1 - x0 + 1
    bottom = np.array([h - 1 - np.argmax(mask[::-1, x]) if mask[:, x].any() else -1 for x in range(w)])

    def side(lo: float, hi: float) -> float | None:
        xs = np.arange(int(x0 + lo * W), int(x0 + hi * W))
        xs = xs[bottom[xs] >= 0]
        if len(xs) < 8:
            return None
        ys = bottom[xs].astype(float)
        idx = np.arange(len(xs))
        i, j = idx[: len(xs) // 2], idx[len(xs) // 2:]
        m = min(len(i), len(j))
        sl = (ys[j[:m]] - ys[i[:m]]) / (xs[j[:m]] - xs[i[:m]])
        return float(math.degrees(math.atan(abs(np.median(sl)))))

    return side(0.12, 0.42), side(0.58, 0.88)


def selftest() -> int:
    rng = np.random.default_rng(7)
    ok = True

    def blocks(k: int, bw: int, bh: int) -> np.ndarray:
        s = rng.integers(0, 255, size=(bh, bw, 4), dtype=np.uint8)
        s[..., 3] = 255
        return np.ascontiguousarray(s.repeat(k, 0).repeat(k, 1))

    checks = []
    checks.append(('natural_k 4x4 blocks', natural_k(blocks(4, 30, 30)), 4))
    checks.append(('natural_k 3x3 blocks', natural_k(blocks(3, 30, 30)), 3))
    noise = np.ascontiguousarray(rng.integers(0, 255, size=(80, 80, 4), dtype=np.uint8))
    noise[..., 3] = 255
    checks.append(('natural_k noise (negative control)', natural_k(noise), 1))
    for k in (4, 8, 12.8):
        small = rng.integers(0, 4, size=(40, 40)) * 60
        img = Image.fromarray(np.stack([small] * 3, -1).astype(np.uint8)).resize((round(40 * k),) * 2, Image.NEAREST)
        n, s = grid_period(np.asarray(img))
        print(f'     grid_period nearest x{k}: period {n:.1f}, strength {s:.2f}')
        checks.append((f'grid_period nearest x{k} (within 5 %, strength > 0.5)', k if s > 0.5 and abs(n - k) <= 0.05 * k else n, k))
    sm = Image.fromarray(np.stack([rng.integers(0, 4, size=(40, 40)) * 60] * 3, -1).astype(np.uint8)).resize((480, 480), Image.BICUBIC)
    sm = sm.filter(__import__('PIL.ImageFilter', fromlist=['GaussianBlur']).GaussianBlur(4))
    _, s = grid_period(np.asarray(sm))
    checks.append(('grid_period blurred (negative): strength < 0.5', s < 0.5, True))
    m = np.zeros((200, 400), bool)
    yy, xx = np.mgrid[0:200, 0:400]
    m[(np.abs(xx - 200) / 2 + np.abs(yy - 100)) <= 100] = True  # 2:1 diamond
    l, r = edge_angles(m)
    checks.append(('edge_angles 2:1 diamond ~26.6', l is not None and abs(l - 26.57) < 1.5 and abs(r - 26.57) < 1.5, True))
    m2 = np.zeros((400, 400), bool)
    m2[(np.abs(xx[:1].repeat(400, 0)[:, :400] - 200) + np.abs(np.mgrid[0:400, 0:400][0] - 200)) <= 200] = True  # 45 deg
    l2, r2 = edge_angles(m2)
    checks.append(('edge_angles 1:1 diamond ~45 (negative)', l2 is not None and abs(l2 - 45) < 2, True))
    for name, got, want in checks:
        good = got == want
        ok &= good
        print(f"{'OK  ' if good else 'FAIL'} {name}: got {got} want {want}")
    return 0 if ok else 1


# ---------- cutting ----------

def dominant_border(a: np.ndarray) -> tuple[int, int, int]:
    b = np.concatenate([a[:3].reshape(-1, 3), a[-3:].reshape(-1, 3), a[:, :3].reshape(-1, 3), a[:, -3:].reshape(-1, 3)])
    q = (b >> 4).astype(np.int32)
    keys = q[:, 0] * 256 + q[:, 1] * 16 + q[:, 2]
    vals, cnt = np.unique(keys, return_counts=True)
    k = vals[cnt.argmax()]
    return (int(k // 256) * 16 + 8, int(k // 16 % 16) * 16 + 8, int(k % 16) * 16 + 8)


def bgmask(a: np.ndarray, bg: tuple[int, int, int], tol: int = 40) -> np.ndarray:
    return np.abs(a.astype(np.int32) - np.array(bg)).sum(axis=2) <= tol


def gutter(a: np.ndarray, axis: int, bg: tuple[int, int, int]) -> int:
    near = bgmask(a, bg, 60)
    frac = near.mean(axis=1 - axis)
    n = a.shape[axis]
    lo, hi = int(n * 0.35), int(n * 0.65)
    seg = frac[lo:hi]
    best = seg.max()
    if best < 0.9:
        return n // 2
    idx = np.where(seg >= best - 0.002)[0] + lo
    runs, start = [], idx[0]
    for i, j in zip(idx, idx[1:].tolist() + [None]):
        if j is None or j != i + 1:
            runs.append((start, i))
            if j is not None:
                start = j
    s, e = max(runs, key=lambda r: (r[1] - r[0], -abs((r[0] + r[1]) / 2 - n / 2)))
    return (s + e) // 2


def segments(profile: np.ndarray, min_gap: int, min_len: int) -> list[tuple[int, int]]:
    """Runs of True in a 1-D occupancy profile; gaps shorter than min_gap merged, runs shorter than min_len dropped."""
    idx = np.nonzero(profile)[0]
    if not len(idx):
        return []
    runs, s, p = [], idx[0], idx[0]
    for i in idx[1:]:
        if i - p > min_gap:
            runs.append((s, p))
            s = i
        p = i
    runs.append((s, p))
    return [(a, b + 1) for a, b in runs if b - a + 1 >= min_len]


def cut_grid(im: Image.Image) -> list[tuple[Image.Image, tuple[int, int, int, int]]]:
    a = np.asarray(im)
    bg = dominant_border(a)
    gx, gy = gutter(a, 1, bg), gutter(a, 0, bg)
    boxes = [(0, 0, gx, gy), (gx, 0, im.width, gy), (0, gy, gx, im.height), (gx, gy, im.width, im.height)]
    return [(im.crop(b), b) for b in boxes]


def cut_frames(im: Image.Image, rows_expected: int) -> list[list[tuple[Image.Image, tuple[int, int, int, int]]]]:
    a = np.asarray(im)
    bg = dominant_border(a)
    obj = ~bgmask(a, bg, 40)
    obj = ndimage.binary_opening(obj, iterations=2)
    H, W = obj.shape
    if rows_expected > 1:
        rows = segments(obj.mean(axis=1) > 0.004, max(3, H // 100), H // 25)
    else:
        rows = [(0, H)]
    out = []
    for y0, y1 in rows:
        band = obj[y0:y1]
        cols = segments(band.mean(axis=0) > 0.01, max(3, W // 150), W // 60)
        fr = []
        for x0, x1 in cols:
            ys = np.nonzero(band[:, x0:x1].any(axis=1))[0]
            fy0, fy1 = y0 + ys.min(), y0 + ys.max() + 1
            pad = 6
            box = (max(0, x0 - pad), max(0, fy0 - pad), min(W, x1 + pad), min(H, fy1 + pad))
            fr.append((im.crop(box), box))
        out.append(fr)
    return out


# ---------- per tile ----------

def measure_tile(pc, tile: Image.Image, scene: bool, tol: int, img_size: tuple[int, int] | None = None,
                 box: tuple[int, int, int, int] | None = None) -> tuple[dict, Image.Image | None]:
    a = np.asarray(tile.convert('RGB'))
    bg = dominant_border(a)
    border = np.concatenate([a[:4].reshape(-1, 3), a[-4:].reshape(-1, 3), a[:, :4].reshape(-1, 3), a[:, -4:].reshape(-1, 3)])
    m = {'w': tile.width, 'h': tile.height,
         'bg': 'n/a (сцена)' if scene else '#%02x%02x%02x' % bg,
         'bg_ok': None if scene else round(float((np.abs(border.astype(np.int32) - np.array(bg)).sum(axis=1) <= 24).mean()), 3),
         'bg_ref_dist': None if scene else int(sum(abs(x - y) for x, y in zip(bg, REF_BG)))}
    if scene:
        cut = tile.convert('RGBA')
        sides: list[str] = []
    else:
        rgba = pc.drop_strays(pc.remove_bg(tile, tol))
        al = np.asarray(rgba)[..., 3]
        ys, xs = np.where(al > 0)
        if len(xs) == 0:
            m.update({'obj': [0, 0], 'edge_cut': ['пусто'], 'colors': 0, 'colors5': 0, 'k': 0, 'px': 0, 'grid': 0, 'px_spread': None})
            return m, None
        x0, x1, y0, y1 = int(xs.min()), int(xs.max()), int(ys.min()), int(ys.max())
        h, w = al.shape
        if box is not None and img_size is not None:  # frames: cut = touching the whole image edge
            gx0, gy0 = box[0] + x0, box[1] + y0
            gx1, gy1 = box[0] + x1, box[1] + y1
            W, H = img_size
            sides = [s for s, hit in (('верх', gy0 <= 3), ('низ', gy1 >= H - 4), ('лево', gx0 <= 3), ('право', gx1 >= W - 4)) if hit]
        else:
            # a touch counts as a cut only if >= 12 opaque px lie in the 3-px band along that side
            # (a stray leaf tip touching the edge is not a cut-off object)
            op = al > 0
            runs = {'верх': op[:3].any(axis=0).sum(), 'низ': op[-3:].any(axis=0).sum(),
                    'лево': op[:, :3].any(axis=1).sum(), 'право': op[:, -3:].any(axis=1).sum()}
            sides = [s for s, n in runs.items() if n >= 12]
        cut = rgba.crop((x0, y0, x1 + 1, y1 + 1))
    c = np.asarray(cut)
    vis = c[c[..., 3] > 0]
    m['obj'] = [cut.width, cut.height]
    m['edge_cut'] = sides
    m['colors'] = int(len(np.unique(np.ascontiguousarray(vis).view(np.uint32))))
    m['colors5'] = int(len(np.unique(((vis[:, :3] >> 3).astype(np.int32) * np.array([1024, 32, 1])).sum(axis=1))))
    m['k'] = natural_k(np.ascontiguousarray(c))
    rgb_obj = np.asarray(tile.convert('RGB'))
    if not scene:
        rgb_obj = rgb_obj[y0:y1 + 1, x0:x1 + 1]
    n, s = grid_period(rgb_obj)
    m['px'], m['grid'] = round(n, 1), round(s, 2)
    # mixed pixel size inside one picture: period of the four quadrants of the object
    hh, ww = rgb_obj.shape[:2]
    qs = []
    if hh >= 128 and ww >= 128:
        for q in (rgb_obj[: hh // 2, : ww // 2], rgb_obj[: hh // 2, ww // 2:], rgb_obj[hh // 2:, : ww // 2], rgb_obj[hh // 2:, ww // 2:]):
            qn, qsx = grid_period(q)
            if qsx >= 0.3:
                qs.append(round(qn, 1))
    m['px_spread'] = [min(qs), max(qs)] if len(qs) >= 2 else None
    return m, cut


def wall_cutout(cut: Image.Image) -> tuple[Image.Image | None, str]:
    """Keep the wall face: drop colours that live only in the bottom (floor strip) and thin side posts.

    Colours are bucketed to 12 clusters; a cluster is 'wall' if it covers >= 2 % of the upper 55 % of the object.
    Pixels of non-wall clusters enclosed by wall are kept (hole fill), the largest component wins.
    """
    a = np.asarray(cut)
    al = a[..., 3] > 0
    if al.sum() < 200:
        return None, 'пусто'
    q = cut.convert('RGB').quantize(colors=12, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    lab = np.asarray(q)
    h, w = lab.shape
    top = al.copy()
    top[int(h * 0.55):] = False
    wall_ids = [i for i in range(12) if ((lab == i) & top).sum() >= 0.02 * max(1, top.sum())]
    keep = np.isin(lab, wall_ids) & al
    # side posts: a cluster whose pixels sit only in the outer 10 % columns
    for i in wall_ids:
        xs = np.nonzero(((lab == i) & al).any(axis=0))[0]
        if len(xs) and (xs.max() < w * 0.12 or xs.min() > w * 0.88):
            keep &= lab != i
    keep = ndimage.binary_opening(keep, iterations=1)
    lbl, n = ndimage.label(keep)
    if n == 0:
        return None, 'пусто'
    sizes = ndimage.sum(np.ones_like(lbl), lbl, range(1, n + 1))
    keep = ndimage.binary_fill_holes(lbl == (int(np.argmax(sizes)) + 1))
    share = float(keep.sum() / al.sum())
    out = a.copy()
    out[~keep] = 0
    im = Image.fromarray(out)
    bb = im.getbbox()
    return (im.crop(bb) if bb else None), f'оставлено {share:.0%} пикселей'


# ---------- layout per tag ----------

def layout(tag: str, prompt: dict) -> tuple[str, list[int]]:
    pic = prompt.get('picture', '')
    m = re.search(r'strip of exactly (\d+) frames', pic)
    if m:
        return 'strip', [int(m.group(1))]
    if 'four horizontal strips' in pic:
        return 'sheet', [4, 4, 3, 4]
    return 'grid', [2, 2]


# full-frame pictures where remove_bg eats the walls (first run: border background share 0.12-0.5)
SCENE_TAGS = {'H-20', 'H-21', 'H-22', 'H-29', 'H-30', 'H-31', 'H-32'}


def is_scene(tag: str, prompt: dict) -> bool:
    if tag in SCENE_TAGS:
        return True
    p = prompt.get('picture', '').lower()
    return ('view seen through the window' in p and 'full rectangle' in p) or 'a full rectangle' in p


import re  # noqa: E402


def checker(w: int, h: int, s: int = 10) -> Image.Image:
    im = Image.new('RGB', (w, h), (236, 236, 236))
    d = ImageDraw.Draw(im)
    for y in range(0, h, s):
        for x in range(0, w, s):
            if (x // s + y // s) % 2:
                d.rectangle((x, y, x + s - 1, y + s - 1), fill=(214, 214, 214))
    return im


def contact(tag: str, title: str, rows: list[tuple[str, list[dict], list[Image.Image | None]]], game_px: int) -> Image.Image:
    per = max(len(r[1]) for r in rows)
    cell = 230 if per <= 4 else 150
    pad, head, foot = 8, 30, 64
    W = pad + per * (cell + pad)
    H = head + len(rows) * (cell + foot + pad)
    img = Image.new('RGB', (W, H), (250, 250, 248))
    d = ImageDraw.Draw(img)
    d.text((pad, 5), f'{tag}  {title}'[: int(W / 9)], font=FONT_B, fill=(20, 20, 20))
    y = head
    for label, ms, cuts in rows:
        for i, (m, c) in enumerate(zip(ms, cuts)):
            x = pad + i * (cell + pad)
            box = checker(cell, cell)
            if c is not None:
                k = min((cell - 6) / c.width, (cell - 6) / c.height)
                t = c.resize((max(1, round(c.width * k)), max(1, round(c.height * k))), Image.LANCZOS)
                box.paste(t, ((cell - t.width) // 2, (cell - t.height) // 2), t)
                # in-game size in the corner (the prompts' own acceptance: readable at that size)
                g = min(game_px / c.width, game_px / c.height)
                gt = c.resize((max(1, round(c.width * g)), max(1, round(c.height * g))), Image.LANCZOS)
                bx = Image.new('RGB', (gt.width + 4, gt.height + 4), (255, 255, 255))
                bx.paste(gt, (2, 2), gt)
                box.paste(bx, (cell - bx.width, cell - bx.height))
            img.paste(box, (x, y))
            col = (170, 30, 30) if m.get('edge_cut') else (40, 40, 40)
            d.text((x, y + cell + 1), f"{m['id']}  {m['obj'][0]}x{m['obj'][1]}", font=FONT_B if cell > 200 else FONT, fill=(20, 20, 20))
            d.text((x, y + cell + 22), f"px {m.get('px')} g{m.get('grid')} c5 {m.get('colors5')}", font=FONT, fill=(50, 50, 50))
            d.text((x, y + cell + 40), f"срез {','.join(m.get('edge_cut') or []) or 'нет'} фон {m.get('bg_ok')}", font=FONT, fill=col)
        y += cell + foot + pad
    return img


GAME_PX = {'icon': 48, 'item': 64, 'sprite': 64, 'building': 96, 'room': 200}


def size_info(tag: str) -> tuple[str, int, str]:
    """(size_class, logical dp of the long side, where the number comes from).

    Numbers come from ref/final/art-assets-master.md (file px / N of the slot's current asset) and the current
    assets (hud_*@3x 72 px = 24 dp, finni-a1_sheet frame 64 px tall); 'оценка' = no slot yet, taken from the prompt
    or the nearest neighbour slot. City and room are drawn through a camera, so on screen they can be scaled.
    """
    p, n = tag[0], int(tag[2:])
    A = 'art-assets-master'
    if p == 'C':
        if n <= 12:
            return 'building', 96, f'{A}: здания стадий 96 (home-village 96×77)'
        dec = {13: (40, 'city_tree 35×40'), 14: (40, 'city_bench 40×32'), 15: (55, 'city_fountain 55×55'),
               16: (56, 'city_busstop 56×51'), 17: (38, 'city_kiosk 37×38'), 18: (44, 'city_flowerbed 44×37'),
               19: (26, 'куст в коде 26×17'), 20: (17, 'bushSmall в коде 17×12'), 21: (26, 'оценка, как куст'),
               22: (26, 'оценка, забор в коде'), 23: (26, 'оценка, забор в коде')}
        if n in dec:
            return 'item', dec[n][0], f'{A}: {dec[n][1]}'
        return 'building', 96, 'оценка: как здания стадий 96'
    if p == 'W':
        return 'item', 64, f'{A}: work_* 64'
    if p == 'H':
        if n <= 19:
            return 'item', 64, f'{A}: food_* 64'
        if n in (23, 24, 25, 26, 27, 28, 32, 33, 34, 73) or 74 <= n <= 79:
            return 'room', 120, 'оценка: окно в комнате 368 dp'
        furn = {47: (92, f'{A}: room_bed_village 92×73'), 48: (64, f'{A}: room_desk_village 63×58'),
                49: (49, f'{A}: room_armchair 39×49'), 50: (62, f'{A}: dresser 47×62'), 51: (48, 'оценка, полка 1×1'),
                52: (96, f'{A}: decor_rug 96×54'), 53: (64, f'{A}: light_bulb 44×64'), 54: (64, f'{A}: plant_floor 41×64')}
        if n in furn:
            return 'item', furn[n][0], furn[n][1]
        if 61 <= n <= 63:
            return 'room', 120, 'оценка: стена 2 плитки из 8 в комнате 368'
        if 64 <= n <= 66:
            return 'room', 125, f'{A}: door 68×125'
        if 67 <= n <= 69:
            return 'room', 120, 'оценка: окно в комнате 368'
        if 70 <= n <= 72:
            return 'room', 184, 'оценка: пол 4×4 из 8×8 в комнате 368'
        return 'room', 368, f'{A}: фон комнаты gen-*@3x 368×368'
    if p == 'X':
        if n in (2, 31, 32, 33, 34):
            return 'icon', 24, 'hud_*@3x 72 px = 24 dp (слот HUD)'
        if n == 1:
            return 'icon', 24, 'оценка: значок на карточке еды'
        if n in (3, 4, 5):
            return 'item', 80, f'{A}: event_* до 80'
        if n == 13:
            return 'icon', 48, 'оценка: значок ачивки'
        if n in (14, 25):
            return 'room', 360, 'оценка: фон на ширину экрана 360'
        if n in (15, 17, 18) or 22 <= n <= 24:
            return 'building', 96, f'{A}: здания стадий 96'
        if 50 <= n <= 71:
            return 'building', 96, 'оценка: как здания стадий 96'
        if n in (16, 21):
            return 'item', 56, f'{A}: декор города до 56'
        if n == 19:
            return 'sprite', 96, 'оценка: Финни 64 рядом с домом 96'
        if n == 20:
            return 'item', 64, 'оценка: плитка земли'
        return 'icon', 48, 'промпт: «readable at 48 dp»'
    if p == 'F':
        return 'sprite', 64, 'finni-a1_sheet: кадр 64 px высотой'
    if p == 'P':
        if n == 7:
            return 'item', 48, 'оценка: игрушка питомца'
        if n <= 23:
            return 'sprite', 48, 'оценка: промпт «48-64 px tall»'
        return 'room', 368, f'{A}: фон комнаты 368'
    return 'item', 64, 'оценка'


_CTX: dict = {}


def _init(root: str, pc_path: str, prompts_path: str, deleted: list) -> None:
    spec = importlib.util.spec_from_file_location('pixel_clean', pc_path)
    pc = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(pc)  # type: ignore[union-attr]
    _CTX.update(root=Path(root), pc=pc, prompts=json.loads(Path(prompts_path).read_text(encoding='utf-8')),
                deleted={tuple(x) for x in deleted})


def process_tag(job: tuple[str, list[str], str]) -> tuple[str, dict, str]:
    tag, names, out_dir = job
    root, pc, p = _CTX['root'], _CTX['pc'], _CTX['prompts'].get(tag, {})
    kind, shape = layout(tag, p)
    scene = is_scene(tag, p)
    sc, dp, dp_src = size_info(tag)
    # light pets: 60 floods through pale faces. Finni (F-*) and the scale sheet X-19 are sprites too, but their
    # cuts on the hub were made with 60 (the 19.10 recut keeps that, so only the algorithm changes)
    tol = 30 if sc == 'room' or (sc == 'sprite' and tag[0] == 'P') else 60
    tdir = root / '_tiles' / tag
    tdir.mkdir(parents=True, exist_ok=True)
    files, rows = [], []
    for vi, name in enumerate(sorted(names)):
        im = Image.open(root / tag / name)
        src_alpha = im.mode in ('RGBA', 'LA') and np.asarray(im.convert('RGBA'))[..., 3].min() < 255
        im = im.convert('RGB')
        fm: dict = {'file': name, 'v': vi + 1, 'size': list(im.size), 'src_alpha': bool(src_alpha),
                    'deleted': (tag, name) in _CTX['deleted'], 'tiles': []}
        groups = [cut_grid(im)] if kind == 'grid' else cut_frames(im, len(shape))
        fm['frames_found'] = [len(g) for g in groups]
        fm['frames_asked'] = shape if kind != 'grid' else [4]
        for ri, g in enumerate(groups):
            ms, cuts = [], []
            for i, (t, box) in enumerate(g):
                tid = f'v{vi + 1}-{i + 1}' if kind == 'grid' else f'v{vi + 1}-r{ri + 1}f{i + 1}'
                t.save(tdir / f'{tid}.png')
                m, c = measure_tile(pc, t, scene, tol, im.size if kind != 'grid' else None, box if kind != 'grid' else None)
                m['id'] = tid
                m['raw'] = f'_tiles/{tag}/{tid}.png'
                if c is not None:
                    c.save(tdir / f'{tid}_cut.png')
                    m['cut'] = f'_tiles/{tag}/{tid}_cut.png'
                    pt = p.get('picture', '').lower()
                    if sc == 'room' and not scene and any(s in pt for s in ('section of a back wall', 'door set into', 'window set into')):
                        wc, note = wall_cutout(c)
                        if wc is not None:
                            wc.save(tdir / f'{tid}_wall.png')
                            m['wall_cut'] = f'_tiles/{tag}/{tid}_wall.png'
                        m['wall_note'] = note
                    if sc in ('building', 'room') and not scene:
                        al = np.asarray(c)[..., 3] > 0
                        rgb = np.asarray(c.convert('RGB')).astype(np.int32)
                        chroma = rgb.max(axis=2) - rgb.min(axis=2)
                        shadow = (chroma < 28) & (rgb.mean(axis=2) > 120)  # soft grey shadow is not the footprint
                        la, ra = edge_angles(al & ~shadow)
                        m['angle'] = [None if la is None else round(la, 1), None if ra is None else round(ra, 1)]
                ms.append(m)
                cuts.append(c)
                fm['tiles'].append(m)
            rows.append((f'v{vi + 1}', ms, cuts))
        files.append(fm)
    sheet = contact(tag, p.get('title', ''), rows, min(dp, 200))
    sheet.save(Path(out_dir) / 'sheets' / f'{tag}.png', optimize=True)
    res = {'kind': kind, 'scene': scene, 'size_class': sc, 'logical_dp': dp, 'logical_dp_src': dp_src, 'files': files}
    line = f'{tag} {kind} {sc} ' + ' '.join(
        f"{m['id']}:px{m.get('px')}/g{m.get('grid')}/c5 {m.get('colors5')}/{','.join(m.get('edge_cut') or [])}/{m.get('angle')}"
        for f in files for m in f['tiles'][:4])
    return tag, res, line


def main() -> None:
    if '--selftest' in sys.argv:
        sys.exit(selftest())
    from concurrent.futures import ProcessPoolExecutor
    root, pc_path, prompts_path, out_dir = Path(sys.argv[1]), sys.argv[2], sys.argv[3], Path(sys.argv[4])
    manifest = json.loads((root / 'manifest.json').read_text(encoding='utf-8'))
    only = [a for a in sys.argv[5:] if not a.startswith('--')]
    deleted = []
    for f in manifest:
        if f['name'].endswith('__del.json'):
            try:
                deleted.append((f['tag'], json.loads((root / f['tag'] / f['name']).read_text(encoding='utf-8')).get('target')))
            except Exception:  # noqa: BLE001
                pass
    by_tag: dict[str, list[str]] = {}
    for f in manifest:
        if f['name'].lower().endswith(IMG_EXT):
            by_tag.setdefault(f['tag'], []).append(f['name'])
    (out_dir / 'sheets').mkdir(parents=True, exist_ok=True)
    mpath = out_dir / 'metrics_b.json'
    metrics = json.loads(mpath.read_text(encoding='utf-8')) if (only and mpath.exists()) else {}
    jobs = [(t, n, str(out_dir)) for t, n in sorted(by_tag.items()) if not only or t in only]
    with ProcessPoolExecutor(6, initializer=_init, initargs=(str(root), pc_path, prompts_path, deleted)) as ex:
        for tag, res, line in ex.map(process_tag, jobs):
            metrics[tag] = res
            print(line[:400], flush=True)
    mpath.write_text(json.dumps(dict(sorted(metrics.items())), ensure_ascii=False, indent=1), encoding='utf-8')


if __name__ == '__main__':
    main()
