"""Night run 29.09: PLACEHOLDER walk frames for all 12 Finni looks (3 species x 4 looks), no GPU.

    python tools/finni_walk_night.py     # then: python tools/sync_app_art.py

Until now only look 1 of finni-a1 and finni-a2 had a `walk` tag; the other ten looks glided. There is no
walking pose drawn for them, so the frames are derived from each look's standing picture in code (the same
idea as tools/finni_sprite.py `step`): find the gap between the legs, then a four-frame cycle
  0 standing   1 back leg lifted + body up   2 standing (body 1 px lower)   3 front leg lifted + body up.
Look 1 of a1/a2 keeps its real two-frame walk from the ChatGPT uploads (copied from the existing sheet).
finni-a3 has no hi-res art (draft, 70 x 101): its looks are enlarged 4x with nearest neighbour.

Output: assets/hires/night/finni/finni-aX_walk@4x.png + .json (tags walk-1..walk-4), registered as
`finni_walk.finni-aX` (status placeholder), the existing `finni` entries are not touched.
The app plays them with tag 'walk-<look number>' of that sheet (same json format as `finni`).
"""
import json
import sys
from pathlib import Path

import numpy as np
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hires_art  # noqa: E402
from hires_art import sheet  # noqa: E402

ROOT = hires_art.ROOT
REG = ROOT / "assets" / "registry.json"


def leg_gap(im: Image.Image) -> tuple[int, int]:
    """(hip row, column of the gap between the legs) of a standing figure."""
    a = np.array(im)[:, :, 3] > 0
    h, w = a.shape
    hip = int(h * 0.62)
    band = a[int(h * 0.74):int(h * 0.90)].sum(axis=0).astype(float)
    lo, hi = int(w * 0.3), int(w * 0.7)
    # smooth, then the emptiest column of the central part
    sm = np.convolve(band, np.ones(5) / 5, mode="same")
    return hip, lo + int(np.argmin(sm[lo:hi]))


def frames_for(im: Image.Image) -> list[Image.Image]:
    im = im.convert("RGBA")
    w, h = im.size
    hip, gx = leg_gap(im)
    bob = max(2, round(h * 0.02))
    lift = max(3, round(h * 0.035))
    fwd = round(w * 0.03)

    def step(side: str | None, body_up: int) -> Image.Image:
        out = Image.new("RGBA", im.size)
        legs = im.crop((0, hip, w, h))
        ls = int(h * 0.84)  # only shoes and ankles are lifted: the tail and trousers above stay whole
        r = round(w * 0.22)
        x0, x1, x2 = max(0, gx - r), gx, min(w, gx + r)
        base = legs.copy()
        base.paste((0, 0, 0, 0), (x0, ls - hip, x2, legs.height))
        out.alpha_composite(base, (0, hip))
        feet = im.crop((0, ls, w, h))
        lp, rp = feet.crop((x0, 0, x1, feet.height)), feet.crop((x1, 0, x2, feet.height))
        dl = -lift if side == "left" else 0
        dr = -lift if side == "right" else 0
        out.alpha_composite(lp, (x0 + (fwd if side == "left" else 0), ls + dl))
        out.alpha_composite(rp, (x1 + (fwd if side == "right" else 0), ls + dr))
        body = im.crop((0, 0, w, hip + body_up))
        out.alpha_composite(body, (0, -body_up))
        return out

    return [im, step("left", bob), step(None, 0).transform(im.size, Image.AFFINE, (1, 0, 0, 0, 1, -1)),
            step("right", bob)]


def main() -> None:
    reg = json.loads(REG.read_text(encoding="utf-8"))
    for species in ("a1", "a2", "a3"):
        entry = reg["finni"][f"finni-{species}"]
        if species == "a3":
            looks = [Image.open(ROOT / "assets" / p).convert("RGBA") for p in entry["looks"]]
            looks = [i.resize((i.width * 4, i.height * 4), Image.NEAREST) for i in looks]
        else:
            looks = [Image.open(ROOT / "assets" / p).convert("RGBA") for p in entry["looks"]]
        frames, tags = [], []
        for n, look in enumerate(looks, 1):
            if n == 1 and species != "a3":
                old = json.loads((ROOT / "assets" / entry["data"]).read_text(encoding="utf-8"))
                walk = next(t for t in old["meta"]["frameTags"] if t["name"] == "walk")
                sh = Image.open(ROOT / "assets" / entry["sheet"]).convert("RGBA")
                seq = []
                for i in range(walk["from"], walk["to"] + 1):
                    r = old["frames"][i]["frame"]
                    seq.append(sh.crop((r["x"], r["y"], r["x"] + r["w"], r["y"] + r["h"])))
                durs = [220] * len(seq)
            else:
                seq, durs = frames_for(look), [160, 160, 160, 160]
            tags.append((f"walk-{n}", len(frames), len(frames) + len(seq) - 1, "forward"))
            frames += list(zip(seq, durs))
        png, data, frame = sheet(frames, tags, 1.0, f"night/finni/finni-{species}_walk@4x.png", per_row=4)
        reg.setdefault("finni_walk", {"_note": "PLACEHOLDER walk frames per look (night 29.09): tag walk-<look>. Not in `finni` so lists over all species keep working. tools/finni_walk_night.py"})[f"finni-{species}"] = {
            "sheet": png, "data": data, "frame_px": [round(frame[0] / 4), round(frame[1] / 4)],
            "tags": [t[0] for t in tags],
            "source": ("PLACEHOLDER (night 29.09): walk-1 = the real walk of look 1 from the ChatGPT uploads; "
                       if species != "a3" else "PLACEHOLDER (night 29.09): ") +
                      "other looks derived in code from the standing picture (tools/finni_walk_night.py); "
                      "final walk frames come from Denis",
            "status": "placeholder",
        }
        print(species, png, frame, len(frames))
    REG.write_text(json.dumps(reg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
