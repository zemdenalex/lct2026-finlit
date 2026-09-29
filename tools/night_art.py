"""Night run 29.09 (art/content track): PLACEHOLDER pictures for dishes, generated locally with SDXL.

    python tools/night_art.py gen [id ...]     # one image at a time, 768 px, stops if free VRAM < 3 GB
    python tools/night_art.py build [id ...]   # background off, trim, @4x, registry entries
    python tools/night_art.py prompts          # docs/night-2909/prompty-eda-i-komnata.txt
    python tools/night_art.py sheet            # contact sheet of all night pictures (for looking at them)
    python tools/sync_app_art.py               # then copy into the app

Everything here is a PLACEHOLDER: Denis draws the final assets (prompts: docs/night-2909/prompty-eda-i-komnata.txt).
Sources go to assets/gen-sdxl/night/, results to assets/hires/night/ — nothing existing is overwritten.
Same model, LoRA strength, tail and size as tools/hires_generated.py items (see there for the reasoning).
Dishes that already exist in economy.json get their own picture by changing `items.<id>.image` in the registry;
dishes that are only proposed (docs/night-2909/kontent-predlozheniya.md) live under `night_items`.
"""
import json
from collections import Counter
import subprocess
import sys
import tempfile
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
import hires_generated as hg  # noqa: E402
from hires_art import save  # noqa: E402

ROOT = hg.ROOT
SRC = ROOT / "assets" / "gen-sdxl" / "night"
MIN_FREE_MB = 3000
SIZE = "768x768"

# id: (prompt head, seed, extra tail, fixes). Existing dishes first (economy.json food.options), then proposals.
DISHES = {
    "food_soup": ("a bowl of chicken noodle soup with carrot slices and dill, and a slice of bread beside it", 51,
                  ", no frame, no tray", {}),
    "food_syrniki": ("a plate of golden fried cottage cheese pancakes (syrniki) with fresh strawberries and "
                     "blueberries and a spoon of sour cream, no fork, no cutlery", 52, ", no frame, no tray", {}),
    "food_burger": ("a cheeseburger with lettuce and tomato, and a pile of french fries next to it, on a small paper tray", 52,
                    ", no frame, no tray", {}),
    "food_fish": ("a baked fish fillet on a plate with steamed broccoli, carrots and a lemon slice", 51,
                  ", no frame, no tray", {}),
}

NT = ", no frame, no tray"
DISHES.update({  # proposed dishes: price / happiness / energy_now in docs/night-2909/kontent-predlozheniya.md
    "food_bread_tea": ("a sandwich with butter and cheese and a cup of tea", 51, NT, {}),
    "food_oatmeal": ("a bowl of oatmeal porridge with sliced banana and a few raisins", 51, NT, {}),
    "food_pasta": ("a plate of pasta with a sausage cut in slices and a little tomato sauce", 51, NT, {}),
    "food_omelet": ("a fluffy omelette with tomato and green pepper slices on a plate", 51, NT, {}),
    "food_icecream": ("two scoops of ice cream, one pink and one cream, in a waffle cone", 51, NT, {}),
    "food_sushi": ("one round plate with six sushi rolls and two salmon nigiri, close up, filling the picture", 53, NT, {}),
    # decor in the three existing groups (posters -> wall, plants -> floor, light -> ceiling)
    "poster_space": ("a framed poster of a rocket flying among planets and stars", 51, "", {}),
    "poster_sea": ("a framed poster of a sailing boat on the sea with a big sun", 51, "", {}),
    "poster_dino": ("a framed poster with a friendly green dinosaur, the frame alone", 53, ", nothing beside the frame", {}),
    "plant_lemon": ("a small lemon tree with yellow lemons in a large pot", 53, ", no table, no shelf, no floor", {}),
    "plant_fern": ("a leafy green fern in a round ceramic pot", 53, ", no table, no shelf, no floor", {}),
    "light_lava": ("a purple lava lamp with a tall glass capsule full of glowing orange wax blobs on a wide metal base", 53, ", no table, no shelf, no floor", {}),
    "light_star": ("a cute star-shaped night lamp standing on a small round base, glowing warm yellow", 51, "", {}),
    # new groups: need a slot from the screens track
    "decor_globe": ("a desk globe on a wooden stand", 53, ", no table, no shelf, no floor", {}),
    "decor_books": ("a short stack of colourful books with a small mug on top", 53, ", no table, no shelf, no floor", {}),
    "decor_rug": ("a round colourful braided rug with concentric rings of red, yellow and blue lying on the floor, seen at a slant so it looks like an oval", 53, "", {}),
    "decor_bear": ("a soft brown teddy bear sitting", 51, "", {}),
})

