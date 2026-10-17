"""PNG -> WebP lossless for hi-res art (DEN-15, option A: smaller APK, same pixels).

Run from the repo root, then copy art into the app as usual:
    python tools/to_webp_lossless.py              # write .webp next to PNG sources, point JSON at .webp
    python tools/sync_app_art.py                  # app/finlit/assets/art gets only referenced files
    python tools/to_webp_lossless.py --verify     # every .webp vs its PNG source, pixel for pixel
    python tools/to_webp_lossless.py --batch 20   # at most 20 new files per run (resumable; low memory)

Convert, for every PNG under assets/hires/<folder> (FOLDERS):
  * WebP lossless=True, exact=True (keeps RGB under transparent pixels), method 6;
  * kept only if smaller than the PNG; otherwise the reference stays .png;
  * decoded RGBA of the WebP must equal the PNG's RGBA byte for byte, or the script exits 1;
  * the PNG source stays in assets/ (art source of truth); only the reference in JSON changes:
    assets/registry.json, app/finlit/assets/content/**, content/** — '<rel>.png' -> '<rel>.webp';
  * JSON files are read and written byte for byte (newline=''), and only if a path changed;
  * a converted file nobody references -> exit 1.

Verify: each .webp under the folders against the PNG next to it (RGBA equal), exit 1 on mismatch.
"""
import argparse
import glob
import io
import os
import sys

from PIL import Image

FOLDERS = ['gen/items', 'room']
ART = 'assets'
HIRES = f'{ART}/hires'
JSON_GLOBS = [f'{ART}/registry.json', 'app/finlit/assets/content/**/*.json', 'content/**/*.json']


def rgba(im: Image.Image) -> bytes:
    return im.convert('RGBA').tobytes()


def webp_bytes(png: Image.Image) -> bytes:
    b = io.BytesIO()
    png.convert('RGBA').save(b, 'WEBP', lossless=True, exact=True, method=6, quality=100)
    return b.getvalue()


def json_files() -> list[str]:
    out: list[str] = []
    for g in JSON_GLOBS:
        out += glob.glob(g, recursive=True)
    return sorted(set(out))


def convert(batch: int) -> int:
    converted: list[tuple[str, int, int]] = []
    kept: list[str] = []
    done_now = 0
    for folder in FOLDERS:
        for png_path in sorted(glob.glob(f'{HIRES}/{folder}/**/*.png', recursive=True)):
            webp_path = png_path[:-4] + '.webp'
            # Уже сконвертирован прежним запуском: проверить и посчитать, не жать заново.
            if os.path.exists(webp_path):
                try:
                    same = rgba(Image.open(webp_path)) == rgba(Image.open(png_path))
                except OSError:  # оборван убитым запуском — перекодировать
                    same = False
                if same:
                    converted.append((png_path, os.path.getsize(png_path),
                                      os.path.getsize(webp_path)))
                    continue
                os.remove(webp_path)
            if batch and done_now >= batch:
                continue
            done_now += 1
            src = Image.open(png_path)
            src.load()
            data = webp_bytes(src)
            before = os.path.getsize(png_path)
            if len(data) >= before:
                kept.append(png_path)
                continue
            back = Image.open(io.BytesIO(data))
            if back.size != src.size or rgba(back) != rgba(src):
                print(f'MISMATCH {png_path}: decoded WebP differs from PNG', file=sys.stderr)
                return 1
            with open(webp_path, 'wb') as f:
                f.write(data)
            converted.append((png_path, before, len(data)))

    files = json_files()
    texts = {p: open(p, encoding='utf-8', newline='').read() for p in files}
    original = dict(texts)
    unreferenced: list[str] = []
    for png_path, _, _ in converted:
        rel = os.path.relpath(png_path, ART).replace(os.sep, '/')
        hits = 0
        for p in files:
            n = texts[p].count(rel)
            if n:
                texts[p] = texts[p].replace(rel, rel[:-4] + '.webp')
                hits += n
        if hits == 0:
            unreferenced.append(rel)
    for p, t in texts.items():
        if t != original[p]:
            with open(p, 'w', encoding='utf-8', newline='') as f:
                f.write(t)

    b = sum(x[1] for x in converted)
    a = sum(x[2] for x in converted)
    print(f'converted {len(converted)} files: {b / 1e6:.2f} MB -> {a / 1e6:.2f} MB '
          f'({(b - a) / 1e6:.2f} MB saved); kept as PNG (WebP not smaller): {len(kept)}')
    print('JSON changed:', [p for p in files if texts[p] != original[p]])
    if unreferenced:
        print(f'UNREFERENCED ({len(unreferenced)}):', *unreferenced, sep='\n  ', file=sys.stderr)
        return 1
    return 0


def verify() -> int:
    n = 0
    for folder in FOLDERS:
        for webp_path in sorted(glob.glob(f'{HIRES}/{folder}/**/*.webp', recursive=True)):
            png_path = webp_path[:-5] + '.png'
            if not os.path.exists(png_path):
                print(f'NO SOURCE {png_path}', file=sys.stderr)
                return 1
            if rgba(Image.open(png_path)) != rgba(Image.open(webp_path)):
                print(f'MISMATCH {webp_path} vs {png_path}', file=sys.stderr)
                return 1
            n += 1
    print(f'verified {n} WebP files pixel for pixel against their PNG sources')
    return 0 if n else 1


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--verify', action='store_true')
    ap.add_argument('--batch', type=int, default=0, help='max new files this run (0 = all)')
    args = ap.parse_args()
    sys.exit(verify() if args.verify else convert(args.batch))
