#!/usr/bin/env python3
"""Fill release measurements into the submission docs from the release build's own reports.

Numbers that only exist after the release build (test count, APK size and sha256, commit, version,
build number, date) are never typed by hand. The docs carry markers instead, e.g. ⟦ЗАМЕР:tests⟧, and
this script replaces them with values read from:

  * release-gate.txt  -- written by tools/release_gate.sh (full `flutter analyze` + `flutter test`
                         on a clean tree at the release commit), with release-gate.log next to it;
  * a sha256sum file  -- SHA256SUMS from app/finlit/tool/release.sh, or the staged
                         stage/<sha>/eksperty/files/finni.apk.sha256 from tools/stage_release.sh.
                         The APK it names must lie next to it: its sha256 is recomputed and its size
                         is read from the file itself.

Markers (closed set; any other name is an error, so a typo cannot ship):

  commit               7 hex of the build commit (= finni.apk.build, the «Сборка …» line in Settings)
  commit_full          40 hex of the build commit
  version              versionName: `version:` in app/finlit/pubspec.yaml at the build commit, before «+»
  build                build number = Android versionCode: the part after «+»
  tests                tests passed in the full `flutter test` of the gate
  flutter              Flutter version the gate ran on (e.g. 3.41.7)
  date                 gate finish date, DD.MM.YYYY
  apk_universal_size   size of the universal APK, «102,8 МБ» (МБ = 10^6 bytes, as in docs/sdacha/02)
  apk_universal_bytes  size in bytes, «102 792 859»
  apk_sha256           sha256 of the universal APK, 64 hex

Order (the docs change after the gate, so they are a later commit Y on top of the build commit X):
  tools/release_gate.sh at X -> tools/stage_release.sh at X -> this script -> tool/build_docs.py -> commit Y.
The script checks that X is an ancestor of HEAD and that app/ and content/ are identical in X and HEAD,
so the facts describe the code that is in the repository.

Usage:
  python tools/fill_release_facts.py --gate GATE_DIR/release-gate.txt --sums PATH [--dry-run] [FILE ...]
  python tools/fill_release_facts.py --check [FILE ...]     # exit 1 while any marker is left

FILE defaults to README.md, docs/sdacha/*.md, docs/instrukciya-proverki.md, docs/karta-rustore.md.
Nothing is written unless every check passes; exit 1 on any failure (missing file, red or partial
gate, hash mismatch, APK not tied to the commit, unknown marker, marker left after filling).
"""

from __future__ import annotations

import argparse
import hashlib
import re
import subprocess
import sys
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MARKER = re.compile(r"⟦ЗАМЕР:([A-Za-z0-9_]*)⟧")
KEYS = (
    "commit", "commit_full", "version", "build", "tests", "flutter", "date",
    "apk_universal_size", "apk_universal_bytes", "apk_sha256",
)
DEFAULT_FILES = ("README.md", "docs/sdacha/*.md", "docs/instrukciya-proverki.md", "docs/karta-rustore.md")
CODE_PATHS = ("app", "content")


class Fail(Exception):
    pass


def default_files(root: Path) -> list[Path]:
    out: list[Path] = []
    for pattern in DEFAULT_FILES:
        hits = sorted(root.glob(pattern))
        if not hits:
            raise Fail(f"no file matches {pattern} under {root}")
        out += hits
    return out


def scan(files: list[Path]) -> list[tuple[Path, int, str]]:
    found = []
    for f in files:
        if not f.is_file():
            raise Fail(f"file not found: {f}")
        for n, line in enumerate(f.read_text(encoding="utf-8").split("\n"), 1):
            for m in MARKER.finditer(line):
                found.append((f, n, m.group(1)))
    return found


def git(root: Path, *args: str) -> subprocess.CompletedProcess:
    return subprocess.run(["git", "-C", str(root), *args], capture_output=True, text=True,
                          encoding="utf-8")


