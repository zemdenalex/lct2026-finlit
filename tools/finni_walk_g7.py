"""Walk frames and sleep / joy poses for all 12 Finni looks from the team's G7 batch (29.09).

    python tools/pixel_clean.py <G7-n>.png --grid 2 --hires     # for each of the 36 uploads, saved as g<n>.png
    python tools/finni_walk_g7.py <tiles dir> [--reject a1-3,a2-4] [--pick G7-2=3,...] [--sheets <dir>]
    python tools/sync_app_art.py

Codes G7-1..G7-36 run species a1, a2, a3 x looks 1..4 x (walk, sleep, joy). Each upload is a 2x2 grid:
tiles 1..4 (row-major; the team calls them а б в г). For walk the 4 tiles are the 4 frames of the cycle;
for sleep and joy they are 4 variants, one is picked (--pick code=tile, else the widest sleep tile and
tile 1 for joy).

Walk frames must swap in for the standing sprite without a jump: each is drawn on the idle canvas of its
species (a1 344x468, a2 354x468, a3 280x404 = its 70x101 sprite at 4x), scaled so the median walk height
equals the standing height (less where a stride or a tail would not fit, see CLIP), feet on the standing
sprite's bottom row, head at the same x as the standing head where the canvas allows. A look listed in --reject keeps its old
frames (cropped from the existing sheet by tag).

Sleep and joy go to a separate sheet per species (`finni_poses`, tags sleep-<look>, joy-<look>): lying
frames are wide and must not widen the walk canvas.
"""
import argparse
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hires_art  # noqa: E402

ROOT = hires_art.ROOT
ASSETS = ROOT / "assets"
REG = ASSETS / "registry.json"
NIGHT = ASSETS / "hires" / "night" / "finni"


def trim(im: Image.Image) -> Image.Image:
    return im.crop(im.getbbox())


def head_cx(im: Image.Image) -> float:
    """x of the head: alpha-weighted mean column of the top 35 % of the figure."""
    a = np.array(im)[:, :, 3].astype(float)
    top = a[: max(1, int(a.shape[0] * 0.35))]
    cols = top.sum(axis=0)
    return float((cols * np.arange(len(cols))).sum() / max(cols.sum(), 1))


def idle_frame(reg: dict, species: str, look: int) -> tuple[Image.Image, int, int]:
    """Standing picture of the look on its idle canvas, and that canvas size."""
    e = reg["finni"][f"finni-{species}"]
    data = json.loads((ASSETS / e["data"]).read_text(encoding="utf-8"))
    sh = Image.open(ASSETS / e["sheet"]).convert("RGBA")
    tag = next(t for t in data["meta"]["frameTags"] if t["name"] == f"idle-{look}")
    r = data["frames"][tag["from"]]["frame"]
    fr = sh.crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"]))
    k = 4 if species == "a3" else 1  # a3 has no hi-res art: its 70x101 sprite is shown at 4x
    if k != 1:
        fr = fr.resize((fr.width * k, fr.height * k), Image.NEAREST)
    return fr, fr.width, fr.height


