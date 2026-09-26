"""Code-drawn isometric building geometry: the shape we want, for SDXL img2img to paint over.

SDXL alone turns "pet shop" into a market stall. Here the building is drawn exactly (2:1 pixel
isometry, walls, roof, door, windows, awning, sign) on a small canvas, then scaled up with
nearest neighbour to 1024 as the init image. Light comes from the upper left: the left wall is
the lit one, the right wall is in shade.

    python tools/iso_building.py            # -> assets/gen-test/iso-geo/<name>.png (+ _x8 init)
"""
from pathlib import Path

from PIL import Image, ImageDraw

S = 128                      # native canvas; x8 = 1024 for SDXL
TW, TH = 6, 3                # one world unit = 6 px across, 3 px down (2:1 isometry)
ZS = 1.5                     # height units scale with the tile so walls keep their proportion
CX, CY = 62, 46


def P(x, y, z):
    return (round(CX + (x - y) * TW / 2), round(CY + (x + y) * TH / 2 - z * ZS))


def shade(hexc, k):
    c = [int(hexc[i:i + 2], 16) for i in (1, 3, 5)]
    c = [v * (1 + k) if k < 0 else v + (255 - v) * k for v in c]
    return tuple(max(0, min(255, round(v))) for v in c)


class Building:
    def __init__(self, w, d, h):
        self.im = Image.new("RGB", (S, S), (255, 255, 255))
        self.dr = ImageDraw.Draw(self.im)
        self.w, self.d, self.h = w, d, h

    def poly(self, pts, col, outline=None):
        self.dr.polygon([P(*p) for p in pts], fill=col, outline=outline)

    def tile(self, pad, col):
        w, d = self.w, self.d
        self.poly([(-pad, -pad, 0), (w + pad, -pad, 0), (w + pad, d + pad, 0), (-pad, d + pad, 0)], shade(col, 0),
                  outline=shade(col, -0.35))

    def walls(self, col):
        w, d, h = self.w, self.d, self.h
        self.poly([(0, d, 0), (w, d, 0), (w, d, h), (0, d, h)], shade(col, 0.12), outline=shade(col, -0.5))   # lit left wall
        self.poly([(w, d, 0), (w, 0, 0), (w, 0, h), (w, d, h)], shade(col, -0.22), outline=shade(col, -0.55))  # shaded right wall

    def gable_roof(self, col, rise):
        w, d, h = self.w, self.d, self.h
        self.poly([(0, d / 2, h + rise), (w, d / 2, h + rise), (w, d + 1, h - 1), (0, d + 1, h - 1)], shade(col, 0.1),
                  outline=shade(col, -0.5))
        self.poly([(w, -1, h - 1), (w, d + 1, h - 1), (w, d / 2, h + rise)], shade(col, -0.25), outline=shade(col, -0.55))

    def flat_roof(self, col, parapet=2):
        w, d, h = self.w, self.d, self.h
        self.poly([(0, 0, h), (w, 0, h), (w, d, h), (0, d, h)], shade(col, 0.05), outline=shade(col, -0.5))
        self.poly([(0, d, h), (w, d, h), (w, d, h + parapet), (0, d, h + parapet)], shade(col, 0.2))
        self.poly([(w, d, h), (w, 0, h), (w, 0, h + parapet), (w, d, h + parapet)], shade(col, -0.15))

    def on_left(self, u0, v0, u1, v1, col, outline=None):      # rectangle on the lit wall (y = d)
        d = self.d
        self.poly([(u0, d, v0), (u1, d, v0), (u1, d, v1), (u0, d, v1)], col, outline)

    def on_right(self, u0, v0, u1, v1, col, outline=None):     # rectangle on the shaded wall (x = w)
        w = self.w
        self.poly([(w, u0, v0), (w, u1, v0), (w, u1, v1), (w, u0, v1)], col, outline)

    def windows_left(self, xs, v0, v1, glass="#f3c46a", frame="#5a3a2a"):
        for u in xs:
            self.on_left(u, v0, u + 3, v1, shade(glass, 0), shade(frame, 0))

    def windows_right(self, ys, v0, v1, glass="#e0a94a", frame="#4a2f22"):
        for u in ys:
            self.on_right(u, v0, u + 3, v1, shade(glass, -0.1), shade(frame, 0))

    def awning_left(self, u0, u1, v, cols):
        d = self.d
        for i, u in enumerate(range(u0, u1)):
            c = shade(cols[i % 2], 0.05)
            self.poly([(u, d, v), (u + 1, d, v), (u + 1, d + 2.5, v - 3), (u, d + 2.5, v - 3)], c)


