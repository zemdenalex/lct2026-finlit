"""ChatGPT Finni grids -> cleaned sprites, one per look, with an idle (breathing) animation.

Denis, 26.09: "finni should be closer to what chatgpt generated than yours". So the sprites come
from the ChatGPT 2x2 grids themselves, cleaned the same way as the pets (pet_anim.py): all four
tiles of a grid share ONE pixel grid and are anchored bottom-centre, so looks swap without jumping.

Each tile of a "looks" grid becomes one look (skin) of that species. A "turnaround" grid
(front, side, back, step) gives a 2-frame walk: side <-> step; a "walk" grid (prompt 18) gives 4 frames.

    python tools/finni_gpt.py --species a2 --looks "<raccoon grid>.png"
    python tools/finni_gpt.py --species a1 --looks "<creature grid>.png" --turn "<turnaround grid>.png"
      -> assets/finni/gpt/finni-a2-1..4.png, finni-a2.aseprite (tags idle-1..4[, walk]), _sheet.png/.json

Needs Pillow and Aseprite (see pet_anim.py).
"""
import argparse
import statistics
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

from pet_anim import ASEPRITE, ROOT, clean_tile, tiles
from pixel_clean import guess_px

LUA = r'''
local n = tonumber(app.params.count)
local first = Image{ fromFile = app.params.f1 }
local spr = Sprite(first.width, first.height, ColorMode.RGB)
spr.cels[1].image = first
for i = 2, n do
  local fr = spr:newEmptyFrame(i)
  spr:newCel(spr.layers[1], fr, Image{ fromFile = app.params["f" .. i] }, Point(0, 0))
end
for i = 1, n do spr.frames[i].duration = 0.5 end
local looks = tonumber(app.params.looks)
for k = 1, looks do
  local t = spr:newTag(2 * k - 1, 2 * k); t.name = "idle-" .. k; t.aniDir = AniDir.PING_PONG
end
if n > 2 * looks then
  for i = 2 * looks + 1, n do spr.frames[i].duration = 0.22 end
  local w = spr:newTag(2 * looks + 1, n); w.name = "walk"
end
spr:saveAs(app.params.out)
'''


def breathe(im: Image.Image) -> Image.Image:
    """Inhale frame: everything above the waist sinks 1 px, legs stay put."""
    waist = int(im.height * 0.58)
    out = im.copy()
    top = im.crop((0, 0, im.width, waist))
    out.paste((0, 0, 0, 0), (0, 0, im.width, waist + 1))
    out.alpha_composite(top, (0, 1))
    return out


def cleaned(grid: Path, colors: int):
    ts = tiles(grid)
    n = statistics.median(guess_px(t) for t in ts)
    return [clean_tile(t, n, colors) for t in ts], n


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--species", required=True)
    ap.add_argument("--looks", required=True, help="2x2 grid: four looks of one species, same pose")
    ap.add_argument("--turn", help="2x2 grid: front, side, back, step (gives a 2-frame walk)")
    ap.add_argument("--walk", help="2x2 grid: 4-frame walk cycle in profile (prompt 18); wins over --turn")
    ap.add_argument("--colors", type=int, default=32)
    ap.add_argument("--out", default=str(ROOT / "assets" / "finni" / "gpt"))
    a = ap.parse_args()
    looks, n = cleaned(Path(a.looks), a.colors)
    walk = []
    if a.turn:
        turn, _ = cleaned(Path(a.turn), a.colors)
        walk = [turn[1], turn[3]]
    if a.walk:
        walk, _ = cleaned(Path(a.walk), a.colors)
    W = max(f.width for f in looks + walk) + 2
    H = max(f.height for f in looks + walk) + 2

    def canvas(f):
        c = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        c.alpha_composite(f, ((W - f.width) // 2, H - 1 - f.height))
        return c

    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp())
    frames = []
    for k, f in enumerate(looks, 1):
        c = canvas(f)
        c.save(out / f"finni-{a.species}-{k}.png")
        frames += [c, breathe(c)]
    frames += [canvas(f) for f in walk]
    paths = []
    for i, f in enumerate(frames, 1):
        p = tmp / f"f{i}.png"
        f.save(p)
        paths.append(p)
    lua = tmp / "build.lua"
    lua.write_text(LUA, encoding="utf-8")
    ase = out / f"finni-{a.species}.aseprite"
    args = [ASEPRITE, "-b", "--script-param", f"count={len(paths)}", "--script-param", f"looks={len(looks)}",
            "--script-param", f"out={ase}"]
    for i, p in enumerate(paths, 1):
        args += ["--script-param", f"f{i}={p}"]
    subprocess.run(args + ["--script", str(lua)], check=True)
    subprocess.run([ASEPRITE, "-b", str(ase), "--sheet", str(out / f"finni-{a.species}_sheet.png"),
                    "--data", str(out / f"finni-{a.species}_sheet.json"), "--format", "json-array",
                    "--list-tags", "--sheet-type", "horizontal"], check=True)
    subprocess.run([ASEPRITE, "-b", str(ase), "--scale", "3", "--save-as", str(out / f"finni-{a.species}_preview.gif")],
                   check=True)
    print(f"finni-{a.species}: grid {n:g}px, frame {W}x{H}, looks {len(looks)}, walk {len(walk)} frames")


if __name__ == "__main__":
    main()