def read_gate(path: Path) -> dict[str, str]:
    if not path.is_file():
        raise Fail(f"gate report not found: {path}")
    gate = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            gate[k.strip()] = v.strip()
    need = ("commit", "tree", "flutter", "analyze_exit", "test_cmd", "test_exit", "tests_passed",
            "tests_failed", "finished", "log", "log_sha256")
    missing = [k for k in need if k not in gate]
    if missing:
        raise Fail(f"{path}: no {', '.join(missing)}")
    if not re.fullmatch(r"[0-9a-f]{40}", gate["commit"]):
        raise Fail(f"{path}: commit is not 40 hex: {gate['commit']!r}")
    if gate["analyze_exit"] != "0" or gate["test_exit"] != "0":
        raise Fail(f"{path}: gate is red (analyze_exit={gate['analyze_exit']}, test_exit={gate['test_exit']})")
    if gate["tests_failed"] != "0" or not gate["tests_passed"].isdigit() or int(gate["tests_passed"]) <= 0:
        raise Fail(f"{path}: tests_passed={gate['tests_passed']}, tests_failed={gate['tests_failed']}")
    if gate["tree"] != "clean":
        raise Fail(f"{path}: tree={gate['tree']} (the gate must run on a clean tree)")
    if gate["test_cmd"] != "flutter test":
        raise Fail(f"{path}: partial run ({gate['test_cmd']!r}); the docs need the full `flutter test`")
    log = path.parent / gate["log"]
    if not log.is_file():
        raise Fail(f"gate log not found: {log}")
    if hashlib.sha256(log.read_bytes()).hexdigest() != gate["log_sha256"]:
        raise Fail(f"{log}: sha256 differs from log_sha256 in {path} (log changed after the run)")
    return gate


def read_sums(path: Path) -> dict[str, str]:
    if not path.is_file():
        raise Fail(f"sha256 file not found: {path}")
    sums = {}
    for line in path.read_text(encoding="utf-8").splitlines():
        if not line.strip():
            continue
        m = re.fullmatch(r"([0-9a-fA-F]{64}) [ *](.+)", line.strip("\r"))
        if not m:
            raise Fail(f"{path}: not a sha256sum line: {line!r}")
        sums[m.group(2)] = m.group(1).lower()
    return sums


def universal_apk(sums: dict[str, str], sums_path: Path, gate_commit: str) -> tuple[Path, str]:
    names = [n for n in sums if n == "finni.apk" or n.endswith("-universal.apk")]
    if len(names) != 1:
        raise Fail(f"{sums_path}: expected exactly one universal APK (finni.apk or *-universal.apk), got {names}")
    name = names[0]
    apk = sums_path.parent / name
    if not apk.is_file():
        raise Fail(f"APK named in {sums_path} not found next to it: {apk}")
    got = hashlib.sha256(apk.read_bytes()).hexdigest()
    if got != sums[name]:
        raise Fail(f"{apk}: sha256 {got} differs from {sums_path} ({sums[name]})")
    # Tie the APK to the gated commit: the 7 hex in its name (release.sh) or finni.apk.build (stage).
    m = re.fullmatch(r"finni-([0-9a-f]{7})-universal\.apk", name)
    if m:
        tied = m.group(1)
    else:
        build_file = apk.parent / "finni.apk.build"
        if not build_file.is_file():
            raise Fail(f"cannot tie {apk} to a commit: no finni.apk.build next to it")
        tied = build_file.read_text(encoding="utf-8").strip()
    if tied != gate_commit[:7]:
        raise Fail(f"{apk} is built from {tied}, the gate ran on {gate_commit[:7]}")
    return apk, got


def code_facts(root: Path, commit: str) -> tuple[str, str]:
    if git(root, "cat-file", "-e", f"{commit}^{{commit}}").returncode != 0:
        raise Fail(f"commit {commit} is not in the repository at {root}")
    if git(root, "merge-base", "--is-ancestor", commit, "HEAD").returncode != 0:
        raise Fail(f"build commit {commit[:7]} is not an ancestor of HEAD")
    diff = git(root, "diff", "--name-only", commit, "HEAD", "--", *CODE_PATHS)
    if diff.returncode != 0:
        raise Fail(f"git diff failed: {diff.stderr.strip()}")
    if diff.stdout.strip():
        first = diff.stdout.strip().splitlines()[0]
        raise Fail(f"code changed after the build commit {commit[:7]} (e.g. {first}): facts would not match")
    pub = git(root, "show", f"{commit}:app/finlit/pubspec.yaml")
    if pub.returncode != 0:
        raise Fail(f"no app/finlit/pubspec.yaml at {commit[:7]}")
    m = re.search(r"^version:\s*([0-9][0-9A-Za-z.\-]*)\+([0-9]+)\s*$", pub.stdout, re.M)
    if not m:
        raise Fail(f"pubspec.yaml at {commit[:7]}: no `version: X+N` line")
    return m.group(1), m.group(2)


