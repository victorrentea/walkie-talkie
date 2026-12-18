#!/usr/bin/env python3
"""Build three synthetic screens and the clicks made on them, for `ask.py`.

The question (Victor, 2026-12-18): a bare left click while a prompt records
travels as `[📸n👆x,y]` — does an agent find *what* he clicked on?

Each scene is absolutely positioned HTML, so every target's box is known
without asking the page. Rendered by headless Chrome at 1728×1117 CSS px,
device scale 2 — 3456×2234, the geometry of the MacBook display the earlier
pointing evals used. No frame of his screen is involved: this repo is public.

Every scene puts the targets among look-alikes of the same size (tiles, table
cells, file rows), so a click read a row or a column off is a wrong answer,
not a lucky one. The click lands where a hand lands: on the item, off its
centre (`CLICKS` gives the offset inside the box, in CSS px).
"""
import json, pathlib, random, subprocess, sys
from PIL import Image

CHROME = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
CSS_W, CSS_H, DSF = 1728, 1117, 2
HANDOVER = 800
HERE = pathlib.Path(__file__).parent
OUT = HERE / "out"

WORDS = """anchor badge beacon bridge candle canyon cargo cedar cipher comet copper
coral cradle crystal delta dune ember falcon fennel fjord forge galaxy garnet
glacier harbor hazel helix ivory jasper kernel lagoon lantern ledger lumen maple
marble meadow meteor mosaic nectar nimbus oasis orbit osprey pebble pepper prism
quartz quill radar raven ripple saffron sapphire signal sparrow spruce summit
tango thistle timber topaz tundra velvet vertex walnut willow zenith
acorn amber arrow basalt birch blossom canvas cobalt cypress dawn echo fable
flint frost granite grove indigo iris juniper kestrel lotus lynx mango mist""".split()

BASE_CSS = """<style>
 body{margin:0;width:1728px;height:1117px;background:#1e1f22;color:#dfe1e5;
      font-family:-apple-system,Helvetica,Arial,sans-serif;position:relative;overflow:hidden}
 .b{position:absolute;box-sizing:border-box}
</style>"""


def tiles():
    """10×7 settings tiles, a label each — the toolbar/launcher kind of screen."""
    rnd = random.Random(7)
    words = rnd.sample(WORDS, 70)
    items, html = {}, []
    html.append('<div class="b" style="left:0;top:0;width:1728px;height:56px;background:#2b2d30;'
                'font-size:20px;padding:16px 24px">Preferences › Modules</div>')
    for r in range(7):
        for c in range(10):
            w = words[r * 10 + c].capitalize()
            x, y = 60 + c * 162, 90 + r * 140
            html.append(f'<div class="b" style="left:{x}px;top:{y}px;width:150px;height:126px;'
                        f'background:#2b2d30;border:1px solid #3c3f44;border-radius:10px">'
                        f'<div class="b" style="left:51px;top:22px;width:48px;height:48px;'
                        f'border-radius:24px;background:#4a6fa5"></div>'
                        f'<div class="b" style="left:0;top:84px;width:150px;text-align:center;'
                        f'font-size:15px">{w}</div></div>')
            items[w] = (x, y, x + 150, y + 126)
    return html, items


def table():
    """A 26-row table at 14 px — dense rows of look-alike cells."""
    rnd = random.Random(11)
    cities = ["Bucharest", "Cluj", "Iasi", "Brasov", "Sibiu", "Timisoara", "Oradea", "Constanta"]
    plans = ["Free", "Team", "Pro", "Enterprise"]
    status = ["active", "paused", "trial", "overdue"]
    cols = [("Customer", 260), ("City", 170), ("Plan", 140), ("Seats", 90),
            ("Owner", 200), ("Status", 130), ("Renewal", 150)]
    names = rnd.sample(WORDS, 26)
    owners = rnd.sample(WORDS, 26)
    items, html = {}, []
    x0, y0, rh = 80, 120, 34
    html.append('<div class="b" style="left:80px;top:60px;font-size:22px">Accounts</div>')
    x = x0
    for name, w in cols:
        html.append(f'<div class="b" style="left:{x}px;top:{y0 - rh}px;width:{w}px;height:{rh}px;'
                    f'font-size:13px;font-weight:600;color:#9aa0a6;padding:9px 10px">{name}</div>')
        x += w
    for r in range(26):
        row = [names[r].capitalize() + " " + rnd.choice(["Ltd", "SRL", "GmbH", "Inc"]),
               rnd.choice(cities), rnd.choice(plans), str(rnd.randint(2, 240)),
               owners[r].capitalize() + " " + rnd.choice(["Pop", "Ionescu", "Marin", "Dobre"]),
               rnd.choice(status), f"2027-{rnd.randint(1,12):02d}-{rnd.randint(1,28):02d}"]
        y = y0 + r * rh
        bg = "#25272a" if r % 2 else "#1e1f22"
        html.append(f'<div class="b" style="left:{x0}px;top:{y}px;width:1140px;height:{rh}px;background:{bg}"></div>')
        x = x0
        for (cname, w), v in zip(cols, row):
            html.append(f'<div class="b" style="left:{x}px;top:{y}px;width:{w}px;height:{rh}px;'
                        f'font-size:14px;padding:9px 10px;white-space:nowrap">{v}</div>')
            items[f"{cname}:{r}:{v}"] = (x, y, x + w, y + rh)
            x += w
    return html, items


