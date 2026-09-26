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


BUILDINGS = {"pet-shop": pet_shop, "job-centre": job_centre, "grocery": grocery, "cinema": cinema}

if __name__ == "__main__":
    out = Path(__file__).resolve().parents[1] / "assets" / "gen-test" / "iso-geo"
    out.mkdir(parents=True, exist_ok=True)
    for name, fn in BUILDINGS.items():
        im = fn()
        im.save(out / f"{name}.png")
        im.resize((S * 8, S * 8), Image.NEAREST).save(out / f"{name}_x8.png")
    print("written to", out)
