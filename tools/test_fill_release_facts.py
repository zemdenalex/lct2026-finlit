#!/usr/bin/env python3
"""Tests for tools/fill_release_facts.py: a throwaway git repo + gate report + staged APK per case.

    python -m unittest tools/test_fill_release_facts.py      (or: python tools/test_fill_release_facts.py)

FILL_SCRIPT=<path> runs the same cases against another copy of the script (used for the mutation run:
a copy whose substitution is a no-op must turn test_fills_every_marker red).
"""

from __future__ import annotations

import hashlib
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
SCRIPT = Path(os.environ.get("FILL_SCRIPT", HERE / "fill_release_facts.py"))
REPO = HERE.parent

DOC = """# Сборка

Тестов: ⟦ЗАМЕР:tests⟧ на ⟦ЗАМЕР:commit⟧ (Flutter ⟦ЗАМЕР:flutter⟧, ⟦ЗАМЕР:date⟧).
Версия ⟦ЗАМЕР:version⟧, сборка ⟦ЗАМЕР:build⟧, полный хеш ⟦ЗАМЕР:commit_full⟧.
APK ⟦ЗАМЕР:apk_universal_size⟧ (⟦ЗАМЕР:apk_universal_bytes⟧ байт), SHA-256 ⟦ЗАМЕР:apk_sha256⟧.
"""
APK_BYTES = b"PK\x03\x04" + b"x" * 1_234_563  # 1 234 567 bytes


def run(*args: str, cwd: Path | None = None) -> subprocess.CompletedProcess:
    return subprocess.run(list(args), cwd=cwd, capture_output=True, text=True, encoding="utf-8")


