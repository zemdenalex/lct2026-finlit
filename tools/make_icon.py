"""App icon from the hi-res raccoon (28.09): launcher mipmaps, adaptive foreground, RuStore 512.

    python tools/make_icon.py

The old icon was the squirrel of the previous game. The new one is Finni the raccoon from the team's
upload (assets/hires/finni/finni-a2-1@4x.png, tools/hires_art.py), head and shoulders on the world's
night colour (lib/core/world_theme.dart: WorldColors.night). tool/generate_store_icon_test.dart draws the old
squirrel and would overwrite these files — do not run it. Adaptive foreground keeps the bust inside
the central 66/108 safe zone, so any launcher mask (circle, squircle) leaves ears and chin whole.
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SRC = ROOT / "assets" / "hires" / "finni" / "finni-a2-1@4x.png"
RES = ROOT / "app" / "finlit" / "android" / "app" / "src" / "main" / "res"
STORE = ROOT / "app" / "finlit" / "assets" / "store" / "icon-512.png"
WEB = ROOT / "app" / "finlit" / "web"
NIGHT = (0x15, 0x18, 0x33, 255)
GOLD = (0xF4, 0xC5, 0x42, 255)
DENS = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def bust() -> Image.Image:
    im = Image.open(SRC).convert("RGBA")
    im = im.crop(im.getbbox())
    # head and shoulders: top 52 % of the figure, trimmed to what is drawn there
    top = im.crop((0, 0, im.width, round(im.height * 0.52)))
    top = top.crop(top.getbbox())
    # the upload's background removal leaves a 1-px light fringe: eat one pixel of the edge
    a = top.getchannel("A").filter(ImageFilter.MinFilter(3))
    top.putalpha(a)
    return top


def place(canvas: int, box: float, b: Image.Image, bottom: bool = True) -> Image.Image:
    """Bust fitted into a centred box of `box` × canvas; sits on the box's bottom edge."""
    side = canvas * box
    k = min(side / b.width, side / b.height)
    im = b.resize((round(b.width * k), round(b.height * k)), Image.LANCZOS)
    out = Image.new("RGBA", (canvas, canvas))
    x = (canvas - im.width) // 2
    y = round((canvas + side) / 2 - im.height) if bottom else (canvas - im.height) // 2
    out.alpha_composite(im, (x, y))
    return out


def main() -> None:
    b = bust()
    for d, k in DENS.items():
        # shoulders run to the bottom edge, so every launcher mask cuts them (no flat cut inside it);
        # the head stays inside the central 66/108 safe zone
        c = round(108 * k)
        fg = place(c, 0.74, b)
        fg = fg.transform(fg.size, Image.AFFINE, (1, 0, 0, 0, 1, -round(c * 0.13)))
        fg.save(RES / f"mipmap-{d}" / "ic_launcher_foreground.png", optimize=True)
        n = round(48 * k)
        legacy = Image.new("RGBA", (n, n))
        ImageDraw.Draw(legacy).rounded_rectangle((0, 0, n - 1, n - 1), radius=round(n * 0.22), fill=NIGHT)
        legacy.alpha_composite(place(n, 0.78, b))
        legacy.save(RES / f"mipmap-{d}" / "ic_launcher.png", optimize=True)
    # RuStore: a medallion — the bust clipped to the inside of a gold ring, shoulders run out at the rim
    store = Image.new("RGBA", (512, 512), NIGHT)
    inner = Image.new("L", (512, 512), 0)
    ImageDraw.Draw(inner).ellipse((66, 66, 446, 446), fill=255)
    medal = place(512, 0.78, b)
    medal = medal.transform(medal.size, Image.AFFINE, (1, 0, 0, 0, 1, -8))  # nudge down onto the rim
    clipped = Image.new("RGBA", (512, 512))
    clipped.paste(medal, (0, 0), Image.composite(medal.getchannel("A"), inner, inner))
    store.alpha_composite(clipped)
    ImageDraw.Draw(store).ellipse((56, 56, 456, 456), outline=GOLD, width=10)
    store.convert("RGB").save(STORE, optimize=True)
    # Web demo: regular icons = the medallion; maskable = bust on full night (browsers apply their mask)
    for n in (192, 512):
        store.resize((n, n), Image.LANCZOS).convert("RGB").save(WEB / "icons" / f"Icon-{n}.png", optimize=True)
        m = Image.new("RGBA", (n, n), NIGHT)
        m.alpha_composite(place(n, 0.74, b).transform((n, n), Image.AFFINE, (1, 0, 0, 0, 1, -round(n * 0.13))))
        m.convert("RGB").save(WEB / "icons" / f"Icon-maskable-{n}.png", optimize=True)
    store.resize((32, 32), Image.LANCZOS).convert("RGB").save(WEB / "favicon.png", optimize=True)
    print("icons written:", STORE)


if __name__ == "__main__":
    main()
