"""Winning tile per prompt code from the team's votes on vybor.html.

Votes live on the server as /opt/finni-data/uploads/picks/<CODE>--<voter>.txt = "<CODE><tile> <file>".
Rule: most votes wins; a tie is decided by Denis's vote when he voted for one of the tied tiles, else the first.
Tile: а top-left · б top-right · в bottom-left · г bottom-right · 0 whole image; a leading digit = Nth newest file.
Usage: python tools/site/picks_tally.py            → "G1-3  в  (2: denis, alina)  <file>"
"""
import collections
import subprocess

out = subprocess.run(["ssh", "root@archifex.space", "grep -H . /opt/finni-data/uploads/picks/*--*.txt || true"],
                     capture_output=True, text=True, encoding="utf-8").stdout
votes = collections.defaultdict(dict)  # code -> voter -> (tile, file)
for line in out.splitlines():
    path, _, body = line.partition(":")
    code, _, voter = path.rsplit("/", 1)[1][:-4].rpartition("--")
    pick, _, file = body.strip().partition(" ")
    votes[code][voter] = (pick[len(code):], file)
for code in sorted(votes):
    v = votes[code]
    n = collections.Counter(t for t, _ in v.values())
    top = max(n.values())
    best = [t for t in n if n[t] == top]
    win = v["denis"][0] if len(best) > 1 and "denis" in v and v["denis"][0] in best else best[0]
    who = [k for k in v if v[k][0] == win]
    print(f"{code}\t{win}\t({len(who)}: {', '.join(who)})\t{next(f for t, f in v.values() if t == win)}")
if not votes:
    print("голосов нет")