# City props and buildings (isometric, hg.CITY_TAIL) and room objects (side view, hg.TAIL): the map/room have room
# for them, the screens track places them. META: id -> (folder, mode, size). mode "side": longest side in logical px;
# "box": fits w x h logical px (a building); "height": logical px tall (room object, Finni stands ~114 tall).
META = {}
CITY_NT = ", no frame"
for _id, (_head, _kind, _size) in {
    "city_tree": ("a round leafy green tree with a brown trunk", "side", 40),
    "city_lamp": ("one single tall vintage black cast-iron street lamp with a thick base and a big glowing lantern", "side", 44),
    "city_bench": ("a wooden park bench with a small green bin beside it", "side", 40),
    "city_fountain": ("a small round stone fountain with sparkling water", "side", 56),
    "city_busstop": ("a bus stop shelter with a blue sign and a bench", "side", 56),
    "city_kiosk": ("a small ice cream kiosk with a red and white striped awning", "side", 48),
    "city_flowerbed": ("a square wooden flower bed full of red and yellow tulips", "side", 44),
    "city_cafe": ("the outside of a small cozy cafe building seen from the street, with a striped awning, a coffee cup sign and two small outdoor tables", "box", (120, 84)),
    "city_school": ("one small red brick school building with a plain blue flag and a big clock", "box", (120, 84)),
}.items():
    DISHES[_id] = (_head, 75 if _id in ('city_cafe', 'city_school') else 74, CITY_NT, {})
    META[_id] = ("city", _kind, _size)
for _id, (_head, _h) in {
    "room_desk": ("a small wooden desk with a laptop and a desk lamp, side view, no wall behind", 62),
    "room_bookshelf": ("a tall wooden bookshelf full of colourful books and a small plant, front view", 92),
    "room_armchair": ("a cozy red armchair with a striped blanket, front view", 56),
    "room_clock": ("a round wall clock with a wooden frame, front view", 26),
    "room_toybox": ("an open wooden toy box with a ball, blocks and a toy car, front view", 34),
}.items():
    DISHES[_id] = (_head, 33 if _id == "room_desk" else 31, "", {})
    META[_id] = ("room", "height", _h)
# Generated but off-style on review (cafe: cropped tall facade; school: five buildings; lamp: four lamps or a broken one) — prompts only, no placeholder.
REJECTED = {"city_cafe", "city_school", "city_lamp"}

# Event pictures (docs/night-2909/kontent-predlozheniya.md §3): one small still-life per event, ITEM_TAIL style.
for _id, _head in {
    "event_receipt_check": "a long white shop receipt with printed lines curling down, and a magnifying glass on top of it",
    "event_lemonade_stand": "a small wooden lemonade stand with a striped awning, a jug of lemonade, cups and lemons",
    "event_pizza_split": "a whole pizza in an open box with four coins next to it",
    "event_compare_prices": "two paper price tags hanging side by side, one showing a big number and one a smaller number",
    "event_free_trial": "a smartphone showing a gift box and a small calendar with a circled date",
    "event_spare_change": "a pink piggy bank with a few coins falling into it",
    "event_rain_umbrella": "a bright yellow umbrella with rain drops falling on it",
    "event_pet_toy": "a red rubber ball and a rope toy on a small pet bed",
    "event_lend_coins": "two hands passing one gold coin to each other",
    "event_three_for_two": "three packs of colourful stickers tied with a sale ribbon",
}.items():
    DISHES[_id] = (_head, 83 if _id in ('event_receipt_check', 'event_compare_prices') else 81, ", no frame", {})
    META[_id] = ("events", "side", 80)


def _reseed() -> None:
    for i, seed in RESEED.items():
        h, _s, e, f = DISHES[i]
        DISHES[i] = (h, seed, e, f)


