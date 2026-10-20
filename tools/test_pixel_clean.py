"""Background cut-out of pixel_clean on synthetic tiles (no real assets needed).

    python -m pytest tools/test_pixel_clean.py      # or: python tools/test_pixel_clean.py
    PIXEL_CLEAN=/path/to/old/pixel_clean.py python tools/test_pixel_clean.py   # run against another version

Each case is a cream GPT-like background (+-3 noise) with an object drawn on it. The red cases are the
artefacts reported on 19.10: background left inside closed loops, a light rim around the object, and
grid-mode gaps painted over. The guard cases fail if the fix starts eating the object instead.
"""
import importlib.util
import os
import unittest
from pathlib import Path

import numpy as np
from PIL import Image

_path = os.environ.get("PIXEL_CLEAN") or str(Path(__file__).with_name("pixel_clean.py"))
_spec = importlib.util.spec_from_file_location("pixel_clean_under_test", _path)
pc = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(pc)

BG = np.array([237, 229, 215])


def canvas(h: int = 160, w: int = 160, seed: int = 1) -> np.ndarray:
    rng = np.random.default_rng(seed)
    return np.clip(BG + rng.integers(-3, 4, (h, w, 3)), 0, 255).astype(np.int32)


def disc(h: int, w: int, cy: float, cx: float, r: float) -> np.ndarray:
    yy, xx = np.mgrid[:h, :w]
    return (yy - cy) ** 2 + (xx - cx) ** 2 <= r * r


def to_im(a: np.ndarray) -> Image.Image:
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGB").convert("RGBA")


def alpha(im: Image.Image) -> np.ndarray:
    return np.array(im)[..., 3]


class EnclosedHole(unittest.TestCase):
    """A collar / leash handle: a red ring with a dark outline; the background shows through its middle."""

    def setUp(self):
        a = canvas()
        outer, inner = disc(160, 160, 80, 80, 50), disc(160, 160, 80, 80, 25)
        a[outer] = (40, 20, 20)                               # outline
        a[disc(160, 160, 80, 80, 47) & ~disc(160, 160, 80, 80, 28)] = (200, 40, 40)   # red band
        a[inner] = canvas(seed=2)[inner]                      # background seen through the hole
        self.out = pc.remove_bg(to_im(a), 60)

    def test_closed_hole_becomes_transparent(self):
        al = alpha(self.out)
        self.assertEqual(al[80, 80], 0, "background inside a closed loop stays opaque")
        self.assertEqual(int((al[disc(160, 160, 80, 80, 20)] > 0).sum()), 0)

    def test_ring_itself_stays(self):
        al = alpha(self.out)
        self.assertTrue((al[disc(160, 160, 80, 80, 45) & ~disc(160, 160, 80, 80, 30)] == 255).all())


class Halo(unittest.TestCase):
    """GPT's soft rim: a 2 px ring that is 30 % object and 70 % background around a dark-red square."""

    def setUp(self):
        a = canvas(320, 320)                                  # full-resolution tile size (a GPT tile is ~600 px)
        obj = np.array([150, 30, 30])
        a[80:240, 80:240] = obj
        rim = np.zeros((320, 320), bool)
        rim[78:242, 78:242] = True
        rim[80:240, 80:240] = False
        a[rim] = (0.7 * BG + 0.3 * obj).astype(int)
        self.rim = rim
        self.out = pc.remove_bg(to_im(a), 60)

    def test_rim_removed(self):
        self.assertEqual(int((alpha(self.out)[self.rim] > 0).sum()), 0, "light rim left around the object")

    def test_object_kept(self):
        self.assertTrue((alpha(self.out)[80:240, 80:240] == 255).all())


class SeparatorFrame(unittest.TestCase):
    """A tile cut from a 2x2 answer keeps a 3 px lighter separator line on three sides (F-22 v1-4, 19.10)."""

    def test_background_behind_frame_removed(self):
        a = canvas(320, 320)
        a[100:220, 120:200] = (60, 90, 160)
        for sl in (np.s_[:3, :], np.s_[-3:, :], np.s_[:, -3:]):
            a[sl] = BG + 13
        out = alpha(pc.remove_bg(to_im(a), 60))
        self.assertEqual(int((out[10:90, 10:310] > 0).sum()), 0, "background behind the frame left opaque")
        self.assertEqual(int((out[:3, :] > 0).sum()), 0, "separator line left")
        self.assertTrue((out[100:220, 120:200] == 255).all())


class WhiteSpecks(unittest.TestCase):
    """GPT's 1 px white line outside a diagonal (staircase) dark outline: its pieces left in the steps were
    the white dots of 19.10 (F-22 v1-4)."""

    def test_no_light_pixels_hanging_on_contour(self):
        a = canvas(320, 320)
        yy, xx = np.mgrid[:320, :320]
        body = (xx // 3 < yy // 3) & (yy > 60) & (yy < 260) & (xx > 40)
        a[body] = (40, 30, 50)
        ring = np.zeros_like(body)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1)):
            ring |= np.roll(np.roll(body, dy, 0), dx, 1)
        ring &= ~body
        # (white, how many transparent neighbours make a speck): a line within tol is mostly eaten with the
        # background and its leftovers in the steps must go; a whiter line (beyond tol) stays as a drawn
        # outline, but no pixel of it may hang on its own
        for k, (white, lim) in enumerate((((247, 243, 235), 2), ((252, 250, 246), 3))):
            b = a.copy()
            b[ring] = white
            out = alpha(pc.remove_bg(to_im(b), 60)) > 0
            pad = np.pad(out, 1)
            n_clear = sum((~pad[1 + dy:321 + dy, 1 + dx:321 + dx]).astype(int)
                          for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)))
            bright = b.sum(-1) > BG.sum() + 10
            self.assertEqual(int((out & bright & (n_clear >= lim)).sum()), 0, f"white specks left (white #{k})")
            self.assertTrue(out[body].all(), "the dark body was cut")


