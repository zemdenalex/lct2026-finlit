"""Empty-room patches for bought furniture looks (final, 15.10, docs/final/room-kriterii.md K1).

    python tools/room_empty.py      # assets/hires/room/empty-<stage>@3x.png, then python tools/sync_app_art.py

The room backgrounds (gen-<stage>@3x.png) have the bed, desk and bedside cabinet painted in. A bought look is drawn
in that slot; under it the slot must show the room without the painted piece, or the old bed peeks out ("кровать на
кровать"). There is no empty version of the painted rooms yet (it is an art task), so this builds an interim one:
the slot area is taken from the empty shell (shell-<stage>@3x.png, same layout), colour-matched per channel to the
painted room around the slot (mean/std of a ring), and feathered into it. Only the slot rectangles change.
"""
import json
from pathlib import Path

import numpy as np
from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ROOM = ROOT / "assets" / "hires" / "room"
LAYOUT = ROOT / "content" / "room_layout.json"
SLOTS = ("bed", "desk_chair", "bedside_cabinet")
# Floor slots: the patch is the painted room's own floor, shifted sideways (planks run horizontally, so a row
# shift keeps the perspective). Share of the width; picked so the source is clear floor in all three rooms.
SHIFT = {"bed": 0.36, "desk_chair": -0.27}
GROW = 0.025  # slot grown by this share of the side: the painted pieces stick out of their slots a little
RING = 0.04  # ring around the slot used for colour matching, share of the image side
FEATHER = 6  # source px of soft edge


def main() -> None:
    layout = json.loads(LAYOUT.read_text(encoding="utf-8"))
    for stage, st in layout["stages"].items():
        gen = np.asarray(Image.open(ROOM / f"gen-{stage}@3x.png").convert("RGB")).astype(float)
        shell = np.asarray(Image.open(ROOM / f"shell-{stage}@3x.png").convert("RGB").resize(
            (gen.shape[1], gen.shape[0]))).astype(float)
        h, w = gen.shape[:2]
        out = gen.copy()
        mask = Image.new("L", (w, h), 0)
        for slot in SLOTS:
            r = st["slots"].get(slot)
            if r is None:
                continue
            g = int(GROW * w)
            x0, y0 = max(0, int(r["x"] * w) - g), max(0, int(r["y"] * h) - g)
            x1, y1 = min(w, int((r["x"] + r["w"]) * w) + g), min(h, int((r["y"] + r["h"]) * h) + g)
            if slot in SHIFT:
                dx = int(SHIFT[slot] * w)
                out[y0:y1, x0:x1] = gen[y0:y1, x0 + dx:x1 + dx]
                mask.paste(255, (x0, y0, x1, y1))
                continue
            pad = int(RING * w)
            ring = np.zeros((h, w), bool)
            ring[max(0, y0 - pad):min(h, y1 + pad), max(0, x0 - pad):min(w, x1 + pad)] = True
            ring[y0:y1, x0:x1] = False
            src = shell[y0:y1, x0:x1]
            ref = gen[ring]
            sh = shell[ring]
            # per channel: shell statistics -> painted room statistics around the slot
            matched = (src - sh.mean(0)) / (sh.std(0) + 1e-6) * ref.std(0) + ref.mean(0)
            out[y0:y1, x0:x1] = np.clip(matched, 0, 255)
            mask.paste(255, (x0, y0, x1, y1))
        soft = np.asarray(mask.filter(ImageFilter.GaussianBlur(FEATHER))).astype(float)[..., None] / 255
        alpha = soft
        res = gen * (1 - alpha) + out * alpha
        Image.fromarray(res.astype(np.uint8)).save(ROOM / f"empty-{stage}@3x.png", optimize=True)
        print(f"empty-{stage}@3x.png")


if __name__ == "__main__":
    main()
