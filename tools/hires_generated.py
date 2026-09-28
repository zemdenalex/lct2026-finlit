"""High-resolution pets and shop items generated locally with SDXL (28.09).

    python tools/hires_generated.py        # then: python tools/sync_app_art.py

Uploads (tools/hires_art.py) cover the kitten and the frog. Hamster, fish, turtle and dog were
generated with Stable Diffusion XL base 1.0 + nerijs/pixel-art-xl LoRA at strength 0.6 (weaker
than the default 0.9, so pixels stay small — «high res, not 8/16-bit», 28.09) through
tools/sdxl_pixel.py. Sources live in assets/gen-sdxl/pets/; prompts and seeds are below, so every
file can be made again. Same output format as hires_art.py: @8x sheets, sleep = breathing pair,
wake = the same pose (one drawing per pet).

Shop items (food, clothes, room decor) come from the same model, one picture per catalog id in
assets/gen-sdxl/items/. They are single images, not sheets: background off, trimmed, longest side
ITEM_SIDE logical px at @4x → assets/hires/items/<id>@4x.png, registered under `items`.

Room objects (stage 2 of the designer feedback 28.09: tap the bed, the door, the piggy bank; stage 4: the
fridge with the week's food) come from the same model too, sources in assets/gen-sdxl/room/. Only this step:

    python tools/hires_generated.py room        # then: python tools/sync_app_art.py

It also cuts the «front» layer of each stage room (bed, mattress, boxes): a copy of
the room with everything else transparent, drawn over the door and the dresser, so they read as
standing behind the furniture when a narrow screen pushes them into the room.
"""
import json
import sys
from collections import Counter
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hires_art import breathe, save, sheet  # noqa: E402
from pixel_clean import clean_hires  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "gen-sdxl" / "pets"
TAIL = ("detailed pixel art, cozy modern indie game sprite, soft shading, warm light, clean outline, "
        "plain light beige background, centered, single subject, full body")
PETS = {  # id: (file, prompt head, seed, logical width in px)
    "pet_hamster": ("hamster", "cute fluffy orange and white hamster sitting", 31, 44),
    "pet_fish": ("fish", "cute orange goldfish in a small round glass fishbowl", 31, 44),
    "pet_turtle": ("turtle", "cute cartoon baby turtle with big shiny eyes, smiling, round green shell", 42, 52),
    "pet_dog": ("dog", "cute small corgi puppy sitting", 31, 50),
    # Tall snake: width 46 keeps its height (~68) level with the others; the axolotl is wide.
    "pet_snake": ("snake", "a cute cartoon green snake with big eyes, coiled, smiling", 51, 46),
    "pet_axolotl": ("axolotl", "a cute pink axolotl with big eyes, smiling, full body", 51, 60),
}

ITEM_SRC = ROOT / "assets" / "gen-sdxl" / "items"
ITEM_TAIL = ("detailed pixel art icon, cozy modern indie game item sprite, soft shading, warm light, "
             "clean outline, plain light beige background, centered, single object")
ITEM_SIDE = 64  # logical px of the longest side; cards and the room fit it into their own box
ITEM_DENSITY = 4
# id: (prompt head, seed, extra tail). Posters keep their frame; the tray under food_tasty is part
# of the dish. Fixes per id are in FIXES below.
ITEMS = {
    "snack": ("a small snack: a bun and a juice box", 51, ""),
    "food_simple": ("a simple meal: a bowl of buckwheat porridge and a slice of bread", 51, ""),
    "food_regular": ("a homemade lunch plate: soup bowl, meatballs with potatoes", 51, ""),
    "food_tasty": ("a delicious festive meal: pizza slice, fruit and a cupcake on a tray", 51, ""),
    "cloth_cap": ("a blue baseball cap", 51, ""),
    "cloth_scarf": ("a warm knitted striped scarf lying loosely, red and yellow stripes", 61, ", no frame"),
    "cloth_hoodie": ("a bright royal blue zip hoodie with hood and white drawstrings, front view", 62,
                     ", no frame"),
    "cloth_sneakers": ("a pair of white sneakers with blue laces", 51, ""),
    "poster_city": ("a framed poster of a night city skyline", 51, ""),
    "poster_pets": ("a framed poster with a cute cat and dog", 51, ""),
    "poster_music": ("a framed poster with a guitar and music notes", 51, ""),
    "plant_cactus": ("a small cactus in a terracotta pot", 51, ""),
    "plant_flower": ("a flowering plant with pink flowers in a pot", 51, ""),
    "plant_floor": ("a tall leafy floor plant in a large pot", 51, ""),
    "light_bulb": ("a hanging warm light bulb on a cord, glowing", 51, ""),
    "light_garland_short": ("a short string of warm fairy lights garland", 51, ""),
    "light_garland_long": ("a long string of colorful fairy lights garland, wavy", 51, ""),
}
# Per-id fixes, checked by eye on a contact sheet (28.09):
#  inset — the dish is drawn on a rounded card: cut inside the card, then the background goes;
#  holes — background enclosed by the object (scarf ring, string net) is not reached by the
#          border flood: erase beige islands of at least this many px.
FIXES = {
    "food_regular": {"inset": 72},
    "cloth_scarf": {"holes": 2000},
    "light_garland_short": {"holes": 150},
}


