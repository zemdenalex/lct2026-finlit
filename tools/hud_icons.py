"""Pixel-art HUD icons (29.09): coin, bolt, smile on a 12x12 grid, hand-placed pixels, no text or letters.

    python tools/hud_icons.py     # assets/hires/hud/<id>@4x.png (48x48 file, density @2x = 24 logical, 1 art px = 2 logical px) + registry

Shown at 24x24 logical in the top strip of the room (2 logical px per art pixel, FilterQuality.none): crisp like the
game's pixel sprites. Colours: dark outline of each object's own hue, 3 shades, one highlight.
"""
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "hires" / "hud"
REG = ROOT / "assets" / "registry.json"
SCALE = 4  # 12 art px -> 48 px file; the app shows it at 24 logical (density 2)

ICONS = {
    # coin: gold disc, dark-gold outline, inner ring, shine
    "hud_coin": ({
        "o": (122, 76, 16), "g": (242, 188, 52), "d": (206, 142, 30), "l": (255, 232, 140), "w": (255, 250, 220),
    }, [
        "....oooo....",
        "..oogggggo..",
        ".oglwggggdo.",
        ".olwgggggdo.",
        "oglggggggddo",
        "oggggggggddo",
        "oggggggggddo",
        "ogggggggddo.",
        ".oggggggddo.",
        ".odggggdddo.",
        "..oodddddo..",
        "....oooo....",
    ]),
    # bolt: blue lightning, dark-blue outline, light edge
    "hud_bolt": ({
        "o": (22, 62, 120), "b": (124, 196, 255), "d": (70, 140, 220), "l": (214, 240, 255),
    }, [
        "......oooo..",
        ".....olbbo..",
        "....olbbo...",
        "...olbbo....",
        "..olbbboooo.",
        ".olbbbbbbbo.",
        ".oooodbbdo..",
        "....odbdo...",
        "...odbdo....",
        "..odddo.....",
        "..oddo......",
        "..ooo.......",
    ]),
    # smile: pink face, dark-rose outline, eyes and mouth in outline colour, cheek highlight
    "hud_smile": ({
        "o": (126, 34, 78), "p": (255, 156, 200), "d": (226, 110, 164), "l": (255, 214, 232),
    }, [
        "....oooo....",
        "..oopppppo..",
        ".olppppppdo.",
        ".olppppppdo.",
        "oplpoppoppdo",
        "opppoppopppo",
        "oppppppppppo",
        "opoppppppodo",
        ".opoooooodo.",
        ".odpppppddo.",
        "..oodddddo..",
        "....oooo....",
    ]),
}


def draw(pal: dict, rows: list[str]) -> Image.Image:
    im = Image.new("RGBA", (12, 12), (0, 0, 0, 0))
    for y, row in enumerate(rows):
        assert len(row) == 12, row
        for x, ch in enumerate(row):
            if ch != ".":
                im.putpixel((x, y), pal[ch] + (255,))
    return im.resize((12 * SCALE, 12 * SCALE), Image.NEAREST)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    reg = json.loads(REG.read_text(encoding="utf-8"))
    group = reg.setdefault("hud_icons", {})
    group["_note"] = ("Pixel-art HUD icons (top strip of the room): 12x12 art px, file @2x (48 px), shown at 24 logical "
                      "px with FilterQuality.none. Hand-placed pixels (tools/hud_icons.py), no text or letters.")
    for iid, (pal, rows) in ICONS.items():
        path = OUT / f"{iid}@2x.png"
        draw(pal, rows).save(path)
        group[iid] = {
            "image": f"hires/hud/{iid}@2x.png",
            "size_px": [24, 24],
            "source": "hand-placed pixels, tools/hud_icons.py (29.09)",
            "licence": "own work of the team",
            "status": "ready",
        }
        print(path)
    REG.write_text(json.dumps(reg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