EXISTING = {"food_soup", "food_syrniki", "food_burger", "food_fish"}


def tail_for(iid: str) -> str:
    kind = META.get(iid, ("items",))[0]
    if kind == "city":
        if META[iid][1] == "box":
            return hg.CITY_TAIL + ", only one building, one single subject"
        return hg.ITEM_TAIL + ", isometric three-quarter view, only one single object, nothing else in the picture"
    if iid in ANGLE_IDS:
        return (hg.TAIL if kind == "room" else hg.ITEM_TAIL) + ANGLE
    if kind == "events":
        return hg.ITEM_TAIL + ", only one single object group, nothing else in the picture"
    return {"room": hg.TAIL}.get(kind, hg.ITEM_TAIL)


def free_mb() -> int:
    out = subprocess.run(["nvidia-smi", "--query-gpu=memory.free", "--format=csv,noheader,nounits"],
                         capture_output=True, text=True).stdout.split()
    return int(out[0])


def gen(ids: list[str], force: bool) -> None:
    SRC.mkdir(parents=True, exist_ok=True)
    for iid in ids:
        out = SRC / f"{iid}.png"
        if out.exists() and not force:
            continue
        free = free_mb()
        if free < MIN_FREE_MB:
            sys.exit(f"STOP: free VRAM {free} MB < {MIN_FREE_MB} MB — not generating {iid}")
        head, seed, extra, _ = DISHES[iid]
        prompt = f"{head}, {tail_for(iid)}{extra}"
        print(f"[{iid}] free VRAM {free} MB", flush=True)
        r = subprocess.run([sys.executable, str(ROOT / "tools" / "sdxl_pixel.py"), "--prompt", prompt,
                            "--seed", str(seed), "--size", SIZE, "--lora-strength", "0.6", "--out", str(out),
                            "--timeout", "300"], cwd=ROOT)
        if r.returncode:
            sys.exit(f"STOP: generation of {iid} failed ({r.returncode})")


# Room and decor set: ONE angle (three-quarter view from slightly above for things standing on the floor, straight
# front for wall things) and ONE scale. Finni is ~114 logical px tall (~140 cm), so 1 cm ~ 0.8 px. Every night picture
# is snapped to a grid of 1 cell = 1 logical px (4 px at @4x), the grain of the Finni sprites, so pixels are equally
# big everywhere. WORLD: id -> (dimension, cells): "h" height, "w" width, "side" longest side.
WORLD = {
    "poster_space": ("side", 44), "poster_sea": ("side", 44), "poster_dino": ("side", 44),
    "plant_fern": ("h", 50), "plant_lemon": ("h", 80), "light_lava": ("h", 46), "light_star": ("h", 32),
    "decor_globe": ("h", 34), "decor_books": ("h", 24), "decor_bear": ("h", 34), "decor_rug": ("w", 96),
    "room_desk": ("h", 60), "room_bookshelf": ("h", 96), "room_armchair": ("h", 56), "room_clock": ("side", 26),
    "room_toybox": ("h", 32), "city_lamp": ("h", 44),
}
ANGLE = ", three-quarter view from slightly above, only one single object, isolated, no wall, no floor, no window"
ANGLE_IDS = {"decor_rug", "decor_books", "room_desk", "room_bookshelf", "room_armchair", "light_lava", "light_star"}
RESEED = {i: 91 for i in ANGLE_IDS | {"city_lamp"}}
RESEED.update({"room_armchair": 93, "room_bookshelf": 93, "room_desk": 93, "light_lava": 92, "light_star": 92, "city_lamp": 92})  # regenerated in the QA pass (30.09): new seed, new wording
QUANT = 24