def pet_shop():
    b = Building(16, 12, 14)
    b.tile(3, "#cfc3ae")
    b.walls("#e8d7b8")
    b.gable_roof("#3f8f8a", 8)
    b.windows_left([2, 11], 5, 10, glass="#9fd3e0")
    b.on_left(6, 0, 10, 9, shade("#8a5a3c", 0), shade("#4a2f22", 0))        # door
    b.awning_left(1, 15, 13, ["#d9534f", "#fff3e6"])
    b.windows_right([3, 8], 5, 10)
    b.on_right(4, 11, 9, 13.5, shade("#f3e3c0", 0), shade("#6b4430", 0))    # sign board
    return b.im


def job_centre():
    b = Building(18, 12, 18)
    b.tile(3, "#c8c4bd")
    b.walls("#9fb2c9")
    b.flat_roof("#5f6f8a")
    b.windows_left([2, 7, 13], 11, 16)
    b.on_left(8, 0, 12, 8, shade("#4a5a78", 0), shade("#2a3346", 0))        # glass door
    b.on_left(2, 2, 6, 8, shade("#8a5a3c", 0), shade("#4a2f22", 0))         # notice board
    for u in (2.5, 4):
        b.on_left(u, 4, u + 1.2, 7, shade("#fff8ea", 0))
    b.windows_right([2, 7], 5, 10)
    b.windows_right([2, 7], 11, 16)
    return b.im


def grocery():
    b = Building(16, 12, 13)
    b.tile(3, "#cfc3ae")
    b.walls("#e9c46a")
    b.gable_roof("#b8563f", 7)
    b.windows_left([1], 4, 10, glass="#f7e3a0")
    b.on_left(7, 0, 11, 9, shade("#6b4430", 0), shade("#3a2418", 0))        # door
    b.awning_left(0, 16, 12, ["#3f8f4a", "#f4efe0"])
    d = b.d
    for i, (u, c) in enumerate(((1, "#e9533f"), (4, "#f2a33a"), (12, "#8cc04a"))):   # fruit crates
        b.poly([(u, d + 2, 0), (u + 2.5, d + 2, 0), (u + 2.5, d + 2, 2.5), (u, d + 2, 2.5)], shade("#9a6a3a", 0.1))
        b.poly([(u, d + 1, 2.5), (u + 2.5, d + 1, 2.5), (u + 2.5, d + 3, 2.5), (u, d + 3, 2.5)], shade(c, 0))
    b.windows_right([3, 8], 5, 10)
    return b.im


def cinema():
    b = Building(18, 13, 17)
    b.tile(3, "#c8bfb0")
    b.walls("#a6505a")
    b.flat_roof("#6a2f3a", parapet=3)
    b.on_left(7, 0, 12, 9, shade("#3a1f2a", 0), shade("#1f1015", 0))         # doors
    b.on_left(4, 10, 15, 14, shade("#f5c84c", 0), shade("#7a5a12", 0))      # marquee
    for u in range(5, 15, 2):
        b.on_left(u, 14, u + 0.8, 14.8, shade("#fff3c4", 0))                # bulbs
    b.on_left(1.5, 2, 5, 8, shade("#e9dcc8", 0), shade("#5a3a2a", 0))       # poster frames
    b.on_left(13.5, 2, 17, 8, shade("#e9dcc8", 0), shade("#5a3a2a", 0))
    b.windows_right([3, 8], 9, 14, glass="#caa0b0")
    return b.im


def home():
    b = Building(14, 12, 12)
    b.tile(3, "#b9c98f")
    b.walls("#f1e2c6")
    b.gable_roof("#c2573f", 9)
    b.windows_left([1.5, 9.5], 5, 9, glass="#f7d98a")
    b.on_left(5.5, 0, 8.5, 8, shade("#7a4a30", 0), shade("#3a2418", 0))     # door
    b.on_left(5, 8.5, 9, 9.5, shade("#c2573f", -0.1))                       # door canopy
    b.windows_right([3, 8], 4, 8, glass="#e8c070")
    w, d, h = b.w, b.d, b.h
    b.poly([(9, 3, h + 3), (11, 3, h + 3), (11, 3, h + 9), (9, 3, h + 9)], shade("#9a5a44", 0.1))   # chimney
    b.poly([(11, 3, h + 3), (11, 5, h + 3), (11, 5, h + 9), (11, 3, h + 9)], shade("#9a5a44", -0.25))
    for u, c in ((0.5, "#e86a8a"), (2.5, "#f4c542"), (11, "#e86a8a")):      # flower pots by the wall
        b.poly([(u, d + 0.5, 0), (u + 1.5, d + 0.5, 0), (u + 1.5, d + 0.5, 1.5), (u, d + 0.5, 1.5)], shade("#a0643a", 0.1))
        b.poly([(u, d, 1.5), (u + 1.5, d, 1.5), (u + 1.5, d + 1.5, 1.5), (u, d + 1.5, 1.5)], shade(c, 0))
    return b.im


