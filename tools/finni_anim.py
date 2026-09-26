"""Finni animations drawn in code -> Aseprite file with tags + sprite sheet + GIF preview.

Tags: idle (breathing, ping-pong), blink, walk (4 phases). Same Aseprite pipeline as pet_anim.py.

    python tools/finni_anim.py --kind a1 --fur fur_orange
      -> assets/finni/finni-a1.aseprite, _sheet.png/.json, _preview.gif
"""
import argparse
import subprocess
import tempfile
from pathlib import Path

from finni_sprite import finni
from pet_anim import ASEPRITE, ROOT

LUA = r'''
local n = tonumber(app.params.count)
local first = Image{ fromFile = app.params.f1 }
local spr = Sprite(first.width, first.height, ColorMode.RGB)
spr.cels[1].image = first
for i = 2, n do
  local fr = spr:newEmptyFrame(i)
  spr:newCel(spr.layers[1], fr, Image{ fromFile = app.params["f" .. i] }, Point(0, 0))
end
local durs = { 0.5, 0.5, 0.08, 0.14, 0.14, 0.14, 0.14 }
for i = 1, n do spr.frames[i].duration = durs[i] end
local t1 = spr:newTag(1, 2); t1.name = "idle"; t1.aniDir = AniDir.PING_PONG
local t2 = spr:newTag(3, 3); t2.name = "blink"
local t3 = spr:newTag(4, 7); t3.name = "walk"
spr:saveAs(app.params.out)
'''


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--kind", default="a1")
    ap.add_argument("--fur", default="fur_orange")
    a = ap.parse_args()
    frames = [finni(a.kind, a.fur), finni(a.kind, a.fur, bob=1), finni(a.kind, a.fur, blink=True)]
    frames += [finni(a.kind, a.fur, step=s, bob=1 if s % 2 else 0) for s in range(4)]
    out = ROOT / "assets" / "finni"
    out.mkdir(parents=True, exist_ok=True)
    tmp = Path(tempfile.mkdtemp())
    args = [ASEPRITE, "-b", "--script-param", f"count={len(frames)}"]
    for i, f in enumerate(frames):
        p = tmp / f"f{i + 1}.png"
        f.save(p)
        args += ["--script-param", f"f{i + 1}={p}"]
    ase = out / f"finni-{a.kind}.aseprite"
    lua = tmp / "build.lua"
    lua.write_text(LUA, encoding="utf-8")
    subprocess.run(args + ["--script-param", f"out={ase}", "--script", str(lua)], check=True)
    base = out / f"finni-{a.kind}"
    subprocess.run([ASEPRITE, "-b", str(ase), "--sheet", f"{base}_sheet.png", "--data", f"{base}_sheet.json",
                    "--format", "json-array", "--list-tags", "--sheet-type", "horizontal"], check=True)
    subprocess.run([ASEPRITE, "-b", str(ase), "--scale", "4", "--save-as", f"{base}_preview.gif"], check=True)
    print("written", base)


if __name__ == "__main__":
    main()
