"""Code-drawn side-view room (screen S1): the layout we want, for SDXL img2img to paint over.

Front-on cross-section, ChillPulse-like: back wall, night window, desk with a lamp, bed, shelf,
rug. Finni and the pet are NOT drawn: they are separate sprites placed into slots on top, so the
middle of the floor stays free for them. 180 x 112 native = exactly 360 dp at x2 on a 360 dp
phone; x8 (1440 x 896) is the SDXL init.

    python tools/room_side.py      # -> assets/gen-test/room-geo/room.png (+ _x8 init, slots.json)
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw

W, H = 180, 112
FLOOR = 86                      # y where the back wall meets the floor


def shade(hexc, k):
    c = [int(hexc[i:i + 2], 16) for i in (1, 3, 5)]
    c = [v * (1 + k) if k < 0 else v + (255 - v) * k for v in c]
    return tuple(max(0, min(255, round(v))) for v in c)


def room():
    im = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(im)
    wall, wood = "#8a5a44", "#9a6a3e"
    d.rectangle((0, 0, W, FLOOR), fill=shade(wall, 0))
    for x in range(0, W, 12):                                          # wall planks
        d.line((x, 6, x, FLOOR), fill=shade(wall, -0.12))
    d.rectangle((0, 0, W, 5), fill=shade("#5a3a2a", 0))               # ceiling beam
    d.rectangle((0, FLOOR - 4, W, FLOOR), fill=shade(wall, -0.3))      # skirting
    d.rectangle((0, FLOOR, W, H), fill=shade(wood, 0))                 # floor
    for y in range(FLOOR + 5, H, 6):
        d.line((0, y, W, y), fill=shade(wood, -0.15))

    # night window with a city far away
    wx0, wy0, wx1, wy1 = 62, 16, 118, 58
    d.rectangle((wx0 - 3, wy0 - 3, wx1 + 3, wy1 + 3), fill=shade("#5a3a2a", 0))
    d.rectangle((wx0, wy0, wx1, wy1), fill=shade("#2b3a6b", 0))
    d.rectangle((wx0, wy0 + 26, wx1, wy1), fill=shade("#3a4a80", 0))
    for bx, bh in ((64, 10), (72, 16), (82, 8), (90, 14), (100, 11), (108, 18)):
        d.rectangle((bx, wy1 - bh, bx + 7, wy1), fill=shade("#1e2748", 0))
        for yy in range(wy1 - bh + 2, wy1 - 1, 4):
            d.point((bx + 2, yy), fill=shade("#f5c84c", 0))
    for sx, sy in ((68, 20), (80, 24), (96, 19), (110, 23), (104, 28)):
        d.point((sx, sy), fill=(255, 250, 220))
    d.ellipse((106, 19, 112, 25), fill=shade("#f3e3a0", 0))            # moon
    d.line(((wx0 + wx1) // 2, wy0, (wx0 + wx1) // 2, wy1), fill=shade("#5a3a2a", 0), width=2)
    d.rectangle((wx0 - 5, wy1 + 3, wx1 + 5, wy1 + 6), fill=shade("#6b4430", 0))     # sill
    d.rectangle((wx0 - 10, wy0 - 5, wx0 - 4, wy1 + 2), fill=shade("#c2573f", 0))    # curtains
    d.rectangle((wx1 + 4, wy0 - 5, wx1 + 10, wy1 + 2), fill=shade("#c2573f", -0.15))

    # desk + lamp + books on the left
    d.rectangle((6, 60, 50, 64), fill=shade(wood, 0.1))
    d.rectangle((9, 64, 12, FLOOR + 6), fill=shade(wood, -0.2))
    d.rectangle((44, 64, 47, FLOOR + 6), fill=shade(wood, -0.2))
    d.rectangle((30, 64, 46, 76), fill=shade(wood, -0.05))            # drawer
    d.polygon([(12, 46), (24, 46), (21, 38), (15, 38)], fill=shade("#f5c84c", 0.2))   # lamp shade
    d.rectangle((17, 46, 18, 59), fill=shade("#5a3a2a", 0))
    d.ellipse((13, 57, 23, 61), fill=shade("#5a3a2a", 0))
    for i, c in enumerate(("#3f8f8a", "#d9534f", "#e9c46a")):          # books
        d.rectangle((32 + i * 4, 50, 34 + i * 4, 59), fill=shade(c, 0))

    # shelf with a plant and a piggy bank, above the desk
    d.rectangle((8, 26, 48, 28), fill=shade(wood, 0.05))
    d.rectangle((14, 17, 22, 25), fill=shade("#b8563f", 0))           # pot
    d.ellipse((11, 9, 25, 19), fill=shade("#5aa84e", 0))
    d.ellipse((32, 18, 44, 25), fill=shade("#f2a0b0", 0))             # piggy bank
    d.rectangle((37, 17, 39, 18), fill=shade("#8a4a5a", 0))

    # bed on the right
    d.rectangle((128, 62, 176, 76), fill=shade("#e8eef5", 0))         # mattress
    d.rectangle((128, 58, 176, 70), fill=shade("#5b8fd0", 0))         # blanket
    d.rectangle((166, 52, 178, 62), fill=shade("#fff8ea", 0))         # pillow
    d.rectangle((174, 40, 178, FLOOR + 6), fill=shade(wood, -0.1))     # headboard
    d.rectangle((126, 54, 129, FLOOR + 6), fill=shade(wood, -0.1))
    d.rectangle((128, 76, 176, 80), fill=shade(wood, -0.2))

    # rug in the middle of the floor (Finni's spot)
    d.ellipse((58, FLOOR + 6, 124, FLOOR + 22), fill=shade("#d9a441", 0), outline=shade("#a0643a", 0))
    d.ellipse((66, FLOOR + 9, 116, FLOOR + 19), fill=shade("#e9c46a", 0))
    return im


# Slot anchors (bottom-centre of the sprite, native px) for the app to place sprites into.
SLOTS = {
    "finni": {"x": 91, "y": FLOOR + 16, "note": "stands on the rug"},
    "pet_bed": {"x": 150, "y": 60, "note": "sleeping pet on the blanket"},
    "pet_floor": {"x": 56, "y": FLOOR + 18, "note": "pet by the desk when awake"},
    "item_sill": {"x": 90, "y": 61, "note": "small purchased item on the window sill"},
}

if __name__ == "__main__":
    out = Path(__file__).resolve().parents[1] / "assets" / "gen-test" / "room-geo"
    out.mkdir(parents=True, exist_ok=True)
    im = room()
    im.save(out / "room.png")
    im.resize((W * 8, H * 8), Image.NEAREST).save(out / "room_x8.png")
    (out / "slots.json").write_text(json.dumps({"size": [W, H], "slots": SLOTS}, indent=2), encoding="utf-8")
    print("written to", out)
