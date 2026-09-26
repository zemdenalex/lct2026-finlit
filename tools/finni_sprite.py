"""Procedural pixel-art Finni: a hand-tuned sprite built from shaded parts.

Why code and not a generator: the generator paints a soft picture that only looks like pixels
(40k+ colours, blurred cell borders, stock mascot pose). Here every pixel sits on the grid, the
palette is a few hue-shifted ramps, shading is directional (light from the upper left, not
"pillow" shading) and the outline is selective (lighter on the lit side).

    python tools/finni_sprite.py            # writes assets/gen-test/finni-code/*.png
"""
import math
from pathlib import Path

from PIL import Image

W, H = 44, 64
LIGHT = (-0.55, -0.65, 0.52)
_l = math.sqrt(sum(v * v for v in LIGHT))
LIGHT = tuple(v / _l for v in LIGHT)

# Hue-shifted ramps, dark -> light: shadows drift to cool purple, lights to warm yellow.
RAMPS = {
    "fur_orange": ["#3b2231", "#7a3f34", "#b8683c", "#e39a55", "#f6d18a"],
    "fur_grey": ["#2a2436", "#4e4a62", "#7f7d92", "#aeadbd", "#e2e0e6"],
    "fur_sand": ["#3a2a2c", "#7c5a44", "#b88f62", "#dfbd86", "#f7e6b8"],
    "muzzle": ["#6e3d36", "#c9906a", "#ebc79c", "#fbe8c6"],
    "hoodie": ["#1d2145", "#2d3d78", "#3f62a6", "#5d91c8", "#98c6df"],
    "pants": ["#1b1929", "#2c2a43", "#434468", "#5d628e"],
    "shoe": ["#3a3450", "#8f889c", "#dcd5c9", "#fbf6ec"],
    "leaf": ["#1d3a2c", "#2e6a44", "#4c9c58", "#8ccf78"],
    "pack": ["#3a1f2a", "#833a3a", "#c05843", "#e68a59"],
    "coin": ["#5a3a12", "#b07a1e", "#e9b43c", "#fbe38a"],
    "mask": ["#1f1a26", "#34303f", "#4b4658", "#615c70"],
}


def hexrgb(h):
    return tuple(int(h[i:i + 2], 16) for i in (1, 3, 5))


class Sprite:
    def __init__(self):
        self.px = [[None] * W for _ in range(H)]   # (ramp, level, part)
        self.over = {}                             # detail overlays drawn after outline

    def put(self, x, y, ramp, level, part):
        if 0 <= x < W and 0 <= y < H:
            self.px[y][x] = (ramp, level, part)

    def shade(self, ramp, nx, ny):
        nz = math.sqrt(max(0.0, 1 - nx * nx - ny * ny))
        d = -(nx * LIGHT[0] + ny * LIGHT[1]) + nz * LIGHT[2]
        n = len(RAMPS[ramp])
        # bands, not a gradient; the darkest step is kept for the outline
        lv = 1 + int(max(0.0, min(0.999, (d + 0.15) / 1.05)) * (n - 1))
        return min(n - 1, lv)

    def ellipse(self, cx, cy, rx, ry, ramp, part, angle=0.0, flat=None):
        ca, sa = math.cos(angle), math.sin(angle)
        for y in range(H):
            for x in range(W):
                dx, dy = x + 0.5 - cx, y + 0.5 - cy
                u, v = (dx * ca + dy * sa) / rx, (-dx * sa + dy * ca) / ry
                if u * u + v * v <= 1:
                    nx, ny = u * ca - v * sa, u * sa + v * ca
                    self.put(x, y, ramp, flat if flat is not None else self.shade(ramp, nx * .9, ny * .9), part)

    def capsule(self, x0, y0, x1, y1, r, ramp, part):
        L = math.hypot(x1 - x0, y1 - y0) or 1
        tx, ty = (x1 - x0) / L, (y1 - y0) / L
        for y in range(H):
            for x in range(W):
                px_, py_ = x + 0.5 - x0, y + 0.5 - y0
                t = max(0, min(L, px_ * tx + py_ * ty))
                qx, qy = px_ - t * tx, py_ - t * ty
                dist = math.hypot(qx, qy)
                if dist <= r:
                    # cylinder normal: across the capsule axis
                    self.put(x, y, ramp, self.shade(ramp, qx / r * .95, qy / r * .95), part)

    def dot(self, x, y, color):
        self.over[(x, y)] = color

    def render(self):
        img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        p = img.load()
        filled = lambda x, y: 0 <= x < W and 0 <= y < H and self.px[y][x] is not None
        for y in range(H):
            for x in range(W):
                c = self.px[y][x]
                if c:
                    ramp, lv, part = c
                    # inner contour: where a front part meets a different part below/right of it
                    for dx, dy in ((1, 0), (0, 1)):
                        n = self.px[y + dy][x + dx] if filled(x + dx, y + dy) else None
                        if n and n[2] != part and n[2] in BEHIND.get(part, ()):
                            lv = 0 if lv > 1 else lv
                    p[x, y] = hexrgb(RAMPS[ramp][lv]) + (255,)
                else:
                    # selective outline: darkest step of the neighbour, one step lighter on the lit side
                    for (dx, dy, lit) in ((1, 0, True), (0, 1, True), (-1, 0, False), (0, -1, False)):
                        if filled(x + dx, y + dy):
                            ramp = self.px[y + dy][x + dx][0]
                            step = 1 if lit and len(RAMPS[ramp]) > 4 else 0
                            p[x, y] = hexrgb(RAMPS[ramp][step]) + (255,)
                            break
        for (x, y), col in self.over.items():
            if 0 <= x < W and 0 <= y < H:
                p[x, y] = hexrgb(col) + (255,)
        return img


