"""iOS, web and RuStore icons from the Android launcher icon (16.10).

    python tools/make_icon_from_launcher.py

The source of truth is Denis's variant 0 with a slight smile (commit 33dcc19): it exists only as the
Android adaptive foreground, android/.../mipmap-xxxhdpi/ic_launcher_foreground.png (432 px, transparent,
the 108-dp canvas). Android is not touched here. 🔴 tools/make_icon.py draws the older bust and would
overwrite the launcher PNGs — do not run it for the current icon.

Every other icon is the same picture as the Android launcher shows it: the foreground on the world's
night colour (WorldColors.night = ic_launcher_background), framed around the whole drawing
(shoulders off the bottom edge, ears and the coin inside). Opaque everywhere (App Store rejects an alpha channel in the 1024 icon; RuStore applies its own
corner mask). Maskable web icons keep the whole 108 canvas: browsers cut their own mask from it.
"""
import json
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
APP = ROOT / "app" / "finlit"
SRC = APP / "android/app/src/main/res/mipmap-xxxhdpi/ic_launcher_foreground.png"
IOS = APP / "ios/Runner/Assets.xcassets"
WEB = APP / "web"
STORE = APP / "assets/store/icon-512.png"
NIGHT = (0x15, 0x18, 0x33, 255)


def on_night(fg: Image.Image) -> Image.Image:
    out = Image.new("RGBA", fg.size, NIGHT)
    out.alpha_composite(fg)
    return out


def visible(fg: Image.Image) -> Image.Image:
    """The whole drawing in a square with a margin: shoulders run off the bottom edge (as in the
    launcher), ears and the coin stay inside. A plain 72/108 crop cut the coin off."""
    l, t, r, b = fg.getbbox()
    side = round(max(r - l, b - t) * 1.12)
    cx = (l + r) / 2
    x0 = round(cx - side / 2)
    y0 = b - side
    return fg.crop((x0, y0, x0 + side, y0 + side))


def sized(im: Image.Image, n: int) -> Image.Image:
    return im.resize((n, n), Image.LANCZOS).convert("RGB")


def main() -> None:
    fg = Image.open(SRC).convert("RGBA")
    square = on_night(visible(fg))
    full = on_night(fg)

    # iOS AppIcon: every file named in Contents.json, at its pixel size.
    icon_set = IOS / "AppIcon.appiconset"
    for img in json.loads((icon_set / "Contents.json").read_text(encoding="utf-8"))["images"]:
        pts = float(img["size"].split("x")[0])
        n = round(pts * int(img["scale"].rstrip("x")))
        sized(square, n).save(icon_set / img["filename"], optimize=True)

    # iOS launch screen: the raccoon on night (LaunchScreen.storyboard gets the night background).
    launch = IOS / "LaunchImage.imageset"
    bust = visible(fg)
    for suffix, n in (("", 168), ("@2x", 336), ("@3x", 504)):
        bust.resize((n, n), Image.LANCZOS).save(launch / f"LaunchImage{suffix}.png", optimize=True)

    # Web demo and RuStore.
    for n in (192, 512):
        sized(square, n).save(WEB / "icons" / f"Icon-{n}.png", optimize=True)
        sized(full, n).save(WEB / "icons" / f"Icon-maskable-{n}.png", optimize=True)
    sized(square, 32).save(WEB / "favicon.png", optimize=True)
    sized(square, 512).save(STORE, optimize=True)


if __name__ == "__main__":
    main()