def values(root: Path, gate_path: Path, sums_path: Path) -> dict[str, str]:
    gate = read_gate(gate_path)
    commit = gate["commit"]
    apk, sha = universal_apk(read_sums(sums_path), sums_path, commit)
    version, build = code_facts(root, commit)
    flutter = re.search(r"Flutter\s+(\d+\.\d+\.\d+)", gate["flutter"])
    if not flutter:
        raise Fail(f"{gate_path}: no Flutter version in {gate['flutter']!r}")
    try:
        finished = datetime.strptime(gate["finished"], "%Y-%m-%dT%H:%M:%S%z")
    except ValueError:
        raise Fail(f"{gate_path}: finished={gate['finished']!r} is not a timestamp") from None
    size = apk.stat().st_size
    return {
        "commit": commit[:7],
        "commit_full": commit,
        "version": version,
        "build": build,
        "tests": gate["tests_passed"],
        "flutter": flutter.group(1),
        "date": finished.strftime("%d.%m.%Y"),
        "apk_universal_size": f"{size / 1e6:.1f}".replace(".", ",") + " МБ",
        "apk_universal_bytes": f"{size:,}".replace(",", " "),
        "apk_sha256": sha,
    }


def fill(files: list[Path], vals: dict[str, str], dry_run: bool) -> int:
    texts = {f: f.read_text(encoding="utf-8") for f in files}
    new = {f: MARKER.sub(lambda m: vals[m.group(1)], t) for f, t in texts.items()}
    left = [(f, m.group(0)) for f, t in new.items() for m in MARKER.finditer(t)]
    if left:
        raise Fail("markers left after filling: " + ", ".join(f"{f}: {m}" for f, m in left[:5]))
    changed = 0
    for f in files:
        n = len(MARKER.findall(texts[f]))
        if n:
            changed += n
            print(f"{f}: {n} marker(s)")
            if not dry_run:
                with open(f, "w", encoding="utf-8", newline="") as fh:
                    fh.write(new[f])
    return changed


def main(argv: list[str] | None = None) -> int:
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--gate", type=Path, help="release-gate.txt from tools/release_gate.sh")
    p.add_argument("--sums", type=Path, help="SHA256SUMS or finni.apk.sha256 (the APK lies next to it)")
    p.add_argument("--root", type=Path, default=ROOT, help="repository root (default: this repo)")
    p.add_argument("--check", action="store_true", help="only report markers; exit 1 if any is left")
    p.add_argument("--dry-run", action="store_true", help="validate and print, write nothing")
    p.add_argument("files", nargs="*", type=Path)
    a = p.parse_args(argv)
    root = a.root.resolve()
    try:
        files = [f.resolve() for f in a.files] or default_files(root)  # FILE: relative to cwd
        found = scan(files)
        unknown = sorted({k for _, _, k in found if k not in KEYS})
        if unknown:
            raise Fail(f"unknown marker name(s): {unknown}; allowed: {', '.join(KEYS)}")
        if a.check:
            for f, n, k in found:
                print(f"{f}:{n}: ⟦ЗАМЕР:{k}⟧")
            print(f"markers left: {len(found)}")
            return 1 if found else 0
        if not a.gate or not a.sums:
            raise Fail("--gate and --sums are required (or use --check)")
        vals = values(root, a.gate.resolve(), a.sums.resolve())
        for k in KEYS:
            print(f"{k} = {vals[k]}")
        n = fill(files, vals, a.dry_run)
        print(f"{'would fill' if a.dry_run else 'filled'} {n} marker(s) in {len(files)} file(s)")
        return 0
    except Fail as e:
        print(f"FILL FAILED: {e}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