# which parts sit in front of which (for inner contour lines)
BEHIND = {
    "head": ("torso", "hood"), "armN": ("torso",), "armF": ("torso", "pack"), "handF": ("torso",),
    "torso": ("legF", "legN", "pack"), "earN": ("head",), "muzzle": (),
}


def finni(kind="a1", fur="fur_orange", accessory=None, bob=0, blink=False, step=0):
    """bob: 0/1 px the upper body sinks (breathing); blink: eyes closed; step: walk phase 0..3."""
    s = Sprite()
    # walk: far/near leg swing in px for phases 0..3 (contact, pass, contact, pass)
    swing = [(0, 0), (-2, 2), (0, 0), (2, -2)][step % 4]
    lift = [(0, 0), (0, 1), (0, 0), (1, 0)][step % 4]
    # --- behind the body
    if kind == "a1":
        s.capsule(12, 45, 6, 39, 2.2, fur, "tail"); s.ellipse(5, 37, 3, 2.6, "leaf", "tail")
    elif kind == "a2":
        s.capsule(12, 46, 4, 38, 3.2, fur, "tail")
    else:
        s.ellipse(11, 46, 2.6, 2.2, fur, "tail")
    s.ellipse(12, 36, 4.5, 7.5, "pack", "pack")
    # --- legs and shoes (contrapposto: far leg straight, near leg forward)
    s.capsule(17, 45, 17 + swing[0], 53 - lift[0], 2.8, "pants", "legF")
    s.capsule(25, 45, 26.5 + swing[1], 53 - lift[1], 2.9, "pants", "legN")
    s.ellipse(18.5 + swing[0], 56 - lift[0], 4.8, 2.6, "shoe", "shoeF")
    s.ellipse(28.5 + swing[1], 56 - lift[1], 5.4, 2.8, "shoe", "shoeN")
    # --- torso: slightly oversized hoodie
    s.ellipse(21, 37, 8.6, 8.4, "hoodie", "torso")
    s.ellipse(21, 42.5, 8.4, 3.4, "hoodie", "torso")
    # far arm bent up to the backpack strap
    s.capsule(14, 31, 12, 38, 2.4, "hoodie", "armF")
    s.capsule(12, 38, 17, 35, 2.2, "hoodie", "armF")
    s.ellipse(18, 34.5, 2.1, 2, fur, "handF")
    # near arm down, holding a coin
    s.capsule(29, 31, 31, 42, 2.5, "hoodie", "armN")
    s.ellipse(31, 44, 2.2, 2.1, fur, "armN")
    s.ellipse(33.5, 45.5, 1.9, 1.9, "coin", "coin")
    # hood lying on the shoulders
    s.ellipse(21, 28.5, 7.5, 2.8, "hoodie", "hood", flat=1)
    # --- ears
    if kind == "a1":
        s.ellipse(12.5, 7.5, 2.6, 5.5, "leaf", "earF", angle=-0.45)
        s.ellipse(31.5, 10, 5.8, 2.4, "leaf", "earN", angle=0.35)   # one leaf flopped: asymmetry
    elif kind == "a2":
        s.ellipse(13, 9, 3.4, 3.6, fur, "earF"); s.ellipse(29, 8.5, 3.6, 3.8, fur, "earN")
    else:
        s.ellipse(13, 10, 3, 3, fur, "earF"); s.ellipse(29, 9.5, 3.2, 3.2, fur, "earN")
    # --- head (3/4 to the right: muzzle and features shifted right)
    if kind == "a3":
        s.ellipse(21, 18, 11, 9.5, fur, "head")
        s.ellipse(27, 22, 4, 3.2, "muzzle", "head")
        s.ellipse(15, 22, 3.4, 2.8, "muzzle", "head")
    else:
        s.ellipse(21, 17, 11, 10, fur, "head")
    s.ellipse(24, 21.5, 5.2, 3.6, "muzzle", "muzzle")
    if kind == "a2":
        s.ellipse(18, 16.5, 3.4, 2.4, "mask", "head", flat=2)
        s.ellipse(26.5, 16.5, 3.4, 2.4, "mask", "head", flat=2)
    # --- accessories with volume
    if accessory == "beanie":
        s.ellipse(21, 10, 10.2, 5.5, "pack", "hat"); s.capsule(11, 12, 31, 12, 1.6, "pack", "hat")
    if accessory == "scarf":
        s.capsule(15, 28, 28, 29, 2.2, "coin", "scarf"); s.capsule(26, 29, 28, 36, 1.8, "coin", "scarf")

    img = s.render()
    p = img.load()
    fr = RAMPS[fur]
    d = lambda x, y, c: 0 <= x < W and 0 <= y < H and p.__setitem__((x, y), hexrgb(c) + (255,))
    # tufts that break the perfect ellipse (hand-placed, asymmetric)
    for x, y in ((20, 7), (22, 6), (23, 7), (10, 20), (11, 22)):
        d(x, y, fr[2] if y < 10 else fr[1])
    d(21, 6, fr[0]); d(22, 5, fr[0]); d(9, 20, fr[0]); d(10, 22, fr[0])
    # face: open, calm eyes; far eye narrower (3/4 view), one highlight each
    eye, lid = "#23172a", fr[1]
    for x, y in ((18, 16), (18, 17), (18, 18), (19, 17), (19, 18), (25, 16), (26, 16), (25, 17), (26, 17), (25, 18), (26, 18)):
        d(x, y, eye)
    d(18, 16, "#e9e2d6"); d(25, 16, "#e9e2d6")
    d(17, 15, lid); d(18, 15, lid); d(25, 15, lid); d(26, 15, lid); d(27, 15, lid)   # upper lids
    d(16, 13, fr[1]); d(17, 13, fr[1]); d(25, 13, fr[1]); d(26, 13, fr[1]); d(27, 12, fr[1])  # brows, one raised
    d(27, 20, "#3a2226"); d(28, 20, "#3a2226")  # nose inside the muzzle
    for x in (24, 25, 26):
        d(x, 23, "#7a3f3a")
    d(27, 22, "#7a3f3a")                       # one-sided smile
    # hoodie details: pocket seam, drawstrings, strap
    hr = RAMPS["hoodie"]
    for x in range(18, 27):
        d(x, 40, hr[1])
    for y in (30, 31):
        d(20, y, hr[4]); d(23, y, hr[4])
    d(20, 32, hr[3]); d(23, 32, hr[3])          # short drawstrings with knots
    pk = RAMPS["pack"]
    for i in range(5):                           # strap from the far shoulder to the hand
        d(15 + i // 2, 29 + i, pk[2])
    sr = RAMPS["shoe"]
    for x in range(14, 24):
        d(x, 58, sr[0])
    for x in range(23, 34):
        d(x, 58, sr[0])                          # soles
    if accessory == "glasses":
        for x in range(16, 20):
            d(x, 16, "#23172a"); d(x, 19, "#23172a")
        for x in range(24, 30):
            d(x, 16, "#23172a"); d(x, 19, "#23172a")
        for y in range(16, 20):
            d(16, y, "#23172a"); d(19, y, "#23172a"); d(24, y, "#23172a"); d(29, y, "#23172a")
        d(20, 17, "#23172a"); d(21, 17, "#23172a"); d(22, 17, "#23172a"); d(23, 17, "#23172a")
    if kind == "a2":   # raccoon tail stripes
        for (x, y) in ((6, 40), (7, 41), (9, 42), (10, 43), (5, 38)):
            d(x, y, fr[0])
    if blink:          # closed eyes: skin over the eye, one dark lash line
        for (x0, x1) in ((18, 19), (25, 26)):
            for x in range(x0, x1 + 1):
                for y in (16, 17, 18):
                    d(x, y, fr[2] if kind != "a2" else RAMPS["mask"][2])
                d(x, 18, fr[0])
    if bob:            # breathing: everything above the hips sinks by bob px, legs stay
        top = img.crop((0, 0, W, 45))
        img.paste((0, 0, 0, 0), (0, 0, W, bob))
        clear = Image.new("RGBA", (W, 45), (0, 0, 0, 0))
        img.paste(clear, (0, 0))
        img.alpha_composite(top, (0, bob))
    return img


def sheet(cells, scale=6, bg="#2a2340"):
    cols = len(cells[0])
    out = Image.new("RGBA", (cols * W * scale, len(cells) * H * scale), hexrgb(bg) + (255,))
    for r, row in enumerate(cells):
        for c, im in enumerate(row):
            out.alpha_composite(im.resize((W * scale, H * scale), Image.NEAREST), (c * W * scale, r * H * scale))
    return out


if __name__ == "__main__":
    out = Path(__file__).resolve().parents[1] / "assets" / "gen-test" / "finni-code"
    out.mkdir(parents=True, exist_ok=True)
    kinds = [("a1", "fur_orange"), ("a2", "fur_grey"), ("a3", "fur_sand")]
    for k, f in kinds:
        finni(k, f).save(out / f"finni-{k}.png")
    sheet([[finni(k, f) for k, f in kinds]]).save(out / "sheet-kinds.png")
    sheet([[finni("a1", f, a) for a in (None, "beanie", "glasses", "scarf")]
           for f in ("fur_orange", "fur_grey", "fur_sand")], scale=4).save(out / "sheet-looks.png")
    print("written to", out)
