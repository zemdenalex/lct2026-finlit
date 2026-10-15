#!/usr/bin/env python3
"""Private visit statistics for finni.archifex.space — one static HTML page for the team.

Reads the nginx logs of the site (`access.log*` and `files.log*`, gzip rotations too) from a local folder,
or pulls them read-only over ssh first, and writes one self-contained HTML page: unique visitors per day and
section, file downloads (APK / DOCX / PDF) split into completed and interrupted, top referrers. It can also
append a snapshot of the GitHub traffic API (views and clones of the public repo), which GitHub keeps for only
14 days — run it daily and the history accumulates in the data folder.

    python tools/stats/finni_stats.py --pull --data <dir> --out <dir>/stats.html
    python tools/stats/finni_stats.py --data <dir> --out stats.html --github zemdenalex/finni-lct2026

Privacy (152-FZ: the visitors may be minors): the page never shows an IP address or a user agent. A visitor is
counted as a salted hash of IP + user agent per day; the salt is random per run and never written anywhere, so
the page cannot be joined back to the log. The raw logs stay in --data, outside the repository.

Only the standard library. Read-only on the server: `tar` of /var/log/finni, nothing else.
"""

from __future__ import annotations

import argparse
import gzip
import hashlib
import html
import io
import json
import re
import secrets
import subprocess
import sys
import tarfile
from collections import Counter, defaultdict
from dataclasses import dataclass
from datetime import datetime, timezone
from pathlib import Path

LOG_DIR = "/var/log/finni"
HOST = "root@archifex.space"

# `IP [ts] "METHOD path[ HTTP/x]" status bytes "referer" "ua" rt=…`
ACCESS = re.compile(r'^(\S+) \[([^\]]+)\] "(\S+) (\S+)(?: [^"]*)?" (\d{3}) (\d+) "([^"]*)" "([^"]*)"')
# `IP [ts] "GET path" status sent=N len=N range="…" done=OK|… rt=… "ua" "referer"`
FILES = re.compile(r'^(\S+) \[([^\]]+)\] "(\S+) (\S+)" (\d{3}) sent=(\d+) len=(\d+) range="([^"]*)" done=(\S*) '
                   r'rt=\S+ "([^"]*)" "([^"]*)"')
RANGE = re.compile(r"bytes=(\d*)-(\d*)")
BOT = re.compile(r"bot|crawl|spider|slurp|curl|wget|python|aiohttp|go-http|httpx|java/|okhttp|headless|scan|"
                 r"preview|facebookexternalhit|telegrambot|whatsapp|discord|monitor|check|feed|^$", re.I)
SECTIONS = (("/demo/", "Демо"), ("/eksperty/", "Для экспертов"), ("/", "Главная"))
KINDS = {".apk": "APK", ".docx": "DOCX", ".pdf": "PDF"}


@dataclass
class Hit:
    day: str
    path: str
    status: int
    referer: str
    who: str  # salted hash, never the IP


def read_logs(folder: Path, prefix: str) -> list[str]:
    lines: list[str] = []
    for f in sorted(folder.glob(prefix + "*")):
        raw = f.read_bytes()
        if f.suffix == ".gz":
            raw = gzip.decompress(raw)
        lines += raw.decode("utf-8", "replace").splitlines()
    return lines


def pull(folder: Path) -> None:
    """Copy /var/log/finni read-only into `folder` (one tar over ssh)."""
    folder.mkdir(parents=True, exist_ok=True)
    data = subprocess.run(["ssh", "-o", "BatchMode=yes", HOST, f"cd {LOG_DIR} && tar cf - access.log* files.log*"],
                          check=True, capture_output=True).stdout
    with tarfile.open(fileobj=io.BytesIO(data)) as tar:
        for m in tar.getmembers():
            if m.isfile() and "/" not in m.name and ".." not in m.name:
                (folder / m.name).write_bytes(tar.extractfile(m).read())


def day_of(ts: str) -> str:
    return datetime.fromisoformat(ts).astimezone(timezone.utc).strftime("%Y-%m-%d")


def section_of(path: str) -> str:
    for prefix, name in SECTIONS:
        if path.startswith(prefix):
            return name
    return "Главная"


def is_page(path: str) -> bool:
    p = path.split("?", 1)[0]
    return p.endswith("/") or p.endswith(".html")


def kind_of(path: str) -> str | None:
    p = path.split("?", 1)[0]
    return next((k for ext, k in KINDS.items() if p.endswith(ext)), None)