# Art track 2 (29.09 day): furniture for the one-layout room (content/room_layout.json) and work items for jobs/shop.
# Same pipeline, tail, LoRA and grid snap as the night set. ids: room_<thing>_<stage> for per-stage furniture.
ART2_ROOM = {  # id: (prompt head, WORLD dimension, cells)
    "room_bed_village": ("a thin old mattress lying on the floor with a green plaid blanket and a white pillow", "w", 92),
    "room_bed_town": ("a wooden single bed with an orange checkered blanket and a white pillow, long side facing the viewer", "w", 92),
    "room_bed_moscow": ("a modern single bed with a soft grey headboard, a green checkered blanket and two pillows, long side facing the viewer", "w", 92),
    "room_desk_village": ("a simple desk made of a wooden board on two wooden crates with a small wooden stool", "h", 58),
    "room_desk_town": ("a wooden writing desk with drawers, a wooden chair and a small desk lamp", "h", 62),
    "room_desk_moscow": ("a modern white desk with a black office chair and a small desk lamp", "h", 64),
    "room_cabinet": ("a small wooden bedside cabinet with one drawer and a small door, empty top", "h", 50),
    "room_piggy": ("a large pink ceramic piggy bank with a coin slot on its back", "h", 22),
    "room_pet_corner": ("a round soft pet bed cushion with a small food bowl beside it on a small round rug", "w", 60),
}
for _id, (_head, _dim, _n) in ART2_ROOM.items():
    DISHES[_id] = (_head, 91, "", {})
    META[_id] = ("room", "height", _n)
    WORLD[_id] = (_dim, _n)
    ANGLE_IDS.add(_id)
NO_DIGITS = ", no numbers, no digits, no letters, blank screen"
ART2_WORK = {  # work items: jobs board and shop cards (items side 64 like the other goods)
    "tech_laptop": "a simple grey laptop, open, with a plain blue screen",
    "tech_laptop_pro": "a sleek dark silver laptop, open, with a glowing plain purple screen and a small mouse",
    "transport_bike": "a red city bicycle with a basket, side view",
    "transport_scooter": "a blue kick scooter, side view",
    "transport_skateboard": "a green skateboard with yellow wheels, three-quarter view",
    "work_cash_register": "a shop cash register with a small drawer open with coins inside",
    "work_garden_tools": "a watering can, a small shovel and a rake leaning together",
    "work_courier_bag": "a big yellow courier delivery backpack box",
    "work_ledger": "an open ledger notebook with lines and a calculator and a pencil beside it",
    "work_price_tags": "a shop shelf label holder with two blank price tags and a shopping basket",
    "work_dog_leash": "a red dog leash coiled with a dog treat bag",
}
for _id, _head in ART2_WORK.items():
    DISHES[_id] = (_head, 51, NO_DIGITS, {})
    META[_id] = ("work", "side", 64)



def eat_cream(im: Image.Image, ref: tuple[int, int, int], tol: int) -> Image.Image:
    """Erase leftover background tints (pale discs, halos) that touch the transparent area or the border."""
    import numpy as np
    from scipy import ndimage

    a = np.array(im)
    near = (np.abs(a[:, :, :3].astype(int) - np.array(ref)).sum(axis=2) <= tol) & (a[:, :, 3] > 0)
    clear = a[:, :, 3] == 0
    lab, n = ndimage.label(near | clear)
    edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) | set(np.unique(lab[clear]))
    kill = np.isin(lab, [i for i in edge if i]) & near
    a[kill] = 0
    return Image.fromarray(a)


SQUASH = {"decor_rug": 0.5}


def strip_corners(im: Image.Image, tol: int = 50) -> Image.Image:
    """Erase a flat backdrop rectangle: the region around each opaque corner pixel that looks like it."""
    import numpy as np
    from scipy import ndimage

    a = np.array(im)
    rgb = a[:, :, :3].astype(int)
    h, w = a.shape[:2]
    for y, x in ((0, 0), (0, w - 1), (h - 1, 0), (h - 1, w - 1)):
        if a[y, x, 3]:
            lab, _ = ndimage.label((a[:, :, 3] > 0) & (np.abs(rgb - rgb[y, x]).sum(axis=2) <= tol))
            a[lab == lab[y, x]] = 0
    return Image.fromarray(a)


