"""Копирует арт из assets/ в app/finlit/assets/art/ для сборки.

Берёт только файлы, на которые ссылается assets/registry.json (PNG, WebP и JSON),
без .aseprite и gen-test. Пути внутри art/ те же, что в реестре, поэтому код
разрешает id -> 'assets/art/' + путь из реестра.

    python tools/sync_app_art.py
"""
import json
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "assets"
DST = ROOT / "app" / "finlit" / "assets" / "art"
# .webp — арт без потерь (tools/to_webp_lossless.py, DEN-15).
KEEP = (".png", ".webp", ".json")


def referenced(node):
    if isinstance(node, dict):
        for v in node.values():
            yield from referenced(v)
    elif isinstance(node, list):
        for v in node:
            yield from referenced(v)
    elif isinstance(node, str) and node.endswith(KEEP) and not node.startswith("gen-test"):
        yield node


def main():
    registry = json.loads((SRC / "registry.json").read_text(encoding="utf-8"))
    if DST.exists():
        shutil.rmtree(DST)
    files = sorted(set(referenced(registry)))
    for rel in files:
        src = SRC / rel
        if not src.exists():
            raise SystemExit(f"registry.json ссылается на несуществующий файл: {rel}")
        dst = DST / rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
    shutil.copy2(SRC / "registry.json", DST / "registry.json")
    print(f"{len(files) + 1} файлов -> {DST.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
