"""Tests for tools/insert_building.py (step B of a city building: smooth step-A tile -> game pixel art).

    python -m pytest tools/test_insert_building.py -q

What they guard (each can fail):
  * the picture that reaches the game is real pixel art on the step-B grid (every scale x scale block one
    colour, hard alpha, <= 32 colours), not a smooth resize;
  * the plot diamond's bottom corner sits on the sprite's bottom-centre — the city anchors every building there;
  * both registry copies (assets/ and app/finlit/assets/art/) point to the new file and stay identical;
  * a tile drawn at the wrong angle is refused instead of going into the game.
"""
from __future__ import annotations

import json
import math
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

TOOL = Path(__file__).resolve().parent / 'insert_building.py'


def smooth_house(angle_deg: float = 27.5, lot_w: int = 520, pad: int = 10, overhang: int = 0) -> Image.Image:
    """A step-A-like tile: soft (anti-aliased, 4x supersampled) house on a diamond slab, transparent around.

    overhang > 0 adds a balcony sticking out to the right of the slab, so the sprite is not symmetric.
    """
    ss = 4
    half = lot_w // 2
    dy = half * math.tan(math.radians(angle_deg))
    wall_h = 0.9 * lot_w
    w = lot_w + 2 * pad + overhang
    h = int(pad + wall_h + 2 * dy + pad + 20)
    big = Image.new('RGBA', (w * ss, h * ss), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    cx, by = (pad + half) * ss, (h - pad) * ss  # bottom corner of the slab
    S = lambda x, y: (cx + x * ss, by - y * ss)  # noqa: E731  (x right, y up from the bottom corner)
    t = 14  # slab thickness: its two side faces, then the top diamond
    d.polygon([S(0, 0), S(-half, dy), S(-half, dy + t), S(0, t)], fill=(150, 140, 128, 255))
    d.polygon([S(0, 0), S(half, dy), S(half, dy + t), S(0, t)], fill=(128, 120, 110, 255))
    d.polygon([S(0, t), S(-half, dy + t), S(0, 2 * dy + t), S(half, dy + t)], fill=(190, 184, 170, 255))
    # porch steps poking 8 px below the left plot edge (C-80 v1-2 has them): the edge gets a notch
    ex = -half * 0.45
    line = lambda x: -x * math.tan(math.radians(angle_deg))  # noqa: E731
    d.polygon([S(ex - 12, line(ex - 12) - 8), S(ex + 12, line(ex + 12) - 8),
               S(ex + 12, line(ex + 12) + 20), S(ex - 12, line(ex - 12) + 20)], fill=(170, 160, 150, 255))
    # house: inner diamond 70 % of the slab, two walls and a flat roof
    q = 0.7
    hx, hy = half * q, dy * q
    base = 0.3 * dy * 2 * (1 - q) / 0.6
    left = [S(0, base), S(-hx, base + hy), S(-hx, base + hy + wall_h * 0.5), S(0, base + wall_h * 0.5)]
    right = [S(0, base), S(hx, base + hy), S(hx, base + hy + wall_h * 0.5), S(0, base + wall_h * 0.5)]
    d.polygon(left, fill=(236, 170, 120, 255))
    d.polygon(right, fill=(206, 140, 96, 255))
    top = base + wall_h * 0.5
    d.polygon([S(0, top), S(-hx, top + hy), S(0, top + 2 * hy), S(hx, top + hy)], fill=(200, 90, 60, 255))
    def rect(x0: float, y0: float, x1: float, y1: float, fill: tuple) -> None:
        (ax, ay), (bx, byy) = S(x0, y0), S(x1, y1)
        d.rectangle([min(ax, bx), min(ay, byy), max(ax, bx), max(ay, byy)], fill=fill)

    for i in range(3):  # windows on the right wall
        x0 = 20 + i * hx / 3
        rect(x0, base + hy + 40, x0 + 30, base + hy + 90, (120, 170, 220, 255))
    if overhang:  # a balcony hanging past the right corner of the slab
        rect(half - 10, dy + 120, half + overhang, dy + 160, (90, 70, 60, 255))
    return big.resize((w, h), Image.LANCZOS)


def tiny_repo(root: Path) -> None:
    reg = {
        'buildings': {
            'home': {
                'default': 'hires/city/khrushchyovka@4x.png',
                'variants': {'d045': 'city/d045/home.png', 'd072': 'city/d072/home.png',
                             'hires': 'hires/city/khrushchyovka@4x.png'},
                'size_px': [90, 84],
                'anchor': 'bottom-centre of the ground tile',
            }
        }
    }
    text = json.dumps(reg, indent=2, ensure_ascii=False) + '\n'
    for base in (root / 'assets', root / 'app' / 'finlit' / 'assets' / 'art'):
        (base / 'hires' / 'city').mkdir(parents=True)
        Image.new('RGBA', (360, 336)).save(base / 'hires' / 'city' / 'khrushchyovka@4x.png')
        (base / 'registry.json').write_text(text, encoding='utf-8')


def run(*args: str) -> subprocess.CompletedProcess:
    return subprocess.run([sys.executable, '-I', str(TOOL), *args], capture_output=True, text=True)


class InsertBuilding(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        tiny_repo(self.root)
        self.tile = self.root / 'tile.png'

    def tearDown(self) -> None:
        self.tmp.cleanup()

    def insert(self, im: Image.Image, *extra: str) -> subprocess.CompletedProcess:
        im.save(self.tile)
        return run(str(self.tile), '--slot', 'home', '--stage', 'town', '--repo', str(self.root),
                   '--source', 'test tile', *extra)

    def test_inserted_art_is_step_b_pixel_art_anchored_and_registered(self) -> None:
        r = self.insert(smooth_house(overhang=60))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        rel = 'hires/gen/city/home-town@4x.png'
        regs = [json.loads((b / 'registry.json').read_text(encoding='utf-8'))
                for b in (self.root / 'assets', self.root / 'app' / 'finlit' / 'assets' / 'art')]
        self.assertEqual(regs[0], regs[1], 'registry copies differ')
        e = regs[0]['buildings']['home']
        self.assertEqual(e['variants']['town'], rel)
        self.assertEqual(e['variants']['hires'], 'hires/city/khrushchyovka@4x.png', 'other variants kept')
        for b in (self.root / 'assets', self.root / 'app' / 'finlit' / 'assets' / 'art'):
            self.assertTrue((b / rel).exists(), b)
        im = np.array(Image.open(self.root / 'assets' / rel).convert('RGBA'))
        h, w = im.shape[:2]
        side = json.loads((self.root / 'assets' / rel.replace('.png', '.json')).read_text(encoding='utf-8'))
        self.assertEqual(side['size_px'], [w // 4, h // 4])
        self.assertEqual((w % 4, h % 4), (0, 0), 'size not whole logical px at @4x')
        s = 6  # 64 big px across the plot, 96 logical = 384 px @4x
        self.assertEqual((w % s, h % s), (0, 0))
        blocks = im.reshape(h // s, s, w // s, s, 4)
        same = (blocks == blocks[:, :1, :, :1, :]).all(axis=(1, 3, 4))
        self.assertTrue(same.all(), f'{int((~same).sum())} blocks of {s}x{s} are not one colour')
        self.assertEqual(set(np.unique(im[..., 3])) - {0, 255}, set(), 'soft alpha')
        opaque = im[im[..., 3] == 255][:, :3]
        self.assertLessEqual(len({tuple(c) for c in opaque}), 32)
        # plot width: 64 big px = 384 px; the balcony makes the sprite wider, not the plot
        a = im[..., 3] > 0
        bottom = np.where(a.any(axis=0), h - 1 - np.argmax(a[::-1], axis=0), -1)
        low = np.nonzero(bottom == bottom.max())[0]
        self.assertEqual(int(bottom.max()), h - 1, 'plot corner is not on the bottom row')
        self.assertLessEqual(abs((low.min() + low.max() + 1) / 2 - w / 2), s, 'plot corner off the centre')
        self.assertGreater(w, 384, 'overhang should widen the sprite symmetrically')
        # plot edges: exact 2:1 staircase in big pixels (2 across, 1 up) from the 2-pixel bottom tip
        big = bottom[::s] // s
        mid = len(big) // 2
        want = [big.max() - (abs(x - mid + 0.5) + 0.5) // 2 for x in range(mid - 32, mid + 32)]
        self.assertEqual(list(big[mid - 32:mid + 32]), want)

    def test_drop_returns_the_slot_to_its_old_picture(self) -> None:
        before = [(b / 'registry.json').read_text(encoding='utf-8')
                  for b in (self.root / 'assets', self.root / 'app' / 'finlit' / 'assets' / 'art')]
        self.assertEqual(self.insert(smooth_house()).returncode, 0)
        marker = self.root / 'app' / 'finlit' / 'test' / 'core' / 'stage_art' / 'home.town'
        self.assertTrue(marker.exists(), 'slot test marker not written')
        r = run('--drop', '--slot', 'home', '--stage', 'town', '--repo', str(self.root))
        self.assertEqual(r.returncode, 0, r.stdout + r.stderr)
        after = [(b / 'registry.json').read_text(encoding='utf-8')
                 for b in (self.root / 'assets', self.root / 'app' / 'finlit' / 'assets' / 'art')]
        self.assertEqual(after, before)
        self.assertFalse(marker.exists())
        self.assertFalse((self.root / 'assets' / 'hires' / 'gen' / 'city' / 'home-town@4x.png').exists())

    def test_two_slots_of_one_building_revert_separately(self) -> None:
        git = lambda *a: subprocess.run(['git', '-C', str(self.root), *a], capture_output=True, text=True)  # noqa: E731
        git('init', '-q')
        git('-c', 'user.email=t@t', '-c', 'user.name=t', 'add', '-A')
        git('-c', 'user.email=t@t', '-c', 'user.name=t', 'commit', '-qm', 'base')
        heads = []
        for stage in ('village', 'town', 'moscow'):
            smooth_house().save(self.tile)
            r = run(str(self.tile), '--slot', 'home', '--stage', stage, '--repo', str(self.root), '--source', stage)
            self.assertEqual(r.returncode, 0, r.stderr)
            git('add', '-A')
            git('-c', 'user.email=t@t', '-c', 'user.name=t', 'commit', '-qm', stage)
            heads.append(git('rev-parse', 'HEAD').stdout.strip())
        for h in heads:  # each one alone, on top of all three
            rv = git('-c', 'user.email=t@t', '-c', 'user.name=t', 'revert', '--no-edit', h)
            self.assertEqual(rv.returncode, 0, f'revert of one slot conflicts: {rv.stdout}{rv.stderr}')
            git('reset', '-q', '--hard', 'HEAD~1')

    def test_wrong_angle_is_refused(self) -> None:
        r = self.insert(smooth_house(angle_deg=20))
        self.assertNotEqual(r.returncode, 0)
        self.assertIn('angle', (r.stdout + r.stderr).lower())
        reg = json.loads((self.root / 'assets' / 'registry.json').read_text(encoding='utf-8'))
        self.assertNotIn('town', reg['buildings']['home']['variants'])
        self.assertFalse((self.root / 'assets' / 'hires' / 'gen').exists())

    def test_unknown_slot_is_refused(self) -> None:
        self.tile.parent.mkdir(exist_ok=True)
        smooth_house().save(self.tile)
        r = run(str(self.tile), '--slot', 'bakery', '--stage', 'town', '--repo', str(self.root), '--source', 'x')
        self.assertNotEqual(r.returncode, 0)
        self.assertIn('bakery', r.stdout + r.stderr)


if __name__ == '__main__':
    unittest.main()
