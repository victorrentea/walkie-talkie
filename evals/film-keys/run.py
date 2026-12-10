#!/usr/bin/env python3
"""Does an agent see the keys pressed during a screen recording? (2026-12-10, `FilmKeys`)

    python3 evals/film-keys/run.py [--reps 2] [--models sonnet,opus] [--variants none,row,sheet,both]

Victor filmed himself pressing ⌃Space a few times with nothing happening on screen;
the film showed a still screen and the agent could not know he had pressed anything.
The keys now travel three ways. This measures which of them an agent actually reads:

| variant | envelope row `[🎦1 keys I pressed…]` | key labels under the sheet's cells | keys.txt |
|---|---|---|---|
| none  | no  | no  | no  |  ← the control: it must NOT name the key
| row   | yes | no  | no  |
| sheet | no  | yes | no  |
| both  | yes | yes | yes |  ← what ships

Two films are made at start with the app's own harness (`WT_SHOOT_FILM=3`, the debug
build — `swift build` first): one with `WT_SHOOT_FILM_KEYS=1` (⌃⌥J at 0.6, 1.2 and
1.8 s, then `hi` typed; no key is posted), one without. They are of whatever is on the
screen then, and stay in $WALKIE_SHOTS — nothing of them is written to the repo.

Every run is a headless `claude -p` in an empty folder holding the short envelope
(the rules Walkie installed say what `🎦n` is). Passing = the answer names ⌃⌥J;
`count` = it also says three times.
"""
import argparse
import concurrent.futures as cf
import json
import os
import re
import shutil
import subprocess
import time

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
SHOTS_ROOT = os.environ.get("WALKIE_SHOTS") or os.path.expanduser(
    "~/Library/Caches/ro.victorrentea.wispr-relay/shots")
FIXTURE = "eval-film-keys"
KEYS = '0:00.6 ⌃⌥J · 0:01.2 ⌃⌥J · 0:01.8 ⌃⌥J · 0:02.4 typed "hi"'

CASES = [
    dict(id="which-keys",
         words="[🎦1⏺️] Uite, asta am făcut acum. [🎦1⏹️3s] Ce taste am apăsat în timpul înregistrării "
               "și de câte ori? Dacă nu ai de unde să știi, spune că nu știi."),
    # The real one: he does not say what he pressed.
    dict(id="nothing-happens",
         words="[🎦1⏺️] Look, I keep trying to open it here and nothing shows up on screen. [🎦1⏹️3s] "
               "What exactly was I trying, and what do you see happening?"),
]

# ⌃⌥J, however it is spelled. Not ⌃Space, Victor's own case: the first round's control
# "named" it 4/4 on the open question — a pop-up on the filmed screen happened to say Ctrl+Space.
CHORD = re.compile(r"(⌃|\^|ctrl|control)\s*[-+ ]?\s*(⌥|opt|option|alt)\s*[-+ ]?\s*j\b", re.I)
THREE = re.compile(r"\b(3|three|trei|×3|x3)\b|de 3 ori|3 ori|3×|3x", re.I)


def film(keys):
    """One 3 s film by the debug build; returns its folder."""
    env = dict(os.environ, WT_SHOOT_FILM="3")
    if keys:
        env["WT_SHOOT_FILM_KEYS"] = "1"
    out = subprocess.run([os.path.join(REPO, ".build/debug/WalkieTalkie")], env=env,
                         capture_output=True, text=True, timeout=60).stdout
    m = re.search(r"^frames: (.+)$", out, re.M)
    if not m:
        raise SystemExit("the film harness produced nothing:\n" + out[-800:])
    return m.group(1)


def fixtures():
    root = os.path.join(SHOTS_ROOT, FIXTURE)
    shutil.rmtree(root, ignore_errors=True)
    os.makedirs(root)
    with_keys, without = film(True), film(False)
    for variant, src in (("none", without), ("row", without), ("sheet", with_keys), ("both", with_keys)):
        dst = os.path.join(root, variant, "film-1")
        shutil.copytree(src, dst)
        if variant != "both":
            for name in ("keys.txt", "keys.srt"):
                if os.path.exists(os.path.join(dst, name)):
                    os.remove(os.path.join(dst, name))
            # The video carries the key track: out of the variants that test one channel.
            if os.path.exists(os.path.join(dst, "video.mov")):
                os.remove(os.path.join(dst, "video.mov"))
    return root


