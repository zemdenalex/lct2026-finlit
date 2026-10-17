"""Clear the background pockets left inside Finni sprites (between the legs, under an arm, in a tail loop).

    python tools/finni_cutout.py            # every Finni png of the registry, in place under assets/
    python tools/finni_cutout.py --dry      # only report
    python tools/finni_cutout.py --pockets-only   # 15.10: only the leg pockets, on already cleaned files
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
CORE = 6  # «ровно фон»: ядро кармана (15.10)
TALL = 8  # мин. высота кармана, логических px (блик кроссовки ниже)
POCKET = 30  # мин. площадь кармана после роста, в логических px²
GROW = 2  # на сколько логических px ядро растёт по пикселям в пределах TOL


def near(rgb: np.ndarray, tol: int) -> np.ndarray:
    return np.abs(rgb - BG).max(axis=-1) <= tol


def pockets(op: np.ndarray, rgb: np.ndarray, top: int, h: int, k: int) -> np.ndarray:
    """Карманы фона между ногами, которые не берёт проход по TOL (15.10)."""
    # 15.10 (фидбек [1561], TG 1607): у енота клин между ногами пережил проход
    # выше — при TOL 10 он сливается с бликами белых кроссовок в одну область,
    # и она «не плоская» (0,62 < 0,8). Ядро — пиксели почти точно цвета фона
    # (CORE): в низу фигуры их связные области — фон, а не кроссовки (у тех
    # тени и блики, ровного крема нет). Ядро растёт на GROW px по пикселям в
    # пределах TOL: так уходит и сглаженная кромка клина.
    core = op & near(rgb, CORE)
    lab, n = ndimage.label(core)
    seed = np.zeros_like(op)
    for i, sl in enumerate(ndimage.find_objects(lab), 1):
        m = lab[sl] == i
        cy = (sl[0].start + sl[0].stop) / 2
        if int(m.sum()) >= 2 * k * k and (cy - top) / h > 0.45:
            seed[sl] |= m
    soft = op & near(rgb, TOL)
    # В низком разрешении (k = 1) кромки нет, а кроссовки — тот же крем без
    # теней: рост ушёл бы в них.
    for _ in range(GROW * k if k > 1 else 0):
        seed |= ndimage.binary_dilation(seed) & soft
    # Карман — крупная и высокая (между штанинами) область; блики кроссовок —
    # мелкие или плоские пятна: по площади или по высоте они не проходят.
    lab, n = ndimage.label(seed)
    for i, sl in enumerate(ndimage.find_objects(lab), 1):
        m = lab[sl] == i
        tall = sl[0].stop - sl[0].start
        if int(m.sum()) < POCKET * k * k or tall < TALL * k:
            seed[sl] &= ~m
    return seed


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
    clear |= pockets(op, rgb, top, h, k)
    a[clear, 3] = 0
    # halo: opaque pixels next to transparency, close to the background colour
    op2 = a[..., 3] > 0
    edge = op2 & ndimage.binary_dilation(~op2) & near(rgb, HALO)
    a[edge, 3] = 0
    out = Image.fromarray(a.astype(np.uint8), "RGBA")
    return out, before, int((a[..., 3] > 0).sum())


def clean_pockets(im: Image.Image) -> tuple[Image.Image, int, int]:
    """Только [pockets] — для уже очищенных файлов: повторный полный проход
    снова срезает кайму, и кроссовки у края худеют на пиксель."""
    a = np.array(im.convert("RGBA")).astype(int)
    op = a[..., 3] > 0
    before = int(op.sum())
    if before == 0:
        return im, 0, 0
    ys, _ = np.nonzero(op)
    top, bottom = ys.min(), ys.max()
    h = bottom - top + 1
    k = max(1, round(h / 117))
    a[pockets(op, a[..., :3], top, h, k), 3] = 0
    return Image.fromarray(a.astype(np.uint8), "RGBA"), before, int((a[..., 3] > 0).sum())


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
    ap.add_argument("--pockets-only", action="store_true",
                    help="только карманы между ногами (файлы уже прошли полный проход)")
    a = ap.parse_args()
    reg = json.loads((ASSETS / "registry.json").read_text(encoding="utf-8"))
    # Запас «lowres» приложение не читает; у енота и ростка там кроссовки того
    # же ровного крема, что и карман, — их карманный проход съел бы (15.10).
    lowres = {
        png
        for g in ("finni", "finni_walk", "finni_poses")
        for e in reg.get(g, {}).values()
        if isinstance(e, dict) and isinstance(e.get("lowres"), dict)
        for png, _ in targets({"finni": {"x": e["lowres"]}})
    }
    for png, data in targets(reg):
        if a.pockets_only and png in lowres:
            continue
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
            c, b, af = (clean_pockets if a.pockets_only else clean)(fr)
            tb, ta = tb + b, ta + af
            if b:
                worst = max(worst, 1 - af / b)
            im.paste(c, (x, y))
        print(f"{png}: opaque {tb} -> {ta} (-{100 * (1 - ta / max(tb, 1)):.2f} %, worst frame -{100 * worst:.2f} %)")
        if not a.dry:
            im.save(path, optimize=True)


if __name__ == "__main__":
    main()