class Guards(unittest.TestCase):
    """What must survive: shaded light interiors, light objects without an outline, 1 px outlines."""

    def test_shaded_cream_interior_kept(self):
        # a cream wall inside a dark frame: close to the background but shaded (mean L1 ~20, std ~8)
        a = canvas()
        a[30:130, 30:130] = (60, 40, 30)
        rng = np.random.default_rng(3)
        a[34:126, 34:126] = np.clip(BG - 7 + rng.integers(-12, 13, (92, 92, 3)), 0, 255)
        out = pc.remove_bg(to_im(a), 60)
        self.assertTrue((alpha(out)[34:126, 34:126] == 255).all(), "shaded cream wall was cut")

    def test_white_object_without_outline_kept(self):
        # full resolution (halo and speck passes on): a white sneaker with no dark outline, square corners and
        # a diagonal staircase edge — bright pixels of a bright mass are not specks
        a = canvas(320, 320)
        yy, xx = np.mgrid[:320, :320]
        shoe = (yy >= 100) & (yy < 220) & (xx >= 100) & (xx < 220) & ((xx - 100) // 3 <= (yy - 100) // 3 + 20)
        a[shoe] = (252, 252, 250)
        a[100:220, 99] = (245, 241, 233)                       # its soft edge
        out = pc.remove_bg(to_im(a), 60)
        self.assertTrue((alpha(out)[shoe] == 255).all(), "bright object nibbled at its corners")

    def test_one_pixel_outline_of_grid_sprite_kept(self):
        # grid mode: remove_bg runs on a ~20 px sprite where the outline is a single pixel
        a = canvas(24, 24)
        a[4:20, 4:20] = (30, 30, 40)
        a[5:19, 5:19] = (90, 160, 220)
        out = pc.remove_bg(to_im(a), 60)
        self.assertTrue((alpha(out)[4:20, 4:20] == 255).all(), "1 px outline eroded")

    def test_light_ground_patch_kept(self):
        # a house's light pavement (L1 ~40 from the background, inside tol 60): the single-threshold flood
        # ate it half-way and left ragged islands (X-50, 19.10); now only the outer `grow` px may go
        a = canvas(320, 320)
        a[80:200, 100:220] = (160, 90, 60)
        rng = np.random.default_rng(4)
        a[200:260, 40:280] = np.clip(BG - (14, 13, 13) + rng.integers(-3, 4, (60, 240, 3)), 0, 255)
        out = pc.remove_bg(to_im(a), 60)
        self.assertTrue((alpha(out)[204:256, 44:276] == 255).all(), "light ground patch eaten")

    def test_warm_shadow_of_grid_sprite_kept(self):
        # grid mode, 19.10 leash: a warm ground shadow (bg - (22, 30, 33)) right under a red object
        # reads as a weak red mix; a halo pass at sprite scale bit whole cells out of it
        a = canvas(64, 64)
        a[10:40, 10:54] = (150, 30, 30)
        a[40:43, 10:54] = BG - (22, 30, 33)
        out = pc.remove_bg(to_im(a), 60)
        self.assertTrue((alpha(out)[40:43, 10:54] == 255).all(), "ground shadow under the object eroded")

    def test_open_gap_transparent(self):
        # legs: a gap open to the bottom edge must be background, not object
        a = canvas()
        a[20:150, 40:70] = (50, 50, 60)
        a[20:150, 90:120] = (50, 50, 60)
        a[20:40, 40:120] = (50, 50, 60)
        out = pc.remove_bg(to_im(a), 60)
        self.assertEqual(int((alpha(out)[45:150, 72:88] > 0).sum()), 0)


class GridGap(unittest.TestCase):
    """drop_orphans in grid mode: a 1 px transparent gap between parts must not be painted over."""

    def test_transparent_gap_not_filled(self):
        a = np.zeros((7, 7, 4), np.uint8)
        a[:, :] = (200, 60, 60, 255)
        a[3, 3] = (0, 0, 0, 0)          # a 1 px gap between the red part...
        a[3, 4] = (30, 30, 30, 255)     # ...and a dark contour: three red neighbours outvote it
        out = np.array(pc.drop_orphans(Image.fromarray(a, "RGBA")))
        self.assertEqual(out[3, 3, 3], 0, "transparent gap painted with the neighbours' colour")

    def test_opaque_dot_in_transparency_removed(self):
        a = np.zeros((7, 7, 4), np.uint8)
        a[3, 3] = (250, 250, 250, 255)
        out = np.array(pc.drop_orphans(Image.fromarray(a, "RGBA")))
        self.assertEqual(out[3, 3, 3], 0)


@unittest.skipUnless(hasattr(pc, "audit"), "audit() is new in this version")
class Audit(unittest.TestCase):
    def test_counters(self):
        a = np.zeros((9, 9, 4), np.uint8)
        a[2:7, 2:7] = (40, 40, 40, 255)
        a[0, 8] = (20, 20, 20, 255)                          # a hanging dot (dark: not halo)
        a[2, 2] = (*BG, 255)                                 # a background-coloured rim pixel
        r = pc.audit(Image.fromarray(a, "RGBA"), BG, 60)
        self.assertEqual(r["singles"], 1)
        self.assertEqual(r["halo"], 1)
        self.assertEqual(r["opaque"], 26)


if __name__ == "__main__":
    unittest.main(verbosity=2)
