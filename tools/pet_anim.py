"""2x2 ChatGPT pet answer -> aligned animation frames -> Aseprite file + sprite sheet.

The batch prompt asks for: tile 1 breathing in, tile 2 breathing out, tile 3 awake, tile 4 a colour
variant. Cleaning every tile on its own gives each a slightly different grid and bounding box, and
the animation jitters. Here all tiles share ONE grid size and are anchored bottom-centre on one
canvas, then Aseprite (batch mode, Lua) builds tags `sleep` (1-2, ping-pong) and `wake` (3) and
exports a sheet + JSON the game can read.

    python tools/pet_anim.py path/to/cat-grid.png --name cat
      -> assets/pets/cat.aseprite, cat_sheet.png, cat_sheet.json, cat_variant.png, cat_preview.gif

Needs Pillow and Aseprite (Steam path below, or ASEPRITE env var).
"""
import argparse
import os
import statistics
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).parent))
from pixel_clean import downscale_mode, drop_orphans, guess_px, remove_bg  # noqa: E402

ASEPRITE = os.environ.get("ASEPRITE", r"C:\Program Files (x86)\Steam\steamapps\common\Aseprite\Aseprite.exe")
ROOT = Path(__file__).resolve().parents[1]

LUA = r'''
local frames = {}
for i = 1, tonumber(app.params.count) do frames[i] = app.params["f" .. i] end
local first = Image{ fromFile = frames[1] }
local spr = Sprite(first.width, first.height, ColorMode.RGB)
spr.cels[1].image = first
for i = 2, #frames do
  local fr = spr:newEmptyFrame(i)
  spr:newCel(spr.layers[1], fr, Image{ fromFile = frames[i] }, Point(0, 0))
end
spr.frames[1].duration = 0.6
spr.frames[2].duration = 0.6
if #frames >= 3 then spr.frames[3].duration = 0.8 end
local sleep = spr:newTag(1, 2); sleep.name = "sleep"; sleep.aniDir = AniDir.PING_PONG
if #frames >= 3 then local wake = spr:newTag(3, 3); wake.name = "wake" end
spr:saveAs(app.params.out)
'''


def tiles(path: Path):
    im = Image.open(path).convert("RGBA")
    tw, th = im.width // 2, im.height // 2
    ix, iy = int(tw * 0.03), int(th * 0.03)
    return [im.crop((c * tw + ix, r * th + iy, (c + 1) * tw - ix, (r + 1) * th - iy)) for r in range(2) for c in range(2)]


def clean_tile(tile: Image.Image, n: float, colors: int) -> Image.Image:
    small = remove_bg(downscale_mode(tile, n), 60)
    alpha = small.getchannel("A").point(lambda a: 255 if a > 128 else 0)
    # Octree, not median cut: median cut splits by population and merges small accents (the gold
    # coin in Finni's hand came out brown); octree keeps them.
    rgb = small.convert("RGB").quantize(colors=colors, method=Image.Quantize.FASTOCTREE,
                                        dither=Image.Dither.NONE).convert("RGB")
    out = rgb.convert("RGBA")
    out.putalpha(alpha)
    out = drop_orphans(out)
    return out.crop(out.getbbox()) if out.getbbox() else out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("grid")
    ap.add_argument("--name", required=True)
    ap.add_argument("--colors", type=int, default=32)
    ap.add_argument("--px", type=float, help="force the grid; bigger = smaller sprite (match Finni's pixel size)")
    ap.add_argument("--out", default=str(ROOT / "assets" / "pets"))
    a = ap.parse_args()
    ts = tiles(Path(a.grid))
    n = a.px or statistics.median(guess_px(t) for t in ts)      # one grid for every frame
    frames = [clean_tile(t, n, a.colors) for t in ts]
    W = max(f.width for f in frames[:3]) + 2
    H = max(f.height for f in frames[:3]) + 2
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp())
    paths = []
    for i, f in enumerate(frames[:3]):
        canvas = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        canvas.alpha_composite(f, ((W - f.width) // 2, H - 1 - f.height))   # bottom-centre anchor
        p = tmp / f"f{i + 1}.png"
        canvas.save(p)
        paths.append(p)
    frames[3].save(out / f"{a.name}_variant.png")
    lua = tmp / "build.lua"
    lua.write_text(LUA, encoding="utf-8")
    ase = out / f"{a.name}.aseprite"
    args = [ASEPRITE, "-b", "--script-param", f"count={len(paths)}", "--script-param", f"out={ase}"]
    for i, p in enumerate(paths):
        args += ["--script-param", f"f{i + 1}={p}"]
    subprocess.run(args + ["--script", str(lua)], check=True)
    subprocess.run([ASEPRITE, "-b", str(ase), "--sheet", str(out / f"{a.name}_sheet.png"),
                    "--data", str(out / f"{a.name}_sheet.json"), "--format", "json-array",
                    "--list-tags", "--sheet-type", "horizontal"], check=True)
    subprocess.run([ASEPRITE, "-b", str(ase), "--scale", "4", "--save-as", str(out / f"{a.name}_preview.gif")], check=True)
    print(f"{a.name}: grid {n:g}px, frame {W}x{H}, -> {ase.name}, {a.name}_sheet.png/json")


if __name__ == "__main__":
    main()