def punch_holes(im: Image.Image, ref: tuple[int, int, int], tol: int, min_area: int) -> Image.Image:
    """Erase opaque islands of background colour that the border flood could not reach."""
    import numpy as np
    from scipy import ndimage

    a = np.array(im)
    near = (np.abs(a[:, :, :3].astype(int) - np.array(ref)).sum(axis=2) <= tol) & (a[:, :, 3] > 0)
    labels, n = ndimage.label(near)
    if n:
        sizes = ndimage.sum(np.ones_like(labels), labels, range(1, n + 1))
        big = [i + 1 for i, sz in enumerate(sizes) if sz >= min_area]
        a[np.isin(labels, big)] = 0
    return Image.fromarray(a)


def border_colour(im: Image.Image) -> tuple[int, int, int]:
    """Dominant colour of the outer pixel ring — the generated background."""
    rgb = im.convert("RGB")
    w, h = rgb.size
    px = rgb.load()
    ring = [px[x, y] for x in range(w) for y in (0, h - 1)] + [px[x, y] for y in range(h) for x in (0, w - 1)]
    c = Counter((r >> 4, g >> 4, b >> 4) for r, g, b in ring).most_common(1)[0][0]
    return tuple(v * 16 + 8 for v in c)


def item_image(iid: str, work: Path) -> Image.Image:
    """Source → background off, trimmed, per-id fixes applied (full resolution)."""
    src = Image.open(ITEM_SRC / f"{iid}.png").convert("RGBA")
    fix = FIXES.get(iid, {})
    if "inset" in fix:
        d = fix["inset"]
        src = src.crop((d, d, src.width - d, src.height - d))
    ref = border_colour(src)
    tmp = work / f"{iid}.png"
    src.save(tmp)
    clean_hires(tmp, 60, False, 4000)
    im = Image.open(tmp.with_name(f"{iid}_hi.png")).convert("RGBA")
    if "holes" in fix:
        im = punch_holes(im, ref, 60, fix["holes"])
    return im


def items(reg: dict) -> None:
    import tempfile

    out = reg.setdefault("items", {})
    out["_note"] = ("Shop goods and room decor by catalog id (economy.json). One picture each, "
                    f"longest side {ITEM_SIDE} logical px at @{ITEM_DENSITY}x. tools/hires_generated.py")
    with tempfile.TemporaryDirectory() as work:
        for iid, (prompt, seed, extra) in ITEMS.items():
            im = item_image(iid, Path(work))
            k = ITEM_SIDE * ITEM_DENSITY / max(im.size)
            im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
            png = save(im, f"items/{iid}@{ITEM_DENSITY}x.png")
            out[iid] = {
                "image": png,
                "size_px": [round(im.width / ITEM_DENSITY), round(im.height / ITEM_DENSITY)],
                "source": f"SDXL base 1.0 + pixel-art-xl LoRA 0.6, seed {seed}, prompt «{prompt}, "
                          f"{ITEM_TAIL}{extra}» (28.09, tools/hires_generated.py)",
                "status": "ready",
            }
            print(iid, png, im.size)


