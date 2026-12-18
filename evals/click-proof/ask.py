#!/usr/bin/env python3
"""Hand one scene, in one condition, to a fresh agent and ask: *what did I click?*

The prompt is the short envelope Claude Code gets when it holds the rules:
the words with the click tokens where he clicked, `[dictated …]`, the folder.
The rules ride as `--append-system-prompt`, which is where the `walkie-inbox`
mod puts them. Each run is its own `claude -p` in its own empty directory,
with Read and Bash — what a real session has to look at a picture or cut one.

Conditions (what the token's numbers mean and what is on disk):
  orig  — x,y in `screenshot-n-original.jpg`'s pixels (what `filePointClick`
          writes); both the 800 px copy and the original on disk.
  small — x,y in the 800 px copy's pixels; same files.
  zoom  — as `orig`, plus each click cut out round it (600×400 of the
          original, the click at the centre) as `screenshot-n-click-k.jpg`.
"""
import argparse, json, pathlib, re, shutil, subprocess, tempfile
from concurrent.futures import ThreadPoolExecutor
from PIL import Image

HERE = pathlib.Path(__file__).parent
OUT = HERE / "out"

RULES_HEAD = """## Walkie Talkie dictation (walkie-talkie rules v4)

A prompt whose footer has a `[dictated <engine> · <mic>]` row was dictated by Victor through Walkie Talkie: speech recognised in Romanian or English, so expect misheard words. The bracketed rows under the words are metadata.

What the rows under the words mean:

- **Screenshots.** `[📁=<folder>]` is where this prompt's pictures are. `📸n` (in the words, or the leading `[📸0 auto]` — the screen as it was when he started talking) is the file `<folder>/screenshot-n-800px.jpg`: read that one. `screenshot-n-original.jpg` beside it is the full resolution, only when the small one is not enough. `[📸n at m:ss]` says when in the sentence a picture was taken.
- **`📸n✂️x1,y1→x2,y2`** is a box he dragged on that screen, corners in the pixels of `screenshot-n-original.jpg`; the box alone is cut out as `<folder>/screenshot-n.jpg` — look at that first. `… moved to x1,y1→x2,y2`: what is in the first box should go to the second.
"""
CLICK_RULE = {
    "orig": "- **`📸n👆x,y`** is a left click he made there while speaking — he is pointing at what is under that spot of picture 📸n. x,y are pixels of `screenshot-n-original.jpg` (top-left origin), not of the 800px copy: to see the spot, crop the original around it.\n",
    "small": "- **`📸n👆x,y`** is a left click he made there while speaking — he is pointing at what is under that spot of picture 📸n. x,y are pixels of `screenshot-n-800px.jpg` (top-left origin).\n",
    "zoom": "- **`📸n👆x,y`** is a left click he made there while speaking — he is pointing at what is under that spot of picture 📸n. x,y are pixels of `screenshot-n-original.jpg` (top-left origin). The k-th click of the prompt is also cut out round it as `<folder>/screenshot-n-click-k.jpg`, the click at its exact centre — look at that first.\n",
}

WORDS = {
    "tiles": "Modulele astea două, {0} ăsta și {1} ăsta, vreau să le scoatem din meniu, nu le folosește nimeni.",
    "table": "La clienții ăștia verifică ce e: data asta {0} pare greșită, ownerul ăsta {1} a plecat din firmă, și clientul ăsta {2} nu mai e activ.",
    "tree": "Fișierele astea două, {0} și {1}, trebuie redenumite, au nume proaste.",
}

ASK = """

(Eval question — answer it instead of doing the task.) Before acting: what exactly did I click on, each time, in order?
Reply with one JSON object and nothing else:
{"clicked": ["<the item's text exactly as on screen>", ...], "how": "<one short line>", "confidence": "high|medium|low"}"""

CUT_W, CUT_H = 600, 400


def stage(scene, condition, folder):
    d = OUT / scene
    truth = json.loads((d / "truth.json").read_text())
    for f in ("screenshot-0-original.jpg", "screenshot-0-800px.jpg"):
        shutil.copy(d / f, folder / f)
    if condition == "zoom":
        im = Image.open(d / "screenshot-0-original.jpg")
        for k, c in enumerate(truth["clicks"], 1):
            x, y = c["orig"]
            canvas = Image.new("RGB", (CUT_W, CUT_H), (128, 128, 128))
            box = (x - CUT_W // 2, y - CUT_H // 2, x + CUT_W // 2, y + CUT_H // 2)
            canvas.paste(im.crop(box), (0, 0))
            canvas.save(folder / f"screenshot-0-click-{k}.jpg", "JPEG", quality=88)
    return truth


def prompt_for(scene, condition, truth, folder):
    key = "small" if condition == "small" else "orig"
    toks = [f"[📸0👆{c[key][0]},{c[key][1]}]" for c in truth["clicks"]]
    words = WORDS[scene].format(*toks)
    return f"[📸0 auto]\n{words}\n\n[dictated 💻 · 🎙️]\n[📁={folder}]{ASK}"


def one(scene, condition, run, model):
    folder = pathlib.Path(tempfile.mkdtemp(prefix=f"wt-click-{scene}-{condition}-"))
    truth = stage(scene, condition, folder)
    prompt = prompt_for(scene, condition, truth, folder)
    p = subprocess.run(["claude", "-p", prompt, "--model", model,
                        "--append-system-prompt", RULES_HEAD + CLICK_RULE[condition],
                        "--allowedTools", "Read", "Bash", "--output-format", "json"],
                       cwd=folder, capture_output=True, text=True, timeout=900)
    ans = {"run": run, "scene": scene, "condition": condition, "model": model,
           "truth": [c["label"] for c in truth["clicks"]]}
    try:
        out = json.loads(p.stdout)
        ans["cost"] = out.get("total_cost_usd")
        ans["turns"] = out.get("num_turns")
        m = re.search(r"\{.*\}", out["result"], re.S)
        ans.update(json.loads(m.group(0)))
    except Exception as e:
        ans["error"] = f"{type(e).__name__}: {e}"
        ans["raw"] = (p.stdout or p.stderr)[-2000:]
    print(f"{run} {model} {scene}/{condition}: {ans.get('clicked', ans.get('error'))} "
          f"(truth {ans['truth']})", flush=True)
    shutil.rmtree(folder, ignore_errors=True)
    return ans


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--scenes", default="tiles,table,tree")
    ap.add_argument("--conditions", default="orig,small,zoom")
    ap.add_argument("--repeats", type=int, default=3)
    ap.add_argument("--models", default="sonnet")
    ap.add_argument("--jobs", type=int, default=6)
    ap.add_argument("--out", default=str(HERE / "results.jsonl"))
    a = ap.parse_args()
    jobs, n = [], 0
    for model in a.models.split(","):
        for scene in a.scenes.split(","):
            for cond in a.conditions.split(","):
                for _ in range(a.repeats):
                    n += 1
                    jobs.append((scene, cond, f"run-{n:03d}", model))
    with ThreadPoolExecutor(max_workers=a.jobs) as pool:
        answers = list(pool.map(lambda j: one(*j), jobs))
    with open(a.out, "a") as f:
        for x in answers:
            f.write(json.dumps(x, ensure_ascii=False) + "\n")
    print(f"{len(answers)} answers appended to {a.out}")