def strip_disc(im: Image.Image) -> Image.Image:
    """Event pictures often sit on a pale round backdrop. Its colour is the biggest cream-like region that touches
    the edge of the picture; erase that region (only that connected part, so cream inside objects stays)."""
    import numpy as np
    from scipy import ndimage

    a = np.array(im)
    rgb = a[:, :, :3].astype(int)
    op = a[:, :, 3] > 0
    creamy = op & (rgb[:, :, 0] >= 225) & (rgb[:, :, 0] >= rgb[:, :, 1]) & (rgb[:, :, 1] >= rgb[:, :, 2])         & (rgb[:, :, 0] - rgb[:, :, 2] <= 70) & (rgb[:, :, 0] - rgb[:, :, 2] >= 10)
    cols = Counter(map(tuple, (rgb[creamy] >> 3).tolist()))
    if not cols:
        return im
    ref = np.array(cols.most_common(1)[0][0]) * 8 + 4
    near = op & (np.abs(rgb - ref).sum(axis=2) <= 40)
    lab, n = ndimage.label(near)
    if not n:
        return im
    sizes = ndimage.sum(np.ones_like(lab), lab, range(1, n + 1))
    big = int(np.argmax(sizes)) + 1
    edge = {*lab[0], *lab[-1], *lab[:, 0], *lab[:, -1]}
    if sizes.max() < 0.2 * op.sum() or big not in edge:
        return im
    a[lab == big] = 0
    return Image.fromarray(a)


def ring_cream(im: Image.Image):
    """Dominant colour of the outer ring of the trimmed picture if it is cream-like (a leftover background disc)."""
    import numpy as np

    a = np.array(im)
    ring = np.zeros(a.shape[:2], bool)
    ring[:3], ring[-3:], ring[:, :3], ring[:, -3:] = True, True, True, True
    px = a[ring & (a[:, :, 3] > 0)][:, :3]
    if len(px) < 0.15 * ring.sum():
        return None
    c = Counter(map(tuple, (px >> 4).tolist())).most_common(1)[0]
    col = tuple(int(v) * 16 + 8 for v in c[0])
    r, g, b = col
    if c[1] / len(px) >= 0.3 and r >= 215 and 12 <= r - b <= 70 and r >= g >= b:
        return col
    return None


def snap(iid: str, work: Path) -> Image.Image:
    """Source -> background off -> grid snap (dominant colour per cell) -> 24 colours -> binary alpha. 1 cell = 1 px."""
    from pixel_clean import downscale_mode, drop_orphans, drop_strays

    hg.FIXES[iid] = DISHES[iid][3]
    hi = hg.item_image(iid, work)  # background off, trimmed, full resolution
    src = Image.open(SRC / f"{iid}.png").convert("RGBA")
    ref = hg.border_colour(src)
    folder, mode, size = META.get(iid, ("items", "side", hg.ITEM_SIDE))
    if iid in WORLD:
        mode, size = WORLD[iid]
    if mode == "box":
        n = max(hi.width / size[0], hi.height / size[1])
    elif mode == "w":
        n = hi.width / size
    elif mode == "h":
        n = hi.height / size
    else:
        n = max(hi.size) / size
    if iid in SQUASH:  # a round rug drawn from above -> the oval it makes seen at a slant
        hi = hi.resize((hi.width, round(hi.height * SQUASH[iid])), Image.LANCZOS)
        n = hi.width / size if mode == "w" else n
    small = downscale_mode(hi, n)
    small = eat_cream(small, ref, 75)
    if folder in ("events", "room") or iid in ("light_lava",):
        small = strip_disc(small)
    if iid == "light_lava":
        small = strip_corners(small)
    a = small.getchannel("A").point(lambda v: 255 if v > 128 else 0)
    rgb = small.convert("RGB").quantize(colors=QUANT, method=Image.Quantize.MEDIANCUT,
                                        dither=Image.Dither.NONE).convert("RGB")
    out = rgb.convert("RGBA")
    out.putalpha(a)
    out = drop_strays(drop_orphans(out))
    bbox = out.getchannel("A").getbbox()
    return out.crop(bbox) if bbox else out