def downloads(lines: list[str], salt: bytes, exclude: set[str]):
    """Per (visitor, file): did the bytes they received cover the whole file?

    A phone often downloads in pieces (`Range: bytes=N-` after a dropped connection), so one request is not one
    download. The bytes each visitor received are merged as intervals; the download is complete when they cover
    [0, size). Size = the largest `len` of a full (200) response, or start + len of a ranged one.
    """
    parts: dict[tuple[str, str], list[tuple[int, int]]] = defaultdict(list)
    first: dict[tuple[str, str], str] = {}
    size: dict[str, int] = {}
    for line in lines:
        m = FILES.match(line)
        if not m:
            continue
        ip, ts, _, path, status, sent, ln, rng, _done, ua, _ref = m.groups()
        status, sent, ln = int(status), int(sent), int(ln)
        kind = kind_of(path)
        if ip in exclude or kind is None or BOT.search(ua) or status not in (200, 206):
            continue
        start = 0
        r = RANGE.match(rng)
        if status == 206 and r and r.group(1):
            start = int(r.group(1))
        size[path] = max(size.get(path, 0), ln if status == 200 else start + ln)
        key = (hashlib.sha256(salt + f"{ip} {ua}".encode()).hexdigest()[:16], path)
        parts[key].append((start, start + sent))
        first.setdefault(key, day_of(ts))
    result = []
    for (who, path), iv in parts.items():
        iv.sort()
        covered, end = 0, 0
        for a, b in iv:
            if b <= end:
                continue
            covered += b - max(a, end)
            end = b
        full = size.get(path, 0)
        result.append({"day": first[(who, path)], "kind": kind_of(path), "file": path.rsplit("/", 1)[-1],
                       "done": full > 0 and covered >= full, "share": covered / full if full else 0})
    return result


def visits(lines: list[str], salt: bytes, exclude: set[str]) -> list[Hit]:
    hits = []
    for line in lines:
        m = ACCESS.match(line)
        if not m:
            continue
        ip, ts, method, path, status, _bytes, ref, ua = m.groups()
        if ip in exclude or method != "GET" or BOT.search(ua) or not is_page(path) or int(status) != 200:
            continue
        who = hashlib.sha256(salt + f"{ip} {ua}".encode()).hexdigest()[:16]
        hits.append(Hit(day_of(ts), path, int(status), ref, who))
    return hits


def ref_host(ref: str) -> str:
    m = re.match(r"https?://([^/]+)", ref)
    return m.group(1) if m else "(прямой заход)"


def github_snapshot(repo: str, data: Path) -> dict:
    """Append today's GitHub traffic to data/github-traffic.json, merged by day (GitHub keeps 14 days)."""
    store = data / "github-traffic.json"
    hist = json.loads(store.read_text(encoding="utf-8")) if store.exists() else {"views": {}, "clones": {}}
    for kind in ("views", "clones"):
        out = subprocess.run(["gh", "api", f"repos/{repo}/traffic/{kind}"], check=True, capture_output=True,
                             text=True, encoding="utf-8").stdout
        for row in json.loads(out).get(kind, []):
            hist[kind][row["timestamp"][:10]] = {"count": row["count"], "uniques": row["uniques"]}
    store.write_text(json.dumps(hist, ensure_ascii=False, indent=1, sort_keys=True), encoding="utf-8")
    return hist