CITY_TAIL = ("isometric view, detailed pixel art, cozy modern indie city builder game building sprite, soft shading, "
             "warm evening light, clean outline, small square ground tile under it, plain light beige background, "
             "centered, single building")
BUILDINGS = {  # registry id: (prompt head, seed) — the three map buildings the uploads lacked (28.09)
    "park": ("a small city park with green trees, a pond, benches and a flower bed", 71),
    "cinema": ("a small cozy cinema building with a red awning, marquee lights and film posters", 71),
    "piggy-bank": ("a small classic bank building with white columns and a golden coin emblem on the roof", 72),
}


def buildings(reg: dict) -> None:
    """Same box as tools/hires_art.py buildings: within 120 × 84 logical px at @4x, so the map does not move."""
    for bid, (prompt, seed) in BUILDINGS.items():
        src = ROOT / "assets" / "gen-sdxl" / "city" / f"{bid}.png"
        clean_hires(src, 60, False, 4000)
        hi = src.with_name(f"{bid}_hi.png")
        im = Image.open(hi).convert("RGBA")
        hi.unlink()
        k = min(480 / im.width, 336 / im.height)
        im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
        png = save(im, f"city/{bid}@4x.png")
        old = reg["buildings"][bid]
        variants = dict(old.get("variants", {}))
        if not str(old.get("default", "")).startswith("hires/"):
            variants["lowres"] = old["default"]
        old.update({"default": png, "variants": variants, "size_px": [round(im.width / 4), round(im.height / 4)],
                    "source": f"SDXL base 1.0 + pixel-art-xl LoRA 0.6, seed {seed}, prompt «{prompt}, {CITY_TAIL}» "
                              f"(28.09, tools/hires_generated.py)", "status": "ready"})
        print(bid, png, old["size_px"])


ROOM_SRC = ROOT / "assets" / "gen-sdxl" / "room"
ROOM_DENSITY = 4
# id: (prompt head, seed, logical height, mirror). Finni stands ~114 logical px tall in the room:
# the door is ~1.1 of that, the dresser (with the piggy bank on top) about the height of the bed.
# The door is mirrored: it stands at the left edge, so the handle faces the room.
ROOM_OBJECTS = {
    "door": ("a closed wooden interior room door with a brass handle, warm brown wood panels, full height, "
             "straight front view", 42, 125, True, ", front view"),
    "dresser": ("a small wooden chest of drawers with a cute pink piggy bank standing on top, front view", 31, 62,
                False, ""),
    # Stage 4 (fridge = visible food stock): an empty open fridge, as tall as the dresser. The model drew bottles
    # on the shelves; they were painted out in the source by a hand-coded fill (shelf colour), see ROOM_NOTES.
    "fridge": ("a small retro refrigerator with its door wide open, three empty white shelves inside, "
               "cool interior light", 31, 62, False, ""),
}
# Extra words for the registry `source` of an object whose source was edited by hand after generation.
ROOM_NOTES = {
    "fridge": "; bottles on the shelves painted out in the source by a hand-coded fill of the shelf colours, "
              "so the app puts the week's food there itself",
}
# Front layer: polygons in logical px of the 209 × 371 room (points traced on the @3x art, 28.09).
# Painted posters are NOT in it: behind a poster the door almost vanished on narrow screens, so the
# door covers the poster instead (it stays readable as a door — the point of the tap target).
ROOM_FRONT = {
    "village": [
        # mattress with pillows
        [(0, 216.5), (4, 213.5), (10, 211.5), (20, 209), (26, 207.5), (36, 207.5), (40, 210), (43, 212),
         (51, 212), (53, 215), (60, 218), (76, 218), (79, 220), (80, 232), (80, 272), (0, 272)],
        # moving boxes by the right wall
        [(176.5, 205), (185, 205), (185, 196.5), (205.5, 196.5), (205.5, 209.5), (209, 209.5), (209, 243),
         (176.5, 243)],
    ],
    "town": [
        [(0, 176), (41, 176), (41, 169.5), (49.5, 169.5), (49.5, 300), (0, 300)],  # bed
    ],
    "moscow": [
        [(0, 189), (8, 183), (10, 176.5), (64.5, 176.5), (64.5, 236), (47, 262), (0, 262)],  # bed
    ],
}