def park():
    b = Building(16, 14, 0)
    b.tile(2, "#8cc06a")
    w, d = b.w, b.d
    b.poly([(6, -2, 0), (9, -2, 0), (9, d + 2, 0), (6, d + 2, 0)], shade("#e2cf9e", 0))   # path
    b.poly([(-2, 6, 0), (w + 2, 6, 0), (w + 2, 8.5, 0), (-2, 8.5, 0)], shade("#e2cf9e", 0))
    b.poly([(6.5, 6.2, 0), (8.5, 6.2, 0), (8.5, 8.3, 0), (6.5, 8.3, 0)], shade("#7fb6d6", 0))   # pond
    for x, y, c in ((2, 2, "#4f9a4a"), (12, 2, "#5aa84e"), (2, 11, "#5aa84e"), (13, 11, "#4f9a4a")):
        b.poly([(x, y, 0), (x + 1, y, 0), (x + 1, y, 5), (x, y, 5)], shade("#7a4f30", 0))       # trunk
        for k, r in enumerate((3, 2.3, 1.4)):                                                   # crown tiers
            z = 5 + k * 2.2
            b.poly([(x + 0.5 - r, y + 0.5, z), (x + 0.5, y + 0.5 - r, z + 1.2), (x + 0.5 + r, y + 0.5, z),
                    (x + 0.5, y + 0.5 + r, z - 1.2)], shade(c, 0.12 - k * 0.04), outline=shade(c, -0.4))
    b.poly([(10, 9.5, 1.5), (14, 9.5, 1.5), (14, 10.5, 1.5), (10, 10.5, 1.5)], shade("#b07a48", 0.1))  # bench seat
    b.poly([(10, 10.5, 1.5), (14, 10.5, 1.5), (14, 10.5, 3), (10, 10.5, 3)], shade("#8a5a34", 0))
    return b.im


def piggy_bank():
    b = Building(16, 12, 16)
    b.tile(3, "#cfc8bb")
    b.walls("#e7e1d3")
    w, d, h = b.w, b.d, b.h
    b.poly([(0, 0, h), (w, 0, h), (w, d, h), (0, d, h)], shade("#8a9aa8", 0.05), outline=shade("#8a9aa8", -0.5))
    b.poly([(-1, d / 2, h + 6), (w + 1, d / 2, h + 6), (w + 1, d + 1, h), (-1, d + 1, h)], shade("#7a8a9a", 0.1),
           outline=shade("#7a8a9a", -0.5))                                  # pediment roof
    b.poly([(w + 1, -1, h), (w + 1, d + 1, h), (w + 1, d / 2, h + 6)], shade("#7a8a9a", -0.25))
    for u in (1, 4, 11, 14):                                                # columns
        b.on_left(u, 0, u + 1.2, h - 1, shade("#fbf7ee", 0), shade("#9a9080", 0))
    b.on_left(6.5, 0, 9.5, 8, shade("#6b4430", 0), shade("#3a2418", 0))     # door
    b.on_left(6, 10, 10, 14, shade("#f2c24a", 0), shade("#8a6a1a", 0))      # gold coin emblem
    b.on_left(7.6, 11, 8.4, 13, shade("#8a6a1a", 0))                        # coin slot
    b.windows_right([3, 8], 6, 11, glass="#cfe0e8")
    return b.im


BUILDINGS = {"home": home, "grocery": grocery, "job-centre": job_centre, "pet-shop": pet_shop,
             "park": park, "cinema": cinema, "piggy-bank": piggy_bank}

if __name__ == "__main__":
    out = Path(__file__).resolve().parents[1] / "assets" / "gen-test" / "iso-geo"
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in BUILDINGS.items():
        im = fn()
        im.save(out / f"{name}.png")
        im.resize((S * 8, S * 8), Image.NEAREST).save(out / f"{name}_x8.png")
    print("written to", out)
