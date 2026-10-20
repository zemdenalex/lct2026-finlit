"""Step B for a city building: a cut step-A tile (smooth 2:1 isometry, transparent) -> game pixel art -> slot.

    python tools/insert_building.py TILE.png --slot home --stage town --source "C-80 v1-2 (Denis 20.10)"
    python tools/insert_building.py TILE.png --out preview@4x.png          # only pixelize, nothing inserted
    python tools/insert_building.py TILE.png --slot cinema --stage town --lot-px 96 --colors 32 ...

TILE is one building already cut from Denis's 2x2 sheet with its background removed (the intake does that:
docs/final/intake-20-10/cut_measure_20.py -> ref/.../_tiles/<TAG>/v1-<n>_cut.png). Leftover magenta key pixels
are cleared here too.

What happens, in order (each step can refuse):
  1. the plot diamond is found from the bottom silhouette: its lowest corner and the two bottom edges. Both
     edges must be 26.6 +- 3 deg (2:1 isometry, Denis 19.10) — otherwise exit 2 and nothing is written;
  2. the picture is stretched vertically so both edges become exactly 2:1 (off with --keep-angle);
  3. pixel grid of step B (prompt Z4/F-33): the plot is --lot-px big pixels across (64 = 2x2 tiles of 32x16).
     Each big pixel is the alpha-weighted average of its cell (--method box: thin window frames and railings
     survive as an in-between colour; --method mode = pixel_clean.downscale_mode, crisper, drops them), hard alpha;
  4. colours: median cut to --colors (16-32), no dither; --palette REF.png snaps them to REF's colours;
     lone pixels that no neighbour shares are merged into the neighbours (transparent ones are left alone);
  5. nearest-neighbour upscale to --width logical px across the plot (96 = width of the other stage art),
     @4x density; the plot's bottom corner lands on the bottom-centre of the sprite — the city anchors every
     building at the bottom corner of its cell (city_screen.dart, _rect);
  6. with --slot: written to assets/hires/gen/city/<slot>-<stage>@4x.png and the same path under
     app/finlit/assets/art/, both registry.json copies get variants[stage] at a fixed spot between the
     building's own keys (so each slot's commit reverts on its own); source, size and licence go to the sidecar
     assets/hires/gen/city/<slot>-<stage>@4x.json; a marker test/core/stage_art/<slot>.<stage> turns on
     art_slots_filled_test for the slot. A slot that already had stage art is replaced in place.
     pubspec already lists assets/art/hires/gen/city/.

Test: python -m pytest tools/test_insert_building.py -q
"""
from __future__ import annotations

import argparse
import importlib.util
import json
import math
import sys
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

import numpy as np
from PIL import Image

HERE = Path(__file__).resolve().parent
ISO = math.degrees(math.atan(0.5))  # 26.565
TOL = 3.0
STAGES = ('village', 'town', 'moscow')


def _pixel_clean():
    spec = importlib.util.spec_from_file_location('pixel_clean', HERE / 'pixel_clean.py')
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)  # type: ignore[union-attr]
    return mod


class Refused(Exception):
    pass


@dataclass
class Lot:
    left: int      # x of the left corner of the plot
    vertex: float  # x of the bottom corner (centre of the lowest run)
    right: int     # x of the right corner
    bottom: int    # y of the bottom corner
    ang_l: float   # angle of the left bottom edge, deg
    ang_r: float   # angle of the right bottom edge, deg

    @property
    def width(self) -> int:
        return self.right - self.left


def unkey(rgba: np.ndarray) -> int:
    """Clear what is left of the magenta key (R and B both above G by 80+) and make alpha hard."""
    c = rgba[..., :3].astype(np.int32)
    key = (np.minimum(c[..., 0], c[..., 2]) - c[..., 1] > 80) & (rgba[..., 3] > 0)
    rgba[key, 3] = 0
    rgba[..., 3] = np.where(rgba[..., 3] >= 128, 255, 0)
    return int(key.sum())


def _slope(xs: np.ndarray, ys: np.ndarray) -> float | None:
    """Median slope between the first and second half of the points: steps and notches do not move it."""
    if len(xs) < 8:
        return None
    m = len(xs) // 2
    dx = xs[m:2 * m] - xs[:m]
    return float(np.median((ys[m:2 * m] - ys[:m]) / dx))


