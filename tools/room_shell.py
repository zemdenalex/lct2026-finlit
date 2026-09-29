"""Interim square room shells for the one-layout room (content/room_layout.json), 29.09.

    python tools/room_shell.py            # assets/hires/room/shell-<stage>@3x.png + preview with the layout boxes

Denis generates the final room backgrounds in GPT (docs/prompty-komnaty-gpt.txt, same layout). Until they arrive the
game needs an EMPTY room in that layout, so the furniture sprites can stand in the slots. The shell is cut from the
27.09 ChatGPT village room (assets/hires/room/room-village@3x.png) without rescaling: wallpaper, skirting, ceiling
and floor strips are tiled, the stage's own window is pasted where the layout puts the window. Pixel grid and palette
stay those of the existing art (3 source px = 1 logical px).
"""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageEnhance

ROOT = Path(__file__).resolve().parent.parent
ROOM = ROOT / "assets" / "hires" / "room"
LAYOUT = ROOT / "content" / "room_layout.json"
S = 1104  # source px of the height (3 px per logical px -> 368 logical)
W = 1104  # square (Denis 1075: 1024x1024 frame); the code takes the world size from the image, any aspect works
DENSITY = 3
# Window crops (source px of room-<stage>@3x.png): frame with sill.
WINDOWS = {"village": (148, 256, 479, 568), "town": (153, 256, 477, 568), "moscow": (186, 250, 456, 562)}
TINT = {"village": 1.0, "town": 1.08, "moscow": 0.94}  # town a bit brighter, Moscow a bit cooler/darker


def tile_x(strips: list[Image.Image], width: int) -> Image.Image:
    h = strips[0].height
    out = Image.new("RGBA", (width, h))
    x, i = 0, 0
    while x < width:
        s = strips[i % len(strips)]
        out.paste(s, (x, 0))
        x += s.width
        i += 1
    return out


def shell(stage: str, lay: dict) -> Image.Image:
    v = Image.open(ROOM / "room-village@3x.png").convert("RGBA")
    floor_y = round(lay["floor_y"] * S)
    out = Image.new("RGBA", (W, S))
    # ceiling + beam
    ceil = tile_x([v.crop((200, 30, 400, 100))], W)
    beam = tile_x([v.crop((200, 104, 400, 136))], W)
    out.paste(ceil, (0, 0))
    out.paste(beam, (0, 70))
    wall_top, skirt_h = 102, 30
    wall_h = floor_y - skirt_h - wall_top
    wall = tile_x([v.crop((22, 150, 148, 150 + wall_h)), v.crop((482, 150, 528, 150 + wall_h)), v.crop((22, 150, 148, 150 + wall_h)).transpose(Image.FLIP_LEFT_RIGHT)], W)
    out.paste(wall, (0, wall_top))
    skirt = tile_x([v.crop((240, 662, 520, 662 + skirt_h))], W)
    out.paste(skirt, (0, floor_y - skirt_h))
    fl = v.crop((240, 690, 520, 1112))
    fl_rows = Image.new("RGBA", (fl.width, S - floor_y))
    fl_rows.paste(fl, (0, 0))
    y = fl.height
    while y < fl_rows.height:
        extra = v.crop((240, 1112 - 150, 520, 1112))
        fl_rows.paste(extra, (0, y))
        y += extra.height
    floor = tile_x([fl_rows, fl_rows.transpose(Image.FLIP_LEFT_RIGHT)], W)
    out.paste(floor, (0, floor_y))
    # side walls in one-point perspective (front-view diagram docs/prompts/refs/raskladka-komnaty-vid-speredi.png):
    # a 10 % strip each side, its floor edge running down to the frame edge
    side = round(0.10 * W)
    tex = Image.new("RGBA", (side, S))
    y = 0
    while y < S:
        tex.paste(v.crop((22, 150, 22 + side, 600)), (0, y))
        y += 450
    tex = ImageEnhance.Brightness(tex).enhance(0.8)
    for flip in (False, True):
        t = tex.transpose(Image.FLIP_LEFT_RIGHT) if flip else tex
        m = Image.new("L", (side, S), 0)
        poly = [(0, 0), (side, round(0.063 * S)), (side, floor_y), (0, round(floor_y + 0.12 * S))]
        if flip:
            poly = [(side - x, yy) for x, yy in poly]
        ImageDraw.Draw(m).polygon(poly, fill=255)
        out.paste(t, (W - side if flip else 0, 0), m)
        d = ImageDraw.Draw(out)
        x0 = W - side if flip else 0
        pts = [(x0 + x, yy) for x, yy in poly]
        edge = (122, 74, 46, 255)
        d.line([pts[1], pts[2]], fill=edge, width=3)
        d.line([pts[2], pts[3]], fill=edge, width=3)
        d.line([pts[0], pts[1]], fill=edge, width=3)
    # the stage's window where the layout puts it
    src = Image.open(ROOM / f"room-{stage}@3x.png").convert("RGBA")
    win = src.crop(WINDOWS[stage])
    wx, wy = lay["slots"]["window"]["x"] * W, lay["slots"]["window"]["y"] * S
    ww = lay["slots"]["window"]["w"] * W
    wh = lay["slots"]["window"]["h"] * S
    k = min(ww / win.width, wh / win.height)
    win = win.resize((round(win.width * k), round(win.height * k)), Image.LANCZOS)
    out.paste(win, (round(wx + (ww - win.width) / 2), round(wy)), win)
    if TINT[stage] != 1.0:
        a = out.getchannel("A")
        out = ImageEnhance.Brightness(out.convert("RGB")).enhance(TINT[stage]).convert("RGBA")
        out.putalpha(a)
    return out


def main() -> None:
    lay = json.loads(LAYOUT.read_text(encoding="utf-8"))
    for stage in ("village", "town", "moscow"):
        im = shell(stage, lay)
        im.convert("RGB").save(ROOM / f"shell-{stage}@{DENSITY}x.png", optimize=True)
        print(ROOM / f"shell-{stage}@{DENSITY}x.png", im.size)


if __name__ == "__main__":
    main()
