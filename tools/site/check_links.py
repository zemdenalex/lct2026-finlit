"""Open every submission link the way an expert does in an incognito window: no cookies, no key.

Usage: python tools/site/check_links.py [tools/site/links.json]
Prints one line per link: 🟢 ok / 🔴 fail / ⚪ not set, with HTTP code, content type and size.
Exit code 1 if any set link fails, so it can gate the final form fill.
"""
import json
import sys
import urllib.request
from pathlib import Path

EXPECT = {  # key -> substring the Content-Type must contain
    "demo": "text/html", "eksperty": "text/html", "apk": "android.package-archive",
    "docs": "wordprocessingml", "slides": "pdf", "repo": "text/html", "video": "video/mp4",
}


def check(url, want):
    req = urllib.request.Request(url, method="GET", headers={"User-Agent": "Mozilla/5.0 (incognito check)"})
    with urllib.request.urlopen(req, timeout=30) as r:
        ctype = r.headers.get("Content-Type", "")
        size = r.headers.get("Content-Length", "?")
        r.read(2048)
        return r.status, ctype, size, (want in ctype)


def main():
    path = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).with_name("links.json"))
    links = json.loads(path.read_text(encoding="utf-8"))
    bad = 0
    for key, url in links.items():
        if not url:
            print(f"⚪ {key:9} не задана")
            continue
        try:
            code, ctype, size, ok = check(url, EXPECT.get(key, ""))
            ok = ok and code == 200 and "?k=" not in url
            bad += not ok
            print(f"{'🟢' if ok else '🔴'} {key:9} {code} {ctype} {size} {url}")
        except Exception as e:  # noqa: BLE001 — any failure is a failed link
            bad += 1
            print(f"🔴 {key:9} {type(e).__name__}: {e} {url}")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
