"""Walk the web build like a child would — by button labels, through Flutter's accessibility tree.

    python tools/web_walk.py https://finni.archifex.space/demo/ out/ "=Начать" "Дальше" "Ник" "type:Тима" ...

Each step clicks the first button whose label contains the text ('=' prefix: exact label),
'type:TEXT' types into the focused field, 'wait:N' waits N ms. After every step: a screenshot
out/NN.png and the list of buttons on screen. A step whose button is missing stops the walk —
that is either a changed screen or a button TalkBack cannot press (app/finlit/test/features/world/semantics_tap_test.dart).
Viewport: VP=800x360 (default). Needs `pip install playwright` and Microsoft Edge.

Clicks go to the semantics DOM node (element.click()), not the canvas: Flutter's canvas swallows
pointer events from automation. `msedge --headless --screenshot` misses Flutter images — use this.
"""
import sys, re, os
from playwright.sync_api import sync_playwright
url, out = sys.argv[1], sys.argv[2]; steps = sys.argv[3:]
os.makedirs(out, exist_ok=True)
W, H = (int(x) for x in os.environ.get("VP", "800x360").split("x"))
def buttons(pg):
    r=[]
    for el in pg.query_selector_all("[role=button], [role=slider], [role=textbox], [role=checkbox], [role=radio], [role=tab], input"):
        l=(el.get_attribute("aria-label") or el.inner_text() or "").replace("\n"," ").strip()
        if l and l not in r: r.append(l[:70])
    return r
with sync_playwright() as p:
    b=p.chromium.launch(channel="msedge",headless=True)
    pg=b.new_page(viewport={"width":W,"height":H}, device_scale_factor=1.5)
    logs=[]; pg.on("pageerror", lambda e: logs.append(str(e)))
    pg.goto(url); pg.wait_for_timeout(6000)
    pg.evaluate("document.querySelector('flt-semantics-placeholder')?.click()"); pg.wait_for_timeout(1200)
    for i, s in enumerate(steps):
        if s.startswith("wait:"): pg.wait_for_timeout(int(s[5:])); continue
        if s.startswith("type:"): pg.keyboard.type(s[5:]); pg.wait_for_timeout(600); continue
        exact = s.startswith("="); lab = s[1:] if exact else s
        found=None
        for el in pg.query_selector_all("[role=button], [role=slider], [role=textbox], [role=checkbox], [role=radio], [role=tab], input") + pg.query_selector_all("flt-semantics"):
            l=(el.get_attribute("aria-label") or el.inner_text() or "").strip()
            if (l==lab) if exact else (lab in l):
                found=el; break
        if not found:
            print(f"!! step {i} '{s}' not found; buttons: {buttons(pg)}"); break
        found.evaluate("e=>e.click()"); pg.wait_for_timeout(1500)
        pg.screenshot(path=f"{out}/{i:02d}.png")
        print(f"{i:02d} '{s}' -> {buttons(pg)}")
    for l in logs: print("pageerror:", l)
    b.close()