def tree():
    """An editor: a file tree of 38 rows at 13 px on the left, code on the right."""
    rnd = random.Random(5)
    files = sorted({rnd.choice(WORDS).capitalize() + rnd.choice(["Service", "Controller", "Repo",
                    "Mapper", "Dto", "Config", "Test"]) + ".java" for _ in range(80)})[:38]
    items, html = {}, []
    html.append('<div class="b" style="left:0;top:0;width:320px;height:1117px;background:#2b2d30"></div>')
    for i, f in enumerate(files):
        y = 40 + i * 26
        html.append(f'<div class="b" style="left:28px;top:{y}px;width:280px;height:26px;'
                    f'font-size:13px;padding:5px 0 0 22px;white-space:nowrap">'
                    f'<span style="color:#c77dbb">●</span>&nbsp;{f}</div>')
        items[f] = (28, y, 308, y + 26)
    code = [f"    private final {rnd.choice(files)[:-5]} {rnd.choice(WORDS)};" for _ in range(40)]
    for i, line in enumerate(code):
        html.append(f'<div class="b" style="left:360px;top:{40 + i * 24}px;font-family:Menlo,monospace;'
                    f'font-size:13px;color:#bcbec4;white-space:pre">{i + 1:>3}  {line}</div>')
    return html, items


SCENES = {"tiles": tiles, "table": table, "tree": tree}

# The targets clicked, in order, and where in each target's box the hand
# landed (CSS px from its top-left). Chosen once, by hand, to sit among
# neighbours: never the first or the last row/column.
CLICKS = {
    "tiles": [("tiles", 3, 4, (88, 92)), ("tiles", 5, 7, (40, 60))],
    "table": [("table", "Renewal", 9, (34, 20)), ("table", "Owner", 17, (61, 15)),
              ("table", "Customer", 12, (22, 22))],
    "tree": [("tree", 14, None, (120, 12)), ("tree", 23, None, (64, 15))],
}


def pick(scene, items, spec):
    keys = list(items)
    if scene == "tiles":
        _, r, c, off = spec
        key = keys[r * 10 + c]
        return key, key, off
    if scene == "table":
        _, col, r, off = spec
        key = next(k for k in keys if k.startswith(f"{col}:{r}:"))
        return key, key.split(":", 2)[2], off
    _, i, _, off = spec
    return keys[i], keys[i], off


def handover(im, dst, quality=82):
    """`ScreenCapture.writeHandoverCopy`: ≤800 px on the long edge, JPEG 0.82."""
    small = im.copy()
    small.thumbnail((HANDOVER, HANDOVER), Image.LANCZOS)
    small.convert("RGB").save(dst, "JPEG", quality=quality)
    return small.size


def build(name):
    d = OUT / name
    d.mkdir(parents=True, exist_ok=True)
    html, items = SCENES[name]()
    page = d / "page.html"
    page.write_text("<!doctype html><html><head><meta charset=utf-8>" + BASE_CSS
                    + "</head><body>" + "\n".join(html) + "</body></html>")
    png = d / "screen.png"
    subprocess.run([CHROME, "--headless=new", "--disable-gpu", "--hide-scrollbars",
                    f"--force-device-scale-factor={DSF}", f"--window-size={CSS_W},{CSS_H}",
                    f"--screenshot={png}", f"file://{page}"], capture_output=True, check=True)
    im = Image.open(png)
    assert im.size == (CSS_W * DSF, CSS_H * DSF), im.size
    im.convert("RGB").save(d / "screenshot-0-original.jpg", "JPEG", quality=90)
    small = handover(im, d / "screenshot-0-800px.jpg")
    clicks = []
    for spec in CLICKS[name]:
        key, label, (ox, oy) = pick(name, items, spec)
        x1, y1, x2, y2 = items[key]
        cx, cy = x1 + ox, y1 + oy
        assert x1 < cx < x2 and y1 < cy < y2, (name, key)
        clicks.append({"label": label, "box_css": [x1, y1, x2, y2],
                       "orig": [int(cx * DSF), int(cy * DSF)],
                       "small": [int(cx * DSF * small[0] / im.size[0]),
                                 int(cy * DSF * small[1] / im.size[1])]})
    (d / "truth.json").write_text(json.dumps({"scene": name, "screen_px": list(im.size),
                                              "small_px": list(small), "clicks": clicks}, indent=1))
    print(name, [(c["label"], c["orig"], c["small"]) for c in clicks])


if __name__ == "__main__":
    for s in (sys.argv[1:] or SCENES):
        build(s)
