"""High-resolution pets generated locally with SDXL (28.09) — the ones the team's uploads lack.

    python tools/hires_generated.py        # then: python tools/sync_app_art.py

Uploads (tools/hires_art.py) cover the kitten and the frog. Hamster, fish, turtle and dog were
generated with Stable Diffusion XL base 1.0 + nerijs/pixel-art-xl LoRA at strength 0.6 (weaker
than the default 0.9, so pixels stay small — «high res, not 8/16-bit», 28.09) through
tools/sdxl_pixel.py. Sources live in assets/gen-sdxl/pets/; prompts and seeds are below, so every
file can be made again. Same output format as hires_art.py: @8x sheets, sleep = breathing pair,
wake = the same pose (one drawing per pet).
"""
import json
import sys
from pathlib import Path

from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parent))
from hires_art import breathe, sheet  # noqa: E402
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
}


def main() -> None:
    reg_path = ROOT / "assets" / "registry.json"
    reg = json.loads(reg_path.read_text(encoding="utf-8"))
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