def old_frames(species: str, look: int) -> list[tuple[Image.Image, int]]:
    data = json.loads((NIGHT / f"finni-{species}_walk@4x.json").read_text(encoding="utf-8"))
    sh = Image.open(NIGHT / f"finni-{species}_walk@4x.png").convert("RGBA")
    tag = next(t for t in data["meta"]["frameTags"] if t["name"] == f"walk-{look}")
    out = []
    for i in range(tag["from"], tag["to"] + 1):
        f = data["frames"][i]
        r = f["frame"]
        out.append((sh.crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"])), f["duration"]))
    return out


CLIP = 0.06  # share of the canvas width a frame may overhang in total (a tail tip), instead of shrinking more


def fit_walk(tiles: list[Image.Image], idle: Image.Image) -> tuple[list[tuple[Image.Image, int, int]], dict]:
    """Walk tiles scaled to the standing height, placed by head x relative to the canvas centre.

    Returns (image, left edge relative to the canvas centre, top) per frame. The canvas stays the idle
    size: the room lays Finni out by the frame size, so a wider walk frame would shift his box on every
    step start. A frame wider than the canvas makes him a little smaller; up to CLIP of the width may
    overhang (a tail tip) rather than shrinking him further.
    """
    fw, fh = idle.size
    ib = idle.getbbox()
    stand = idle.crop(ib)
    base_y = ib[3]  # feet row of the standing sprite
    off = ib[0] + head_cx(stand) - fw / 2  # head x relative to the canvas centre
    s0 = stand.height / float(np.median([t.height for t in tiles]))
    s = min(s0, min(base_y / t.height for t in tiles), min(fw * (1 + CLIP) / t.width for t in tiles))
    out = []
    for t in tiles:
        im = t.resize((max(1, round(t.width * s)), max(1, round(t.height * s))), Image.LANCZOS)
        x = fw / 2 + off - head_cx(im)
        lo, hi = sorted((0, fw - im.width))
        out.append((im, round(min(max(x, lo), hi) - fw / 2), base_y - im.height))
    return out, {"scale": round(s, 3), "shrink": round(s / s0, 3)}


def place(frames: list[tuple[Image.Image, int, int]], w: int, h: int) -> list[Image.Image]:
    out = []
    for im, dx, top in frames:
        c = Image.new("RGBA", (w, h))
        c.alpha_composite(im, (w // 2 + dx, top))
        out.append(c)
    return out


def write_sheet(frames: list[tuple[Image.Image, int]], tags: list[tuple[str, int, int, str]], rel: str,
                per_row: int = 4) -> list[int]:
    """Frames already on equal canvases -> sheet + Aseprite json-array (same format as hires_art.sheet)."""
    fw, fh = frames[0][0].size
    cols = min(per_row, len(frames))
    rows = (len(frames) + cols - 1) // cols
    out = Image.new("RGBA", (fw * cols, fh * rows))
    meta = []
    for n, (im, dur) in enumerate(frames):
        x, y = (n % cols) * fw, (n // cols) * fh
        out.alpha_composite(im, (x, y))
        meta.append({"filename": f"{Path(rel).stem} {n}", "frame": {"x": x, "y": y, "w": fw, "h": fh},
                     "rotated": False, "trimmed": False,
                     "spriteSourceSize": {"x": 0, "y": 0, "w": fw, "h": fh},
                     "sourceSize": {"w": fw, "h": fh}, "duration": dur})
    png = ASSETS / "hires" / rel
    png.parent.mkdir(parents=True, exist_ok=True)
    out.save(png, optimize=True)
    data = {"frames": meta, "meta": {
        "app": "tools/finni_walk_g7.py", "image": png.name, "format": "RGBA8888",
        "size": {"w": out.width, "h": out.height}, "scale": "1",
        "frameTags": [{"name": n, "from": a, "to": b, "direction": d} for n, a, b, d in tags]}}
    png.with_suffix(".json").write_text(json.dumps(data, indent=1), encoding="utf-8")
    return [fw, fh]


def pad_bottom_centre(ims: list[Image.Image]) -> list[Image.Image]:
    fw, fh = max(i.width for i in ims), max(i.height for i in ims)
    out = []
    for im in ims:
        c = Image.new("RGBA", (fw, fh))
        c.alpha_composite(im, ((fw - im.width) // 2, fh - im.height))
        out.append(c)
    return out


def contact(species: str, look: int, idle: Image.Image, walk: list[Image.Image], kept: bool,
            sleep: list[Image.Image], joy: list[Image.Image], picks: tuple[int, int], path: Path) -> None:
    """Idle | walk 1-4 on the same canvas (baseline + head line) | sleep variants | joy variants, picked framed."""
    cell = 150
    row_imgs = [idle] + walk
    out = Image.new("RGB", (cell * 13 + 40, cell * 2 + 30), (236, 232, 226))
    d = ImageDraw.Draw(out)
    d.text((6, 4), f"finni-{species} look {look}: idle | walk ({'KEPT old' if kept else 'G7'}) | sleep | joy",
           fill=(0, 0, 0))
    # row 1: display size (~110 px tall) on the real canvas, baseline in red
    k = 110 / idle.height
    for i, im in enumerate(row_imgs):
        sm = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
        x, y = 6 + i * (cell - 20), 20
        d.rectangle((x, y, x + sm.width, y + sm.height), outline=(180, 180, 180))
        out.paste(sm, (x, y), sm)
        d.line((x, y + round(idle.getbbox()[3] * k), x + sm.width, y + round(idle.getbbox()[3] * k)),
               fill=(220, 0, 0))
    for j, (group, pick) in enumerate(((sleep, picks[0]), (joy, picks[1]))):
        for t, im in enumerate(group):
            sm = im.copy()
            sm.thumbnail((cell - 12, cell - 12))
            x, y = 6 + (5 + j * 4 + t) * (cell - 20) + (j + 1) * 20, 20 + (cell - 12 - sm.height)
            if t + 1 == pick:
                d.rectangle((x - 3, 17, x + sm.width + 3, 20 + cell - 9), outline=(0, 150, 0), width=3)
            out.paste(sm, (x, y), sm)
    # row 2: walk frames at full size overlaid (onion skin) to show drift
    onion = Image.new("RGBA", idle.size)
    for im in walk:
        a = im.copy()
        a.putalpha(a.getchannel("A").point(lambda v: v // 3))
        onion.alpha_composite(a)
    on = onion.resize((round(onion.width * k * 1.2), round(onion.height * k * 1.2)))
    out.paste(on, (6, cell + 20), on)
    d.text((6 + on.width + 10, cell + 30), "walk frames overlaid (feet must share the baseline)", fill=(0, 0, 0))
    path.parent.mkdir(parents=True, exist_ok=True)
    out.save(path)


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("tiles", type=Path)
    ap.add_argument("--reject", default="", help="looks that keep the old frames, e.g. a1-3,a2-4")
    ap.add_argument("--pick", default="", help="variant per code, e.g. G7-2=3,G7-3=1")
    ap.add_argument("--sheets", type=Path, help="folder for the per-look contact sheets")
    a = ap.parse_args()
    reject = {r for r in a.reject.split(",") if r}
    pick = {k: int(v) for k, v in (p.split("=") for p in a.pick.split(",") if p)}
    reg = json.loads(REG.read_text(encoding="utf-8"))
    report = {}
    for si, species in enumerate(("a1", "a2", "a3")):
        walk_frames, walk_tags, pose_ims, pose_meta = [], [], [], []
        replaced, looks_info = [], []
        for look in range(1, 5):
            base = (si * 4 + look - 1) * 3
            tiles = {k: [trim(Image.open(a.tiles / f"g{base + k + 1}-{t}_hi.png").convert("RGBA"))
                         for t in range(1, 5)] for k in range(3)}
            idle, _, _ = idle_frame(reg, species, look)
            new, info = fit_walk(tiles[0], idle)
            kept = f"{species}-{look}" in reject
            if kept:
                seq = [((f, -f.width // 2, 0), d) for f, d in old_frames(species, look)]
            else:
                seq = [(f, 160) for f in new]
            if not kept:
                replaced.append(look)
            walk_tags.append((f"walk-{look}", len(walk_frames), len(walk_frames) + len(seq) - 1, "forward"))
            walk_frames += seq
            sc, jc = f"G7-{base + 2}", f"G7-{base + 3}"
            sp = pick.get(sc) or 1 + int(np.argmax([t.width / t.height for t in tiles[1]]))
            jp = pick.get(jc) or 1
            s = info["scale"]
            for name, code, t in (("sleep", sc, tiles[1][sp - 1]), ("joy", jc, tiles[2][jp - 1])):
                pose_ims.append(t.resize((round(t.width * s), round(t.height * s)), Image.LANCZOS))
                pose_meta.append((f"{name}-{look}", code))
            report[f"{species}-{look}"] = {**info, "walk": "kept" if kept else f"G7-{base + 1}",
                                           "sleep": f"{sc} tile {sp}", "joy": f"{jc} tile {jp}"}
            looks_info.append((look, idle, len(walk_frames) - len(seq), len(seq), kept, tiles, (sp, jp)))
        # one canvas for the sheet: the idle one (same for every look of the species)
        w, fh = looks_info[0][1].size
        placed = place([f for f, _ in walk_frames], w, fh)
        walk_frames = list(zip(placed, [d for _, d in walk_frames]))
        if a.sheets:
            for look, idle, i0, n, kept, tiles, pk in looks_info:
                contact(species, look, idle, [f for f, _ in walk_frames[i0:i0 + n]], kept, tiles[1], tiles[2], pk,
                        a.sheets / f"finni-{species}-{look}.png")
        frame = write_sheet(walk_frames, walk_tags, f"night/finni/finni-{species}_walk@4x.png")
        e = reg["finni_walk"][f"finni-{species}"]
        e["frame_px"] = [round(frame[0] / 4), round(frame[1] / 4)]
        e["tags"] = [t[0] for t in walk_tags]
        kept_looks = [n for n in range(1, 5) if n not in replaced]
        e["source"] = ("Walk cycle drawn by the team (ChatGPT image generation, batch G7, 29.09), cut with "
                       "tools/pixel_clean.py --grid 2 --hires and fitted to the idle frame by tools/finni_walk_g7.py"
                       + (f"; looks {kept_looks} keep the frames derived in code from the standing picture"
                          if kept_looks else ""))
        e["status"] = "final" if not kept_looks else "partial"
        poses = pad_bottom_centre(pose_ims)
        ptags = [(n, i, i, "forward") for i, (n, _) in enumerate(pose_meta)]
        pframe = write_sheet([(p, 400) for p in poses], ptags, f"night/finni/finni-{species}_poses@4x.png")
        reg.setdefault("finni_poses", {
            "_note": "Sleep and joy poses per look (tags sleep-<look>, joy-<look>), one frame each, same scale as "
                     "finni_walk. Wide lying frames live here so they do not widen the walk canvas. "
                     "tools/finni_walk_g7.py"})[f"finni-{species}"] = {
            "sheet": f"hires/night/finni/finni-{species}_poses@4x.png",
            "data": f"hires/night/finni/finni-{species}_poses@4x.json",
            "frame_px": [round(pframe[0] / 4), round(pframe[1] / 4)],
            "tags": [t[0] for t in ptags],
            "source": "Team art (ChatGPT image generation, batch G7, 29.09), one variant per pose; "
                      "tools/finni_walk_g7.py",
            "status": "final",
        }
    REG.write_text(json.dumps(reg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(report, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