def page(hits: list[Hit], dls: list[dict], gh: dict | None, generated: str) -> str:
    days = sorted({h.day for h in hits} | {d["day"] for d in dls})
    by_day = defaultdict(lambda: defaultdict(set))
    for h in hits:
        by_day[h.day][section_of(h.path)].add(h.who)
        by_day[h.day]["Всего"].add(h.who)
    dl_day = defaultdict(Counter)
    for d in dls:
        dl_day[d["day"]][(d["kind"], d["done"])] += 1
    total_who = {h.who for h in hits}
    files = Counter((d["kind"], d["done"]) for d in dls)
    refs = Counter(ref_host(h.referer) for h in hits if "archifex.space" not in h.referer)

    def td(x) -> str:
        return f"<td>{html.escape(str(x))}</td>"

    rows = []
    for day in reversed(days):
        s = by_day[day]
        c = dl_day[day]
        rows.append("<tr>" + td(day) + td(len(s["Всего"])) + td(len(s["Демо"])) + td(len(s["Для экспертов"]))
                    + td(len(s["Главная"]))
                    + "".join(td(f"{c[(k, True)]} / {c[(k, False)]}") for k in ("APK", "DOCX", "PDF")) + "</tr>")
    gh_rows = ""
    if gh:
        for day in sorted(set(gh["views"]) | set(gh["clones"]), reverse=True):
            v, c = gh["views"].get(day, {}), gh["clones"].get(day, {})
            gh_rows += ("<tr>" + td(day) + td(v.get("count", "—")) + td(v.get("uniques", "—"))
                        + td(c.get("count", "—")) + td(c.get("uniques", "—")) + "</tr>")
    tiles = "".join(
        f'<div class="tile"><b>{n}</b><span>{html.escape(label)}</span></div>'
        for n, label in ((len(total_who), "посетителей за всё время"),
                         (files[("APK", True)], "APK скачано целиком"),
                         (files[("APK", False)], "APK — скачивание прервано"),
                         (files[("PDF", True)] + files[("DOCX", True)], "PDF и DOCX скачано")))
    ref_rows = "".join("<tr>" + td(h) + td(n) + "</tr>" for h, n in refs.most_common(12))
    gh_block = (f"<h2>Публичный репозиторий на GitHub</h2><p class=note>GitHub хранит только 14 дней — история "
                f"копится снимками этого скрипта.</p><div class=wrap><table><tr><th>День</th><th>Просмотры</th>"
                f"<th>Уникальные</th><th>Клоны</th><th>Уникальные</th></tr>{gh_rows}</table></div>") if gh else ""
    return f"""<!doctype html>
<html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="robots" content="noindex,nofollow"><title>Финни: посещения</title>
<style>
:root{{--bg:#f4f6fb;--card:#fff;--text:#1d2433;--muted:#5d6577;--line:#dde2ee;--accent:#4b3fd1}}
@media (prefers-color-scheme:dark){{:root{{--bg:#12141b;--card:#1b1f2a;--text:#e6e9f2;--muted:#9aa3b8;--line:#2c3242;--accent:#a99cff}}}}
html,body{{overflow-x:hidden}} body{{margin:0;background:var(--bg);color:var(--text);font:15px/1.45 system-ui,sans-serif}}
main{{max-width:980px;margin:0 auto;padding:24px 16px}}
h1{{font-size:24px;margin:0 0 4px}} h2{{font-size:18px;margin:28px 0 8px}}
.note{{color:var(--muted);margin:0 0 12px}}
.tiles{{display:grid;grid-template-columns:repeat(auto-fit,minmax(170px,1fr));gap:10px}}
.tile{{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:12px}}
.tile b{{display:block;font-size:26px;color:var(--accent)}} .tile span{{color:var(--muted)}}
.wrap{{overflow-x:auto}} table{{border-collapse:collapse;width:100%;background:var(--card);border-radius:10px}}
th,td{{padding:6px 10px;border-bottom:1px solid var(--line);text-align:left;white-space:nowrap}}
th{{color:var(--muted);font-weight:600}}
</style></head><body><main>
<h1>Финни: кто смотрел сайт</h1>
<p class=note>Собрано {html.escape(generated)} из журналов nginx. Боты, проверки curl и адреса команды не считаются.
Посетитель — устройство за день (без IP: хэш с одноразовой солью). Скачивания: целиком / прервано — по байтам,
которые устройство получило за все попытки.</p>
<div class=tiles>{tiles}</div>
<h2>По дням</h2><div class=wrap><table><tr><th>День (UTC)</th><th>Посетители</th><th>Демо</th><th>Для экспертов</th>
<th>Главная</th><th>APK</th><th>DOCX</th><th>PDF</th></tr>{"".join(rows)}</table></div>
<h2>Откуда пришли</h2><div class=wrap><table><tr><th>Сайт</th><th>Заходов</th></tr>{ref_rows}</table></div>
{gh_block}
</main></body></html>
"""


def main() -> int:
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(encoding="utf-8")
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", type=Path, required=True, help="папка с журналами (вне репозитория)")
    ap.add_argument("--out", type=Path, required=True, help="куда записать HTML")
    ap.add_argument("--pull", action="store_true", help="сначала скопировать журналы с сервера (только чтение)")
    ap.add_argument("--github", metavar="OWNER/REPO", help="добавить снимок трафика GitHub")
    ap.add_argument("--exclude-ips", type=Path, help="файл с IP команды, по одному в строке (не в репозитории)")
    args = ap.parse_args()
    if args.pull:
        pull(args.data)
    exclude = set()
    if args.exclude_ips and args.exclude_ips.exists():
        exclude = {l.strip() for l in args.exclude_ips.read_text(encoding="utf-8").splitlines() if l.strip()}
    salt = secrets.token_bytes(16)
    hits = visits(read_logs(args.data, "access.log"), salt, exclude)
    dls = downloads(read_logs(args.data, "files.log"), salt, exclude)
    gh = github_snapshot(args.github, args.data) if args.github else None
    generated = datetime.now(timezone.utc).strftime("%Y-%m-%d %H:%M UTC")
    args.out.write_text(page(hits, dls, gh, generated), encoding="utf-8")
    done = sum(1 for d in dls if d["kind"] == "APK" and d["done"])
    print(f"страница: {args.out} · посетителей {len({h.who for h in hits})} · APK целиком {done}, "
          f"прервано {sum(1 for d in dls if d['kind'] == 'APK' and not d['done'])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
