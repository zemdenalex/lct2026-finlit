"""Build the high-resolution world art from the team's ChatGPT uploads (27.09).

    python tools/hires_art.py "<H004>/ref/generacii-2026-09-27" <scratch dir>

The product owner (28.09): world, room and hero are pixel art, but high res — not chunky 8/16-bit.
So nothing here snaps to a pixel grid: tiles are cut by `pixel_clean.py --hires` (background off,
trimmed), then downscaled with LANCZOS to a fixed density and written to `assets/hires/`.

Density lives in the file name: `name@4x.png` = 4 source px per logical px. The app reads it
(`artDensity` in lib/core/art/sprite_anim.dart), shows the file at px / density and downscales
with FilterQuality.medium. Logical sizes stay close to the old art, so layouts do not move.

Upload index = position in the sorted file list of the uploads folder. The Kremlin tiles
(#17/#18 bottom row) are never used.
"""
import json
import shutil
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from pixel_clean import clean_hires, split_grid  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "hires"


def tiles(src: list[Path], work: Path, i: int, rooms: bool = False) -> list[Image.Image]:
    """Upload #i → its tiles (2×2 grid, or a side-by-side room pair), background off."""
    p = work / f"u{i:02d}.png"
    if not p.exists():
        shutil.copy(src[i], p)
    out = []
    for t in split_grid(p, 1, 2) if rooms else split_grid(p, 2):
        hi = t.with_name(f"{t.stem}_hi.png")
        if not hi.exists():
            clean_hires(t, 60, rooms, 4000)
        out.append(Image.open(hi).convert("RGBA"))
    return out


def breathe(im: Image.Image, k: float = 0.985) -> Image.Image:
    """Second idle frame: the same pose 1.5 % lower, feet fixed — reads as breathing."""
    h = round(im.height * k)
    out = Image.new("RGBA", im.size)
    out.paste(im.resize((im.width, h), Image.LANCZOS), (0, im.height - h))
    return out


def save(im: Image.Image, rel: str) -> str:
    p = OUT / rel
    p.parent.mkdir(parents=True, exist_ok=True)
    im.save(p, optimize=True)
    return f"hires/{rel}"