class FillReleaseFacts(unittest.TestCase):
    def setUp(self) -> None:
        self.tmp = Path(tempfile.mkdtemp(prefix="fill-facts-"))
        self.root = self.tmp / "repo"
        (self.root / "app/finlit").mkdir(parents=True)
        (self.root / "content").mkdir()
        (self.root / "docs").mkdir()
        (self.root / "app/finlit/pubspec.yaml").write_text("name: finlit\nversion: 0.2.0+3\n", encoding="utf-8")
        (self.root / "content/economy.json").write_text("{}\n", encoding="utf-8")
        self.doc = self.root / "docs/doc.md"
        self.doc.write_text(DOC, encoding="utf-8")
        for cmd in (["init", "-q"], ["config", "user.email", "t@t"], ["config", "user.name", "t"],
                    ["add", "-A"], ["commit", "-qm", "build"]):
            r = run("git", "-C", str(self.root), *cmd)
            self.assertEqual(r.returncode, 0, r.stderr)
        self.sha = run("git", "-C", str(self.root), "rev-parse", "HEAD").stdout.strip()
        self.gate_dir = self.tmp / "gate"
        self.gate_dir.mkdir()
        self.write_gate()
        self.files = self.tmp / "stage/eksperty/files"
        self.files.mkdir(parents=True)
        self.apk = self.files / "finni.apk"
        self.apk.write_bytes(APK_BYTES)
        self.apk_sha = hashlib.sha256(APK_BYTES).hexdigest()
        (self.files / "finni.apk.sha256").write_text(f"{self.apk_sha}  finni.apk\n", encoding="utf-8")
        (self.files / "finni.apk.build").write_text(self.sha[:7] + "\n", encoding="utf-8")

    def tearDown(self) -> None:
        shutil.rmtree(self.tmp, ignore_errors=True)

    def write_gate(self, **over: str) -> None:
        log = self.gate_dir / "release-gate.log"
        log.write_text("== commit\n00:45 +2450: All tests passed!\n", encoding="utf-8")
        gate = {
            "gate": "local", "commit": self.sha, "tree": "clean",
            "flutter": "Flutter 3.41.7 • channel stable • https://github.com/flutter/flutter.git",
            "analyze_cmd": "flutter analyze", "analyze_exit": "0", "test_cmd": "flutter test",
            "test_exit": "0", "tests_passed": "2450", "tests_failed": "0",
            "started": "2026-10-19T21:00:00+0300", "finished": "2026-10-19T21:20:00+0300",
            "log": "release-gate.log", "log_sha256": hashlib.sha256(log.read_bytes()).hexdigest(),
        }
        gate.update(over)
        (self.gate_dir / "release-gate.txt").write_text(
            "".join(f"{k}={v}\n" for k, v in gate.items()), encoding="utf-8")

    def fill(self, *extra: str, sums: Path | None = None) -> subprocess.CompletedProcess:
        return run(sys.executable, str(SCRIPT), "--root", str(self.root),
                   "--gate", str(self.gate_dir / "release-gate.txt"),
                   "--sums", str(sums or self.files / "finni.apk.sha256"), *extra, str(self.doc))

    def assert_refused(self, r: subprocess.CompletedProcess, why: str) -> None:
        self.assertNotEqual(r.returncode, 0, r.stdout)
        self.assertIn(why, r.stderr)
        self.assertEqual(self.doc.read_text(encoding="utf-8"), DOC, "doc changed although the fill failed")

    # ── the main contract ──────────────────────────────────────────────

    def test_fills_every_marker(self) -> None:
        r = self.fill()
        self.assertEqual(r.returncode, 0, r.stderr)
        text = self.doc.read_text(encoding="utf-8")
        self.assertNotIn("⟦ЗАМЕР:", text)
        for want in (f"Тестов: 2450 на {self.sha[:7]} (Flutter 3.41.7, 19.10.2026)",
                     f"Версия 0.2.0, сборка 3, полный хеш {self.sha}",
                     f"APK 1,2 МБ (1 234 567 байт), SHA-256 {self.apk_sha}"):
            self.assertIn(want, text)

    def test_check_is_red_until_filled(self) -> None:
        r = run(sys.executable, str(SCRIPT), "--root", str(self.root), "--check", str(self.doc))
        self.assertEqual(r.returncode, 1)
        self.assertIn("markers left: 10", r.stdout)
        self.assertEqual(self.fill().returncode, 0)
        r = run(sys.executable, str(SCRIPT), "--root", str(self.root), "--check", str(self.doc))
        self.assertEqual(r.returncode, 0, r.stdout)

    def test_release_sh_layout(self) -> None:
        out = self.tmp / "release"
        out.mkdir()
        name = f"finni-{self.sha[:7]}-universal.apk"
        (out / name).write_bytes(APK_BYTES)
        (out / f"finni-{self.sha[:7]}.aab").write_bytes(b"aab")
        aab_sha = hashlib.sha256(b"aab").hexdigest()
        (out / "SHA256SUMS").write_text(f"{self.apk_sha}  {name}\n{aab_sha}  finni-{self.sha[:7]}.aab\n",
                                        encoding="utf-8")
        r = self.fill(sums=out / "SHA256SUMS")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn(self.apk_sha, self.doc.read_text(encoding="utf-8"))

    # ── refusals: nothing is written ───────────────────────────────────

    def test_missing_gate(self) -> None:
        (self.gate_dir / "release-gate.txt").unlink()
        self.assert_refused(self.fill(), "gate report not found")

    def test_missing_apk(self) -> None:
        self.apk.unlink()
        self.assert_refused(self.fill(), "not found next to it")

    def test_missing_doc(self) -> None:
        r = run(sys.executable, str(SCRIPT), "--root", str(self.root), "--check", str(self.root / "nope.md"))
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("file not found", r.stderr)

    def test_red_gate(self) -> None:
        self.write_gate(test_exit="1", tests_failed="3")
        self.assert_refused(self.fill(), "gate is red")

    def test_partial_gate(self) -> None:
        self.write_gate(test_cmd="flutter test test/domain")
        self.assert_refused(self.fill(), "partial run")

    def test_log_changed_after_gate(self) -> None:
        (self.gate_dir / "release-gate.log").write_text("edited\n", encoding="utf-8")
        self.assert_refused(self.fill(), "log changed after the run")

    def test_hash_mismatch(self) -> None:
        self.apk.write_bytes(APK_BYTES + b"!")
        self.assert_refused(self.fill(), "differs from")

    def test_apk_from_another_commit(self) -> None:
        (self.files / "finni.apk.build").write_text("abcdef0\n", encoding="utf-8")
        self.assert_refused(self.fill(), "is built from abcdef0")

    def test_code_changed_after_build(self) -> None:
        (self.root / "content/economy.json").write_text('{"x": 1}\n', encoding="utf-8")
        run("git", "-C", str(self.root), "commit", "-qam", "change code")
        self.assert_refused(self.fill(), "code changed after the build commit")

    def test_docs_only_commit_after_build_is_fine(self) -> None:
        (self.root / "docs/other.md").write_text("x\n", encoding="utf-8")
        run("git", "-C", str(self.root), "add", "-A")
        run("git", "-C", str(self.root), "commit", "-qm", "docs")
        self.assertEqual(self.fill().returncode, 0)

    def test_unknown_marker(self) -> None:
        self.doc.write_text(DOC + "⟦ЗАМЕР:apk_size⟧\n", encoding="utf-8")
        r = self.fill()
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("unknown marker", r.stderr)
        self.assertIn("⟦ЗАМЕР:tests⟧", self.doc.read_text(encoding="utf-8"))

    # ── the real repository ────────────────────────────────────────────

    def test_repo_docs_use_only_known_markers(self) -> None:
        """A typo in a marker of the real docs must fail here, not on release day."""
        r = run(sys.executable, str(SCRIPT), "--root", str(REPO), "--check")
        self.assertNotIn("unknown marker", r.stderr)
        self.assertIn(r.returncode, (0, 1), r.stderr)
        listed = re.findall(r"⟦ЗАМЕР:([a-z0-9_]+)⟧", r.stdout)
        self.assertEqual(len(listed), int(re.search(r"markers left: (\d+)", r.stdout).group(1)))


if __name__ == "__main__":
    unittest.main()