def find_lot(alpha: np.ndarray) -> Lot:
    """Plot diamond from the bottom silhouette. Overhangs (balcony, awning) sit above the plot's bottom edge
    line, so the plot corners are where the silhouette leaves that line."""
    op = alpha > 0
    h, w = op.shape
    has = op.any(axis=0)
    if has.sum() < 16:
        raise Refused('tile is empty')
    bot = np.where(has, h - 1 - np.argmax(op[::-1], axis=0), -1).astype(float)
    yb = int(bot.max())
    low = np.nonzero(bot >= yb - 1)[0]
    xv = (low.min() + low.max() + 1) / 2
    x0, x1 = int(np.nonzero(has)[0].min()), int(np.nonzero(has)[0].max())

    def side(sign: int) -> tuple[float, int]:
        far = (xv - x0) if sign < 0 else (x1 - xv)
        xs = np.arange(int(xv + sign * 0.15 * far), int(xv + sign * 0.6 * far), sign)
        xs = xs[(xs >= 0) & (xs < w) & has[xs]] if len(xs) else xs
        s = _slope(np.abs(xs - xv), yb - bot[xs]) if len(xs) else None
        if s is None or s <= 0:
            raise Refused('no plot edge found in the bottom silhouette (angle unknown)')
        # walk out along the edge line; a short notch (porch steps, a drainpipe) does not end the plot,
        # a long run off the line (an overhang above the corner, or empty air) does
        tol, gap = max(3.0, 0.01 * h), max(8, int(0.05 * w))
        x, last = int(xv), int(xv)
        while 0 <= x < w and abs(x - last) <= gap:
            if has[x] and abs((yb - bot[x]) - s * abs(x - xv)) <= tol:
                last = x
            x += sign
        return math.degrees(math.atan(s)), last

    ang_l, xl = side(-1)
    ang_r, xr = side(+1)
    return Lot(xl, xv, xr, yb, round(ang_l, 1), round(ang_r, 1))


def gate(lot: Lot) -> list[str]:
    why = [f'{n} plot edge angle {a} deg, need {ISO:.1f} +- {TOL:.0f}'
           for n, a in (('left', lot.ang_l), ('right', lot.ang_r)) if abs(a - ISO) > TOL]
    sym = abs((lot.vertex - lot.left) - (lot.right - lot.vertex)) / max(1, lot.width)
    if sym > 0.12:
        why.append(f'plot is lopsided: halves {lot.vertex - lot.left:.0f} / {lot.right - lot.vertex:.0f} px')
    return why


def _snap(colors: np.ndarray, palette: np.ndarray) -> np.ndarray:
    d = ((colors[:, None, :].astype(np.int32) - palette[None, :, :].astype(np.int32)) ** 2).sum(-1)
    return palette[d.argmin(1)]


def _merge_lone(rgba: np.ndarray) -> int:
    """An opaque pixel whose colour no 4-neighbour shares, while 3+ opaque neighbours agree on one colour,
    takes that colour. Transparent pixels never get painted (the release drop_orphans did, pixfix report 7)."""
    h, w = rgba.shape[:2]
    out = rgba.copy()
    n = 0
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if rgba[y, x, 3] == 0:
                continue
            nb = [tuple(rgba[y + dy, x + dx]) for dy, dx in ((0, -1), (0, 1), (-1, 0), (1, 0))]
            me = tuple(rgba[y, x])
            if me in nb:
                continue
            c, k = Counter(v for v in nb if v[3] == 255).most_common(1)[0] if any(v[3] for v in nb) else (None, 0)
            if k >= 3:
                out[y, x] = c
                n += 1
    rgba[:] = out
    return n


def _staircase(rgba: np.ndarray, lot_px: int) -> int:
    """Bottom edges of the plot as an exact 2:1 pixel staircase (2 across, 1 up) from the bottom corner, which
    sits between the two middle columns on the last row: pixels below the line go, a gap above it is filled
    with the colour just above. Only columns inside the plot are touched."""
    h, w = rgba.shape[:2]
    mid, n = w // 2, 0
    for x in range(w):
        d = x - mid if x >= mid else mid - 1 - x
        if d >= lot_px // 2:
            continue
        want = h - 1 - (d + 1) // 2
        col = rgba[:, x]
        opq = np.nonzero(col[:, 3] > 0)[0]
        if not len(opq):
            continue
        low = int(opq.max())
        if low > want:
            n += int((col[want + 1:, 3] > 0).sum())
            col[want + 1:] = 0
        elif low < want:
            col[low + 1:want + 1] = col[low]
            n += want - low
    return n