def sheet(frames: list[tuple[Image.Image, int]], tags: list[tuple[str, int, int, str]],
          scale: float, rel: str, per_row: int = 6) -> tuple[str, str, list[int]]:
    """Frames on one canvas each (bottom-centre aligned, so feet do not jump), in rows.

    Writes an Aseprite json-array next to the png. Returns (png, json, frame size in px).
    """
    ims = [im.resize((round(im.width * scale), round(im.height * scale)), Image.LANCZOS)
           for im, _ in frames]
    fw, fh = max(i.width for i in ims), max(i.height for i in ims)
    cols = min(per_row, len(ims))
    rows = (len(ims) + cols - 1) // cols
    out = Image.new("RGBA", (fw * cols, fh * rows))
    meta_frames = []
    for n, (im, (_, dur)) in enumerate(zip(ims, frames)):
        x, y = (n % cols) * fw, (n // cols) * fh
        out.paste(im, (x + (fw - im.width) // 2, y + fh - im.height), im)
        meta_frames.append({
            "filename": f"{Path(rel).stem} {n}",
            "frame": {"x": x, "y": y, "w": fw, "h": fh},
            "rotated": False, "trimmed": False,
            "spriteSourceSize": {"x": 0, "y": 0, "w": fw, "h": fh},
            "sourceSize": {"w": fw, "h": fh},
            "duration": dur,
        })
    png = save(out, rel)
    data = {"frames": meta_frames, "meta": {
        "app": "tools/hires_art.py", "image": Path(rel).name, "format": "RGBA8888",
        "size": {"w": out.width, "h": out.height}, "scale": "1",
        "frameTags": [{"name": n, "from": a, "to": b, "direction": d} for n, a, b, d in tags],
    }}
    jrel = rel.replace(".png", ".json")
    (OUT / jrel).write_text(json.dumps(data, indent=1), encoding="utf-8")
    return png, f"hires/{jrel}", [fw, fh]


def idle_tags(n: int) -> list[tuple[str, int, int, str]]:
    return [(f"idle-{i + 1}", 2 * i, 2 * i + 1, "pingpong") for i in range(n)]


def main() -> None:
    src = sorted(Path(sys.argv[1]).glob("*.png"))
    work = Path(sys.argv[2])
    work.mkdir(parents=True, exist_ok=True)
    if len(src) != 35:
        sys.exit(f"expected 35 uploads, got {len(src)}")
    report = {}

    # Finni: logical height ~117 like the old sheets → 468 px at @4x.
    fin_h = 468
    # a1 — the creature species: 4 looks = 4 uploads, top-left tile (idle, blue hoodie).
    a1 = [tiles(src, work, i) for i in (22, 24, 19, 25)]  # leaf, grey, pink, white
    k = fin_h / max(t[0].height for t in a1)
    frames = []
    for t in a1:
        frames += [(t[0], 500), (breathe(t[0]), 500)]
    frames += [(a1[0][0], 220), (a1[0][1], 220)]  # walk: idle ↔ step of look 1
    report["finni-a1"] = sheet(frames, idle_tags(4) + [("walk", 8, 9, "forward")], k,
                               "finni/finni-a1_sheet@4x.png")
    report["finni-a1-looks"] = [
        save(t[0].resize((round(t[0].width * k), round(t[0].height * k)), Image.LANCZOS),
             f"finni/finni-a1-{n + 1}@4x.png") for n, t in enumerate(a1)]

    # a2 — the raccoon: 5 uploads of one raccoon, poses idle / wave / walk / jump per tile.
    rc = [tiles(src, work, i) for i in (0, 1, 2, 3)]
    k = fin_h / max(t[0].height for t in rc)
    frames = []
    for t in rc:
        frames += [(t[0], 500), (breathe(t[0]), 500)]
    frames += [(rc[0][1], 900), (rc[0][0], 220), (rc[0][2], 220), (rc[0][3], 600)]
    report["finni-a2"] = sheet(
        frames, idle_tags(4) + [("wave", 8, 8, "forward"), ("walk", 9, 10, "forward"),
                                ("jump", 11, 11, "forward")], k, "finni/finni-a2_sheet@4x.png")
    report["finni-a2-looks"] = [
        save(t[0].resize((round(t[0].width * k), round(t[0].height * k)), Image.LANCZOS),
             f"finni/finni-a2-{n + 1}@4x.png") for n, t in enumerate(rc)]

    # Pets @8x: a cat ~58 logical px wide (old one 42), sleep = breathing pair, wake = awake tile.
    for pid, i, name in (("pet_kitten", 7, "cat"), ("pet_frog", 12, "frog")):
        t = tiles(src, work, i)
        k = 464 / t[0].width
        report[pid] = sheet([(t[0], 700), (breathe(t[0], 0.97), 700), (t[2], 800)],
                            [("sleep", 0, 1, "pingpong"), ("wake", 2, 2, "forward")], k,
                            f"pets/{name}_sheet@8x.png")

    # Buildings @4x, within 120 × 84 logical px: the old ones were ~115 × 75. Taller houses cover
    # the building behind them on the 2:1 map (the park behind the home stopped taking taps).
    # Towers 90 × 130 — no map slot yet.
    b17 = tiles(src, work, 17)  # top row only: market stall, green-roof shop
    b28 = tiles(src, work, 28)  # stalinka, khrushchyovka, Moscow-City x2
    for name, im, box in (("market", b17[0], (480, 336)), ("shop", b17[1], (480, 336)),
                          ("stalinka", b28[0], (480, 336)), ("khrushchyovka", b28[1], (480, 336)),
                          ("city-tower-a", b28[2], (360, 520)), ("city-tower-b", b28[3], (360, 520))):
        k = min(box[0] / im.width, box[1] / im.height)
        report[name] = save(im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS),
                            f"city/{name}@4x.png")

    # Rooms @3x, native resolution (627 × 1112 → 209 × 371 logical).
    r30 = tiles(src, work, 30, rooms=True)
    r31 = tiles(src, work, 31, rooms=True)
    for name, im in (("village", r30[0]), ("town", r30[1]), ("moscow", r31[1])):
        report[f"room-{name}"] = save(im.convert("RGB"), f"room/room-{name}@3x.png")

    total = sum(p.stat().st_size for p in OUT.rglob("*") if p.is_file())
    print(json.dumps(report, indent=1))
    print(f"assets/hires: {total / 1e6:.2f} MB")


if __name__ == "__main__":
    main()
