#!/usr/bin/env python3
"""PDF of the submission docs: build/docs/soprovoditelnaya.md -> HTML (pandoc) -> PDF (Edge/Chrome headless).

No LibreOffice: on 29.09 it replaced the template fonts. The markdown is the one tool/build_docs.py
assembles, so DOCX and PDF come from the same text.

    python3 tool/build_docs.py --keep-md          # DOCX + build/docs/soprovoditelnaya.md (refuses ⟦ЗАМЕР:…⟧ markers)
    python3 tool/build_docs_pdf.py [OUT.pdf]      # default docs/Питомец-Финни-сопроводительная-документация.pdf

Needs pandoc in PATH and Microsoft Edge (or Chrome: FINNI_BROWSER=<path to chrome.exe>).
"""

from __future__ import annotations

import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
MD = ROOT / "build" / "docs" / "soprovoditelnaya.md"
OUT = ROOT / "docs" / "Питомец-Финни-сопроводительная-документация.pdf"
BROWSERS = (
    os.environ.get("FINNI_BROWSER", ""),
    r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe",
    r"C:\Program Files\Microsoft\Edge\Application\msedge.exe",
    "microsoft-edge", "google-chrome", "chromium",
)
CSS = """
@page { size: A4; margin: 18mm 16mm 18mm 16mm; }
body { font-family: 'Segoe UI', Arial, sans-serif; font-size: 10.5pt; line-height: 1.4; color: #111; max-width: none; margin: 0; padding: 0; }
h1 { font-size: 18pt; margin: 18pt 0 8pt; page-break-before: always; }
h1:first-of-type { page-break-before: avoid; }
h2 { font-size: 14pt; margin: 14pt 0 6pt; }
h3 { font-size: 12pt; margin: 10pt 0 4pt; }
h1, h2, h3 { page-break-after: avoid; }
table { border-collapse: collapse; width: 100%; margin: 6pt 0; font-size: 9pt; page-break-inside: auto; }
tr { page-break-inside: avoid; }
th, td { border: 1px solid #999; padding: 3pt 4pt; vertical-align: top; text-align: left; }
th { background: #eee; }
code { font-family: Consolas, monospace; font-size: 9pt; overflow-wrap: anywhere; }
pre { background: #f5f5f5; padding: 6pt; font-size: 8.5pt; white-space: pre-wrap; overflow-wrap: anywhere; }
img { max-width: 100%; max-height: 120mm; }
header#title-block-header { display: none; }
"""


def browser() -> str:
    for b in BROWSERS:
        if b and (Path(b).is_file() or shutil.which(b)):
            return b
    sys.exit("no Edge/Chrome found: set FINNI_BROWSER")


def main() -> int:
    out = Path(sys.argv[1]).resolve() if len(sys.argv) > 1 else OUT
    if not MD.is_file():
        sys.exit(f"{MD} not found: run python3 tool/build_docs.py --keep-md first")
    text = MD.read_text(encoding="utf-8")
    if "⟦ЗАМЕР:" in text:
        sys.exit("markdown still has ⟦ЗАМЕР:…⟧ markers: run tools/fill_release_facts.py, then build_docs.py")
    if "⟦" in text:
        sys.exit("markdown still has a ⟦…⟧ marker (e.g. ⟦РЕШЕНИЕ:…⟧): resolve it by hand, then build_docs.py")
    if not shutil.which("pandoc"):
        sys.exit("pandoc not in PATH")
    with tempfile.TemporaryDirectory() as td:
        tmp = Path(td)
        css = tmp / "print.css"
        css.write_text(CSS, encoding="utf-8")
        html = tmp / "doc.html"
        subprocess.run(["pandoc", str(MD), "-o", str(html), "--from=markdown", "--to=html5",
                        "--standalone", "--embed-resources", f"--css={css}",
                        "--metadata", "title=Питомец Финни — сопроводительная документация",
                        "--resource-path=" + str(ROOT)], check=True, cwd=ROOT)
        out.parent.mkdir(parents=True, exist_ok=True)
        subprocess.run([browser(), "--headless=new", "--disable-gpu", "--no-pdf-header-footer",
                        "--generate-pdf-document-outline", f"--user-data-dir={tmp / 'browser'}",
                        f"--print-to-pdf={out}", html.as_uri()], check=True, timeout=180)
    if not out.is_file() or out.stat().st_size == 0:
        sys.exit(f"PDF was not written: {out}")
    print(f"PDF: {out} ({out.stat().st_size} bytes)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