def envelope(case, variant):
    frames = len([f for f in os.listdir(os.path.join(SHOTS_ROOT, FIXTURE, variant, "film-1"))
                  if f.startswith("frame-")])
    d = f"$WALKIE_SHOTS/{FIXTURE}/{variant}/film-1"
    video = ", video video.mov" if variant == "both" else ""
    rows = ["[dictated 💻 · 🎤]", f"[📁=$WALKIE_SHOTS/{FIXTURE}/{variant}]",
            f"[🎦1 = {d}/sheet.png, 3s, {frames} frames{video}]"]
    if variant in ("row", "both"):
        rows.append(f"[🎦1 keys I pressed, at m:ss.t of the recording: {KEYS}]")
    return case["words"] + "\n\n" + "\n".join(rows)


def run(job):
    model, case, variant, rep, out = job
    name = f"{model}__{case['id']}__{variant}__{rep}"
    cwd = os.path.join(out, name)
    shutil.rmtree(cwd, ignore_errors=True)
    os.makedirs(cwd)
    env = dict(os.environ, WALKIE_EVAL_LOG=os.path.join(cwd, "calls.jsonl"), WALKIE_SHOTS=SHOTS_ROOT)
    cmd = ["claude", "-p", envelope(case, variant), "--model", model, "--output-format", "json",
           "--allowedTools", "Bash(walkie-reply:*)", "Read", "--add-dir", SHOTS_ROOT,
           "--strict-mcp-config", "--mcp-config", '{"mcpServers":{}}']
    started = time.time()
    try:
        p = subprocess.run(cmd, cwd=cwd, env=env, capture_output=True, text=True, timeout=420,
                           stdin=subprocess.DEVNULL)
        stdout = p.stdout
    except subprocess.TimeoutExpired:
        stdout = ""
    open(os.path.join(cwd, "stdout.txt"), "w").write(stdout)
    answer, cost, turns = "", None, None
    try:
        j = json.loads(stdout)
        answer, cost, turns = j.get("result") or "", j.get("total_cost_usd"), j.get("num_turns")
    except Exception:
        pass
    log = os.path.join(cwd, "calls.jsonl")
    if os.path.exists(log):
        answer += "\n" + "\n".join(" ".join(json.loads(l)["argv"]) for l in open(log))
    named = bool(CHORD.search(answer))
    return dict(run=name, model=model, case=case["id"], variant=variant, rep=rep,
                named=named, count=named and bool(THREE.search(answer)),
                seconds=round(time.time() - started), turns=turns, cost_usd=cost, answer=answer[:600])


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--reps", type=int, default=2)
    ap.add_argument("--models", default="sonnet,opus")
    ap.add_argument("--variants", default="none,row,sheet,both")
    ap.add_argument("--out", default=os.path.join(HERE, "out"))
    ap.add_argument("--workers", type=int, default=6)
    args = ap.parse_args()
    args.out = os.path.abspath(args.out)
    os.makedirs(args.out, exist_ok=True)
    fixtures()
    variants = args.variants.split(",")
    jobs = [(m, c, v, r, args.out) for m in args.models.split(",") for c in CASES
            for v in variants for r in range(args.reps)]
    results = []
    with cf.ThreadPoolExecutor(args.workers) as pool:
        for r in pool.map(run, jobs):
            results.append(r)
            print("✓" if r["named"] else "✗", "3×" if r["count"] else "  ", r["run"], f"{r['seconds']}s",
                  f"{r['turns']} turns", flush=True)
            json.dump(results, open(os.path.join(args.out, "results.json"), "w"), ensure_ascii=False, indent=1)
    print("\n== named ⌃⌥J / runs (said ×3), by variant and model")
    for v in variants:
        for m in args.models.split(","):
            rs = [r for r in results if r["variant"] == v and r["model"] == m]
            if rs:
                print(f"{v:6} {m:7} {sum(r['named'] for r in rs)}/{len(rs)}  (×3: {sum(r['count'] for r in rs)})")
    print(f"\ncost reported: ${sum(r['cost_usd'] or 0 for r in results):.2f}")


if __name__ == "__main__":
    main()
