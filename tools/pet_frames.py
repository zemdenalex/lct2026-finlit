"""Pick frames for one pet out of a shared 2x2 ChatGPT grid -> Aseprite file + sheet, like pet_anim.py.

pet_anim.py wants a grid that is all one pet (sleep in, sleep out, awake, variant). Some grids hold
two pets, e.g. fish on the top row and a turtle on the bottom. Here the tiles are chosen by index
(0 1 / 2 3), cleaned on one shared grid, and a missing second sleep frame is made by "breathing".

    python tools/pet_frames.py grid.png --name fish --sleep 0 1 --wake 1
    python tools/pet_frames.py grid.png --name turtle --sleep 2 --wake 3
"""
import argparse
import statistics
import subprocess
import tempfile
from pathlib import Path

from PIL import Image

from finni_gpt import breathe
from pet_anim import ASEPRITE, LUA, ROOT, clean_tile, tiles
from pixel_clean import guess_px


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("grid")
    ap.add_argument("--name", required=True)
    ap.add_argument("--sleep", type=int, nargs="+", required=True, help="1 or 2 tile indices")
    ap.add_argument("--wake", type=int, required=True)
    ap.add_argument("--colors", type=int, default=48)
    ap.add_argument("--px", type=float, help="force the grid; bigger = smaller sprite (match Finni's pixel size)")
    ap.add_argument("--out", default=str(ROOT / "assets" / "pets"))
    a = ap.parse_args()
    ts = tiles(Path(a.grid))
    used = a.sleep + [a.wake]
    n = a.px or statistics.median(guess_px(ts[i]) for i in used)
    clean = {i: clean_tile(ts[i], n, a.colors) for i in set(used)}
    W = max(f.width for f in clean.values()) + 2
    H = max(f.height for f in clean.values()) + 2

    def canvas(f):
        c = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        c.alpha_composite(f, ((W - f.width) // 2, H - 1 - f.height))
        return c

    frames = [canvas(clean[i]) for i in a.sleep]
    if len(frames) == 1:
        frames.append(breathe(frames[0]))
    frames.append(canvas(clean[a.wake]))
    out = Path(a.out)
    out.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp())
    paths = []
    for i, f in enumerate(frames, 1):
        p = tmp / f"f{i}.png"
        f.save(p)
        paths.append(p)
    lua = tmp / "build.lua"
    lua.write_text(LUA, encoding="utf-8")
    ase = out / f"{a.name}.aseprite"
    args = [ASEPRITE, "-b", "--script-param", f"count={len(paths)}", "--script-param", f"out={ase}"]
    for i, p in enumerate(paths, 1):
        args += ["--script-param", f"f{i}={p}"]
    subprocess.run(args + ["--script", str(lua)], check=True)
    subprocess.run([ASEPRITE, "-b", str(ase), "--sheet", str(out / f"{a.name}_sheet.png"),
                    "--data", str(out / f"{a.name}_sheet.json"), "--format", "json-array",
                    "--list-tags", "--sheet-type", "horizontal"], check=True)
    subprocess.run([ASEPRITE, "-b", str(ase), "--scale", "4", "--save-as", str(out / f"{a.name}_preview.gif")], check=True)
    print(f"{a.name}: grid {n:g}px, frame {W}x{H}, frames {len(frames)}")


if __name__ == "__main__":
    main()