def build(ids: list[str]) -> None:
    reg_path = ROOT / "assets" / "registry.json"
    reg = json.loads(reg_path.read_text(encoding="utf-8"))
    night = reg.setdefault("night_items", {})
    night["_note"] = ("PLACEHOLDER pictures generated the night of 29.09 for proposed content "
                      "(docs/night-2909/kontent-predlozheniya.md). Not in the game until the rules track adds the "
                      "id to economy.json. Grid-snapped: 1 source cell = 1 logical px = 4 px at @4x, transparent "
                      "background, 24 colours. tools/night_art.py")
    hg.ITEM_SRC = SRC
    with tempfile.TemporaryDirectory() as work:
        for iid in ids:
            if iid in REJECTED or not (SRC / f"{iid}.png").exists():
                print("skip (no source):", iid)
                continue
            head, seed, extra, fixes = DISHES[iid]
            folder = META.get(iid, ("items",))[0]
            small = snap(iid, Path(work))
            im = small.resize((small.width * hg.ITEM_DENSITY, small.height * hg.ITEM_DENSITY), Image.NEAREST)
            png = save(im, f"night/{folder}/{iid}@{hg.ITEM_DENSITY}x.png")
            entry = {
                "image": png,
                "size_px": [small.width, small.height],
                "source": f"PLACEHOLDER (night 29.09): SDXL base 1.0 + pixel-art-xl LoRA 0.6, seed {seed}, "
                          f"{SIZE}, prompt «{head}, {tail_for(iid)}{extra}» (tools/night_art.py, source "
                          f"assets/gen-sdxl/night/{iid}.png), grid-snapped to 1 cell = 1 logical px, 24 colours, "
                          f"transparent background. Final asset comes from Denis.",
                "licence": "SDXL base 1.0: CreativeML Open RAIL++-M; Pixel Art XL LoRA: CreativeML Open RAIL-M "
                           "(docs/sdacha/12-storonnie-komponenty.md)",
                "status": "placeholder",
            }
            if iid in EXISTING:
                reg["items"][iid].update(entry)
            else:
                night[iid] = entry
            print(iid, png, entry["size_px"])
    reg_path.write_text(json.dumps(reg, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


def sheet(name: str = "_sheet.png") -> None:
    files = [f for f in sorted((ROOT / "assets" / "hires" / "night").rglob("*@4x.png")) if "finni" not in f.parts]
    cell = 256
    cols = 4
    rows = (len(files) + cols - 1) // cols
    img = Image.new("RGBA", (cols * cell, rows * cell), (44, 62, 74, 255))  # dark: cream leftovers show
    for i, f in enumerate(files):
        im = Image.open(f).convert("RGBA")
        im.thumbnail((cell - 8, cell - 8))
        img.paste(im, ((i % cols) * cell + 4, (i // cols) * cell + 4), im)
    out = ROOT / "assets" / "gen-sdxl" / "night" / name
    img.save(out)
    print(out, len(files))


def main() -> None:
    cmd, rest = (sys.argv[1] if len(sys.argv) > 1 else ""), [a for a in sys.argv[2:] if not a.startswith("--")]
    ids = [a for a in rest if not a.endswith('.png')] or list(DISHES)
    if cmd == "gen":
        gen(ids, "--force" in sys.argv)
    elif cmd == "build":
        build(ids)
    elif cmd == "sheet":
        sheet(*[a for a in sys.argv[2:] if a.endswith(".png")])
    elif cmd == "scale":
        scale_sheet()
    elif cmd == "prompts":
        prompts()
    else:
        sys.exit(__doc__)



def scale_sheet() -> None:
    """Finni next to the whole room/decor set at one scale (2 px per logical px), feet on one line."""
    fin = Image.open(ROOT / "assets" / "hires" / "finni" / "finni-a2-1@4x.png").convert("RGBA")
    k = 114 * 4 / fin.height
    fin = fin.resize((round(fin.width * k), round(fin.height * k)), Image.LANCZOS)
    ids = [i for i in WORLD if i.startswith(("poster", "plant", "light", "decor", "room"))]
    things = [("finni", fin)] + [(i, Image.open(ROOT / "assets" / "hires" / "night" /
                                                   ("room" if i.startswith("room") else "items") /
                                                   f"{i}@4x.png").convert("RGBA")) for i in ids]
    things = [(n, im.resize((im.width // 2, im.height // 2), Image.NEAREST if n != "finni" else Image.LANCZOS))
              for n, im in things]
    W = sum(im.width + 12 for _, im in things) + 12
    H = max(im.height for _, im in things) + 24
    sh = Image.new("RGBA", (W, H), (44, 62, 74, 255))
    x = 12
    for _, im in things:
        sh.alpha_composite(im, (x, H - 12 - im.height))
        x += im.width + 12
    out = ROOT / "assets" / "gen-sdxl" / "night" / "_scale_sheet.png"
    sh.save(out)
    print(out, sh.size)


RU = {
    "food_soup": "Суп с хлебом", "food_syrniki": "Сырники с ягодами", "food_burger": "Бургер с картошкой",
    "food_fish": "Рыба с овощами", "food_bread_tea": "Бутерброд с чаем (предложено)",
    "food_oatmeal": "Овсянка с бананом (предложено)", "food_pasta": "Макароны с сосиской (предложено)",
    "food_omelet": "Омлет с овощами (предложено)", "food_icecream": "Мороженое (предложено)",
    "food_sushi": "Роллы (предложено)", "poster_space": "Плакат «Космос»", "poster_sea": "Плакат «Море»",
    "poster_dino": "Плакат «Динозавр»", "plant_lemon": "Лимонное деревце", "plant_fern": "Папоротник",
    "light_lava": "Лава-лампа", "light_star": "Ночник-звезда", "decor_globe": "Глобус",
    "decor_books": "Стопка книг с кружкой", "decor_rug": "Круглый ковёр", "decor_bear": "Мягкий мишка",
    "city_tree": "Дерево", "city_lamp": "Уличный фонарь", "city_bench": "Скамейка с урной",
    "city_fountain": "Фонтан", "city_busstop": "Автобусная остановка", "city_kiosk": "Киоск с мороженым",
    "city_flowerbed": "Клумба с тюльпанами", "city_cafe": "Кафе (здание)", "city_school": "Школа (здание)",
    "event_receipt_check": "Событие: чек не сходится", "event_lemonade_stand": "Событие: лимонад в парке",
    "event_pizza_split": "Событие: пицца на всех", "event_compare_prices": "Событие: цены в двух магазинах",
    "event_free_trial": "Событие: неделя бесплатно", "event_spare_change": "Событие: сдача в копилку",
    "event_rain_umbrella": "Событие: дождь, а зонта нет", "event_pet_toy": "Событие: игрушка для питомца",
    "event_lend_coins": "Событие: друг просит одолжить", "event_three_for_two": "Событие: три по цене двух",
    "room_desk": "Стол с ноутбуком и лампой", "room_bookshelf": "Книжный шкаф", "room_armchair": "Кресло с пледом",
    "room_clock": "Настенные часы", "room_toybox": "Ящик с игрушками",
}
CTX = ("for the kids' money game 'Finni', where kids aged 7-11 learn to plan pocket money and a friendly creature "
       "chooses what to eat, wear and buy")
STYLE = ("Detailed cozy lo-fi pixel art, clean square pixel grid, 3-5 shades per colour, outlines in a darker shade "
         "of each object's own colour, soft dark oval shadow under the object")
AVOID = ("Avoid: anime style, pure black outlines, anti-aliasing, blur, gradients, 3D render, glossy plastic, text, "
         "letters, logos, watermark, background scenery")


def prompts() -> None:
    lines = ["ПРОМПТЫ ДЛЯ ФИНАЛЬНЫХ КАРТИНОК: еда, декор, город, комната. Ночь 29.09. Каждая строка «Generate image: …» — готовый "
             "промпт целиком, копировать одну строку. Каждый запрос даёт 4 варианта сеткой 2×2 на общем светлом фоне #EFE9DF; "
             "лучший вариант сохранить в assets/gen-test/<id>.png и прогнать python tools/pixel_clean.py --hires, "
             "потом положить в assets/hires/... и поправить запись в assets/registry.json (status: ready). "
             "Стиль, палитра и Avoid взяты из docs/prompty-generacii.txt, новых запретов не добавлено. "
             "Placeholder-версии этих же картинок лежат в assets/hires/night/ — по ним видно масштаб и ракурс.", ""]
    n = 0
    for iid, (head, _seed, _extra, _f) in DISHES.items():
        n += 1
        folder = META.get(iid, ("items",))[0]
        if folder == "city":
            ctx = (f"City object {CTX}; it must read as {head} at first glance, part of a small cosy town seen from "
                   "above at an angle")
            pic = (f"Four variations of {head}, isometric view, standing on its own small square ground tile, in one image "
                   "as a 2x2 grid, one per tile, same size and viewing angle")
            avoid = AVOID + ", real brands, cars, people"
        elif folder == "events":
            ctx = (f"Small event picture {CTX}; it is the card picture of a money situation and must read as {head} "
                   "at first glance")
            pic = (f"Four variations of {head}, one single object group, front three-quarter view, in one image as a "
                   "2x2 grid, one per tile, same size")
            avoid = AVOID + ", people, real brands, currency symbols"
        elif folder == "room":
            ctx = f"Room furniture {CTX}; it must read as {head} at first glance, seen in a cosy child's room"
            pic = (f"Four variations of {head}, straight side or front view, in one image as a 2x2 grid, one per tile, "
                   "same size")
            avoid = AVOID + ", wall and floor around it"
        elif iid.startswith("food_"):
            ctx = (f"Food icon {CTX}; it must read as {head} at first glance and look tasty, "
                   "not like a photo")
            pic = (f"Four variations of {head}, seen from a slight angle above, in one image as a 2x2 grid, one dish per "
                   "tile, same size, filling the tile")
            avoid = AVOID + ", frame, card or tray around the dish, cutlery cut by the edge"
        else:
            ctx = f"Room decor item {CTX}; it must read as {head} at first glance, cosy and child-friendly"
            pic = (f"Four variations of {head}, front view, in one image as a 2x2 grid, one per tile, same size, "
                   "nothing else beside it")
            avoid = AVOID + ", table, shelf or floor under it"
        lines += [f"{n}. {RU[iid]} ({iid})",
                  f"Generate image: {ctx}. {pic}, each on its own square tile with flat light background #EFE9DF. "
                  f"{STYLE}. {avoid}.", ""]
    out = ROOT / "docs" / "night-2909" / "prompty-eda-i-komnata.txt"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("\n".join(lines), encoding="utf-8")
    print(out, n)

# Critique round 1 (29.09 day): off-layout or off-brief sources regenerated with new wording and seed.
ART2_REDO = {
    "room_bed_village": ("a thin old mattress lying directly on the floor with a green plaid blanket and a pillow, no bed frame, seen from the foot end", 95),
    "room_bed_town": ("a single bed with a wooden headboard, an orange checkered blanket and two pillows, long side facing the viewer", 91),
    "room_desk_town": ("a wooden desk with a wooden chair and a small desk lamp", 91),
    "room_pet_corner": ("an empty round soft pet bed cushion and a small food bowl beside it, nothing inside the bed", 95),
    "tech_laptop_pro": ("an open dark silver laptop seen from the front at a slight angle, keyboard visible, glowing plain purple screen", 57),
    "transport_skateboard": ("one single green skateboard with yellow wheels lying flat, three-quarter view", 55),
    "work_cash_register": ("a shop cash register with an open drawer with coins, blank display", 55),
    "work_price_tags": ("two blank paper price tags hanging on strings, and a small shopping basket", 55),
}
for _id, (_head, _seed) in ART2_REDO.items():
    DISHES[_id] = (_head, _seed) + DISHES[_id][2:]
    if _id in RESEED:
        RESEED[_id] = _seed

RU.update({
    "room_bed_village": "Кровать — деревня", "room_bed_town": "Кровать — город", "room_bed_moscow": "Кровать — Москва",
    "room_desk_village": "Стол со стулом — деревня", "room_desk_town": "Стол со стулом — город",
    "room_desk_moscow": "Стол со стулом — Москва", "room_piggy": "Копилка на тумбе", "room_cabinet": "Тумба",
    "room_pet_corner": "Место питомца", "tech_laptop": "Ноутбук", "tech_laptop_pro": "Мощный ноутбук",
    "transport_bike": "Велосипед", "transport_scooter": "Самокат", "transport_skateboard": "Скейт",
    "work_cash_register": "Работа: касса", "work_garden_tools": "Работа: садовые инструменты",
    "work_courier_bag": "Работа: сумка курьера", "work_ledger": "Работа: тетрадь учёта и калькулятор",
    "work_price_tags": "Работа: ценники", "work_dog_leash": "Работа: поводок",
})

_reseed()


if __name__ == "__main__":
    main()
