"""Record a walkthrough video of the web build — the draft of the backup video (ТЗ §5, up to 3 min).

    python tools/web_video.py https://finni.archifex.space/demo/ out.mp4 "say:Финни переезжает" "=Начать" ...

Steps are the same as tools/web_walk.py: a button label (substring; '=' prefix — exact; '@N' suffix — the
Nth match, for a label repeated under several items; '*N' suffix — click N times quickly), 'type:TEXT',
'wait:N' (ms). Plus 'say:TEXT' — a caption at the bottom of the frame until the next 'say:' ('say:'
alone hides it). Each click is followed by PAUSE ms so a viewer can follow. Needs `pip install
playwright`, Microsoft Edge and ffmpeg on PATH (webm → mp4, H.264).

Clicks go to Flutter's semantics nodes (element.click()): the canvas swallows automation pointer events.
"""
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

from playwright.sync_api import sync_playwright

W, H = (int(x) for x in os.environ.get("VP", "1280x576").split("x"))
PAUSE = int(os.environ.get("PAUSE", "1800"))
# ffmpeg from FFMPEG=..., PATH, or ~/.local/bin (Git Bash sees it there, Windows PATH may not)
FFMPEG = os.environ.get("FFMPEG") or shutil.which("ffmpeg") or next(
    (str(p) for p in (Path.home() / ".local" / "bin").glob("ffmpeg*") if p.suffix in ("", ".exe")), "ffmpeg")
FFPROBE = str(Path(FFMPEG).with_name(Path(FFMPEG).name.replace("ffmpeg", "ffprobe")))

CAPTION_JS = """t => {
  let el = document.getElementById('walk-caption');
  if (!el) {
    el = document.createElement('div'); el.id = 'walk-caption';
    el.style.cssText = 'position:fixed;left:50%;bottom:14px;transform:translateX(-50%);z-index:99999;' +
      'max-width:86%;padding:10px 18px;border-radius:14px;background:rgba(21,24,51,.92);color:#F5F2EA;' +
      'font:600 22px/1.3 system-ui,sans-serif;border:1px solid #454B82;pointer-events:none;text-align:center';
    document.body.appendChild(el);
  }
  el.textContent = t; el.style.display = t ? 'block' : 'none';
}"""


def find(pg, label: str):
    exact = label.startswith("=")
    lab = label[1:] if exact else label
    nth = 1  # 'Дороже@2' — the 2nd match: same label under several items
    if "@" in lab and lab.rsplit("@", 1)[1].isdigit():
        lab, nth = lab.rsplit("@", 1)[0], int(lab.rsplit("@", 1)[1])
    seen = []
    for el in (pg.query_selector_all("[role=button], [role=slider], [role=textbox], [role=checkbox], "
                                     "[role=radio], [role=tab], input") + pg.query_selector_all("flt-semantics")):
        text = (el.get_attribute("aria-label") or el.inner_text() or "").strip()
        if not ((text == lab) if exact else (lab in text)):
            continue
        box = el.bounding_box()  # role and plain queries return the same node twice
        key = (text, tuple(round(v) for v in box.values()) if box else id(el))
        if key not in seen:
            seen.append(key)
            if len(seen) == nth:
                return el
    return None


def main() -> None:
    url, out, steps = sys.argv[1], Path(sys.argv[2]), sys.argv[3:]
    tmp = Path(tempfile.mkdtemp())
    with sync_playwright() as p:
        b = p.chromium.launch(channel="msedge", headless=True)
        ctx = b.new_context(viewport={"width": W, "height": H}, record_video_dir=str(tmp),
                            record_video_size={"width": W, "height": H})
        pg = ctx.new_page()
        pg.goto(url)
        pg.wait_for_timeout(6000)
        pg.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
        pg.wait_for_timeout(800)
        for i, s in enumerate(steps):
            if s.startswith("say:"):
                pg.evaluate(CAPTION_JS, s[4:])
                pg.wait_for_timeout(600)
            elif s.startswith("wait:"):
                pg.wait_for_timeout(int(s[5:]))
            elif s.startswith("type:"):
                pg.keyboard.type(s[5:], delay=120)
                pg.wait_for_timeout(600)
            else:
                times = 1  # '+ button*10' — ten quick clicks (a stepper that adds 10 per tap)
                if "*" in s and s.rsplit("*", 1)[1].isdigit():
                    s, times = s.rsplit("*", 1)[0], int(s.rsplit("*", 1)[1])
                el = find(pg, s)
                if el is None:
                    print(f"!! step {i} '{s}' not found — video stops here")
                    break
                for _ in range(times - 1):
                    el.evaluate("e => e.click()")
                    pg.wait_for_timeout(250)
                    el = find(pg, s) or el
                el.evaluate("e => e.click()")
                pg.wait_for_timeout(PAUSE)
        pg.wait_for_timeout(1200)
        video = pg.video.path()
        ctx.close()
        b.close()
    out.parent.mkdir(parents=True, exist_ok=True)
    subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-i", video, "-c:v", "libx264", "-pix_fmt", "yuv420p",
                    "-crf", "23", "-movflags", "+faststart", str(out)], check=True)
    shutil.rmtree(tmp, ignore_errors=True)
    dur = ""
    if Path(FFPROBE).exists() or shutil.which("ffprobe"):  # optional: only for the printed duration
        dur = subprocess.run([FFPROBE, "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0",
                              str(out)], capture_output=True, text=True).stdout.strip()
    print(f"{out} · {float(dur):.0f} s · " if dur else f"{out} · ", f"{out.stat().st_size / 1e6:.1f} MB")


if __name__ == "__main__":
    main()