def room(reg: dict) -> None:
    """Door and dresser sprites (@4x, `room_objects`) and the front layer of each stage room."""
    import tempfile

    from PIL import ImageDraw, ImageOps

    out = reg.setdefault("room_objects", {})
    out["_note"] = ("Room objects you can tap (designer feedback 28.09, stages 2 and 4). Logical size in size_px, "
                    f"@{ROOM_DENSITY}x. Where they stand: 'objects' in the stage slots file. "
                    "tools/hires_generated.py room")
    with tempfile.TemporaryDirectory() as work:
        for oid, (prompt, seed, height, mirror, extra) in ROOM_OBJECTS.items():
            tmp = Path(work) / f"{oid}.png"
            Image.open(ROOM_SRC / f"{oid}.png").save(tmp)
            clean_hires(tmp, 60, False, 4000)
            im = Image.open(tmp.with_name(f"{oid}_hi.png")).convert("RGBA")
            if mirror:
                im = ImageOps.mirror(im)
            k = height * ROOM_DENSITY / im.height
            im = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
            png = save(im, f"room/{oid}@{ROOM_DENSITY}x.png")
            out[oid] = {
                "image": png,
                "size_px": [round(im.width / ROOM_DENSITY), round(im.height / ROOM_DENSITY)],
                "source": f"SDXL base 1.0 + pixel-art-xl LoRA 0.6, seed {seed}, prompt «{prompt}, {TAIL}{extra}» "
                          f"(28.09, source assets/gen-sdxl/room/{oid}, tools/hires_generated.py room"
                          f"{', mirrored' if mirror else ''}){ROOM_NOTES.get(oid, '')}",
                "licence": "SDXL base 1.0: CreativeML Open RAIL++-M; Pixel Art XL LoRA: CreativeML Open RAIL-M "
                           "(docs/sdacha/12-storonnie-komponenty.md)",
                "status": "ready",
            }
            print(oid, png, out[oid]["size_px"])
    for stage, polys in ROOM_FRONT.items():
        bg = Image.open(ROOT / "assets" / "hires" / "room" / f"room-{stage}@3x.png").convert("RGBA")
        mask = Image.new("L", bg.size, 0)
        d = ImageDraw.Draw(mask)
        for poly in polys:
            d.polygon([(x * 3, y * 3) for x, y in poly], fill=255)
        front = Image.new("RGBA", bg.size, (0, 0, 0, 0))
        front.paste(bg, (0, 0), mask)
        png = save(front, f"room/front-{stage}@3x.png")
        reg["room"][stage]["front"] = png
        print(stage, png)


def main() -> None:
    reg_path = ROOT / "assets" / "registry.json"
    reg = json.loads(reg_path.read_text(encoding="utf-8"))
    if sys.argv[1:] == ["room"]:
        room(reg)
        reg_path.write_text(json.dumps(reg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
        return
    items(reg)
    buildings(reg)
    for pid, (name, prompt, seed, width) in PETS.items():
        src = SRC / f"{name}.png"
        hi = src.with_name(f"{name}_hi.png")
        clean_hires(src, 60, False, 4000)
        im = Image.open(hi).convert("RGBA")
        hi.unlink()
        k = width * 8 / im.width
        png, data, frame = sheet([(im, 700), (breathe(im, 0.97), 700), (im, 800)],
                                 [("sleep", 0, 1, "pingpong"), ("wake", 2, 2, "forward")], k,
                                 f"pets/{name}_sheet@8x.png")
        old = reg["pets"].get(pid, {})
        low = {k2: old[k2] for k2 in ("sheet", "data", "variant") if k2 in old and not str(old[k2]).startswith("hires/")}
        reg["pets"][pid] = {
            "sheet": png, "data": data, "frame_px": [round(frame[0] / 8), round(frame[1] / 8)],
            "tags": ["sleep", "wake"],
            **({"lowres": low} if low else ({"lowres": old["lowres"]} if "lowres" in old else {})),
            "source": f"SDXL base 1.0 + pixel-art-xl LoRA 0.6, seed {seed}, prompt «{prompt}, {TAIL}» "
                      f"(28.09, tools/hires_generated.py)",
            "status": "ready",
        }
        print(pid, png, frame)
    reg_path.write_text(json.dumps(reg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