def pixelize(tile: Image.Image, *, lot_px: int = 64, width: int = 96, colors: int = 24,
             keep_angle: bool = False, palette: Image.Image | None = None, force: bool = False,
             method: str = 'box') -> tuple[Image.Image, dict]:
    """Smooth step-A tile -> @4x pixel sprite. Returns the image and what was measured/done."""
    if (width * 4) % lot_px:
        raise Refused(f'--width {width} x 4 is not a whole multiple of --lot-px {lot_px}')
    scale = width * 4 // lot_px
    rgba = np.array(tile.convert('RGBA'))
    info: dict = {'key_px': unkey(rgba)}
    lot = find_lot(rgba[..., 3])
    info.update(lot=lot.__dict__ | {'width': lot.width})
    why = gate(lot)
    info['gate'] = why
    if why and not force:
        raise Refused('; '.join(why))
    im = Image.fromarray(rgba)
    # 2. exact 2:1: stretch vertically so the mean bottom-edge slope becomes 0.5
    if not keep_angle:
        k = 0.5 / math.tan(math.radians((lot.ang_l + lot.ang_r) / 2))
        if abs(k - 1) > 0.005:
            im = im.resize((im.width, max(1, round(im.height * k))), Image.LANCZOS)
            a = np.array(im)
            a[..., 3] = np.where(a[..., 3] >= 128, 255, 0)
            im = Image.fromarray(a)
            lot = find_lot(a[..., 3])
        info['stretch_y'] = round(k, 4)
    # 3. canvas: symmetric around the plot's bottom corner, bottom edge = that corner, sides whole cells
    n = lot.width / lot_px  # source px per big pixel
    a = np.array(im)
    op = a[..., 3] > 0
    xs, ys = np.nonzero(op.any(axis=0))[0], np.nonzero(op.any(axis=1))[0]
    half_cells = math.ceil(max(lot.vertex - xs.min(), xs.max() + 1 - lot.vertex) / n)
    cols = 2 * half_cells
    rows = math.ceil((lot.bottom + 1 - ys.min()) / n)
    rows += rows % 2  # even rows: height / 4 is whole logical px
    W, H = round(cols * n), round(rows * n)
    canvas = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    canvas.paste(im, (round(W / 2 - lot.vertex), round(H - (lot.bottom + 1))))
    if method == 'mode':
        small = _pixel_clean().downscale_mode(canvas, n)
        if small.size != (cols, rows):
            small = small.resize((cols, rows), Image.NEAREST)
    else:  # box: area average, colour weighted by alpha (no dark fringe from transparent black)
        c = np.array(canvas).astype(np.float64)
        c[..., :3] *= c[..., 3:4] / 255
        ch = [np.array(Image.fromarray(c[..., i].astype(np.float32), 'F').resize((cols, rows), Image.BOX))
              for i in range(4)]
        al = ch[3]
        rgb = np.stack(ch[:3], -1) * (255 / np.maximum(al, 1e-6))[..., None]
        small = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), al]).round().astype(np.uint8), 'RGBA')
    s = np.array(small)
    s[..., 3] = np.where(s[..., 3] >= 128, 255, 0)
    s[s[..., 3] == 0] = 0
    # 4. colours
    opq = s[..., 3] == 255
    # palette from the opaque pixels only: transparent black must not take a slot or pull colours darker
    pal_src = Image.fromarray(s[opq][None, :, :3].copy()).quantize(
        colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE)
    q = np.array(Image.fromarray(s[..., :3].copy()).quantize(palette=pal_src, dither=Image.Dither.NONE)
                 .convert('RGB'))
    if palette is not None:
        pal = np.array(palette.convert('RGBA'))
        pal = pal[pal[..., 3] > 0][:, :3]
        pal_q = np.array(Image.fromarray(pal[None, :, :]).quantize(
            colors=colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert('RGB'))[0]
        uniq = np.unique(pal_q, axis=0)
        q = _snap(q.reshape(-1, 3), uniq).reshape(q.shape)
    s[..., :3] = np.where(opq[..., None], q, 0)
    info['merged_px'] = _merge_lone(s)
    if not keep_angle:
        info['edge_px'] = _staircase(s, lot_px)
    info['colors'] = len({tuple(c) for c in s[s[..., 3] == 255][:, :3]})
    info['grid'] = [cols, rows]
    # 5. @4x
    out = Image.fromarray(s).resize((cols * scale, rows * scale), Image.NEAREST)
    info['size_px'] = [out.width, out.height]
    info['logical'] = [out.width // 4, out.height // 4]
    return out, info


def insert(img: Image.Image, repo: Path, slot: str, stage: str, source: str) -> str:
    rel = f'hires/gen/city/{slot}-{stage}@4x.png'
    bases = [repo / 'assets', repo / 'app' / 'finlit' / 'assets' / 'art']
    regs = []
    for b in bases:
        text = (b / 'registry.json').read_text(encoding='utf-8')
        r = json.loads(text)
        if slot not in r.get('buildings', {}):
            raise Refused(f'slot {slot!r} is not a building in {b / "registry.json"}: '
                          f'{", ".join(k for k in r.get("buildings", {}) if not k.startswith("_"))}')
        regs.append(r)
    if regs[0] != regs[1]:
        raise Refused('the two registry.json copies differ already — sync them first (tools/sync_app_art.py)')
    meta = {'source': source, 'size_px': [img.width // 4, img.height // 4], 'licence': LICENCE}
    for b, r in zip(bases, regs):
        e = r['buildings'][slot]
        v = e.setdefault('variants', {})
        if stage in v:  # the slot had stage art: replace it in place (path, size and source lines only)
            v[stage] = rel
            for k, val in (('stage_size_px', meta['size_px']), ('stage_source', source)):
                if stage in e.get(k, {}):
                    e[k][stage] = val
        else:
            e['variants'] = _place(v, stage, rel)
        (b / rel).parent.mkdir(parents=True, exist_ok=True)
        img.save(b / rel, optimize=True)
        _write_json(b / 'registry.json', r, 2)
    side = _sidecar(repo, rel)
    _write_json(side, meta, 1)
    _marker(repo, slot, stage).parent.mkdir(parents=True, exist_ok=True)
    _marker(repo, slot, stage).write_text('', encoding='utf-8')
    return rel


def _write_json(path: Path, data: dict, indent: int) -> None:
    """Same format as the registry already has: indent, real UTF-8, LF, trailing newline."""
    path.write_text(json.dumps(data, indent=indent, ensure_ascii=False) + chr(10), encoding='utf-8', newline='')


LICENCE = 'ChatGPT (OpenAI image generation), generated by the team (docs/sdacha/12-storonnie-komponenty.md)'


def _place(variants: dict, stage: str, rel: str) -> dict:
    """New stage key at a fixed spot between the building's own (non-stage) keys: village before the 1st,
    town after the 1st, moscow after the 2nd. Then two inserted stages never touch each other and no existing
    line changes (no trailing-comma edit), so reverting any one slot's commit is conflict-free in git."""
    anchors = [k for k in variants if k not in STAGES]
    if len(anchors) < 3:
        raise Refused(f'variants has {len(anchors)} non-stage keys, need 3 to place {stage} revert-safely')
    out: dict = {}
    for k, val in variants.items():
        if stage == 'village' and k == anchors[0]:
            out[stage] = rel
        out[k] = val
        if (stage == 'town' and k == anchors[0]) or (stage == 'moscow' and k == anchors[1]):
            out[stage] = rel
    return out


def _sidecar(repo: Path, rel: str) -> Path:
    """Where the stage picture came from, next to it in assets/ (not in the registry: a new dict there would make
    two slots of one building touch, and their commits would not revert separately)."""
    return repo / 'assets' / rel.replace('.png', '.json')


def _marker(repo: Path, slot: str, stage: str) -> Path:
    """Empty file app/finlit/test/core/stage_art/<slot>.<stage>: art_slots_filled_test then requires the slot's
    own stage picture. One file per slot, so reverting one slot's commit drops only its check."""
    return repo / 'app' / 'finlit' / 'test' / 'core' / 'stage_art' / f'{slot}.{stage}'


def drop(repo: Path, slot: str, stage: str) -> str:
    """Undo an insert into an empty slot: back to the building's default picture (what the 11 empty slots of
    0.1.3 showed). Removes the variant from both registries, the PNG from both trees, the sidecar and the marker.
    A slot that had stage art before is restored with git (revert its commit), not here."""
    rel = f'hires/gen/city/{slot}-{stage}@4x.png'
    for b in (repo / 'assets', repo / 'app' / 'finlit' / 'assets' / 'art'):
        r = json.loads((b / 'registry.json').read_text(encoding='utf-8'))
        e = r.get('buildings', {}).get(slot)
        if e is None or e.get('variants', {}).get(stage) != rel or not _sidecar(repo, rel).exists():
            raise Refused(f'{slot}/{stage} was not put into an empty slot by this tool ({b / "registry.json"})')
        if stage in e.get('stage_source', {}):
            raise Refused(f'{slot}/{stage} had stage art before: revert its commit to get the old picture back')
        e['variants'].pop(stage)
        _write_json(b / 'registry.json', r, 2)
        (b / rel).unlink(missing_ok=True)
    _sidecar(repo, rel).unlink(missing_ok=True)
    _marker(repo, slot, stage).unlink(missing_ok=True)
    return rel


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__.split('\n')[0])
    ap.add_argument('tile', type=Path, nargs='?')
    ap.add_argument('--drop', action='store_true', help='undo: --slot/--stage back to the default picture')
    ap.add_argument('--slot', help='building id from registry.json (home, grocery, cinema, piggy-bank, ...)')
    ap.add_argument('--stage', choices=STAGES)
    ap.add_argument('--source', help='stage_source text: sheet, tag, tile, who chose it')
    ap.add_argument('--repo', type=Path, default=HERE.parent)
    ap.add_argument('--out', type=Path, help='also (or only, without --slot) save the @4x picture here')
    ap.add_argument('--lot-px', type=int, default=64, help='big pixels across the plot (Z4: 64)')
    ap.add_argument('--width', type=int, default=96, help='plot width in logical px (other stage art: 96)')
    ap.add_argument('--colors', type=int, default=24)
    ap.add_argument('--method', choices=('box', 'mode'), default='box',
                    help='big pixel = dominant colour of its cell (crisp, drops thin lines) or the cell average '
                         '(keeps thin lines as an in-between colour)')
    ap.add_argument('--palette', type=Path, help='snap colours to this picture\'s palette')
    ap.add_argument('--keep-angle', action='store_true', help='do not stretch the edges to exact 2:1')
    ap.add_argument('--force', action='store_true', help='pixelize even if the angle gate fails (never with --slot)')
    a = ap.parse_args(argv)
    if a.drop:
        if not (a.slot and a.stage):
            ap.error('--drop needs --slot and --stage')
        try:
            print('dropped', drop(a.repo, a.slot, a.stage))
        except Refused as e:
            print(f'REFUSED: {e}', file=sys.stderr)
            return 2
        return 0
    if a.tile is None:
        ap.error('TILE is required')
    if a.slot and (not a.stage or not a.source):
        ap.error('--slot needs --stage and --source')
    if a.slot and a.force:
        ap.error('--force is for previews only; a building that fails the gate does not go into the game')
    if not a.slot and not a.out:
        ap.error('nothing to do: give --slot/--stage/--source or --out')
    try:
        img, info = pixelize(Image.open(a.tile), lot_px=a.lot_px, width=a.width, colors=a.colors,
                             keep_angle=a.keep_angle, force=a.force, method=a.method,
                             palette=Image.open(a.palette) if a.palette else None)
        if a.out:
            a.out.parent.mkdir(parents=True, exist_ok=True)
            img.save(a.out, optimize=True)
        if a.slot:
            info['inserted'] = insert(img, a.repo, a.slot, a.stage, a.source)
    except Refused as e:
        print(f'REFUSED: {e}', file=sys.stderr)
        return 2
    print(json.dumps(info, ensure_ascii=False, default=float))
    return 0


if __name__ == '__main__':
    sys.exit(main())
