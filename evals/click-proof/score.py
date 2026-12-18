#!/usr/bin/env python3
"""Score `results.jsonl`: per model × condition, clicks named right / clicks asked,
and whole prompts with every click right. A click is right when the answer at its
position is the target's text (case and spaces ignored; `.java` optional)."""
import json, pathlib, collections

HERE = pathlib.Path(__file__).parent


def norm(s):
    return " ".join(str(s).lower().replace(".java", "").split())


rows = [json.loads(l) for l in (HERE / "results.jsonl").read_text().splitlines() if l.strip()]
agg = collections.defaultdict(lambda: [0, 0, 0, 0, 0.0, 0])   # clicks ok, clicks, runs ok, runs, $, turns
scene = collections.defaultdict(lambda: [0, 0])
for r in rows:
    got = [norm(x) for x in r.get("clicked", [])]
    ok = [i < len(got) and got[i] == norm(t) for i, t in enumerate(r["truth"])]
    a = agg[(r["model"], r["condition"])]
    a[0] += sum(ok); a[1] += len(ok); a[2] += all(ok); a[3] += 1
    a[4] += r.get("cost") or 0; a[5] += r.get("turns") or 0
    s = scene[(r["model"], r["condition"], r["scene"])]
    s[0] += sum(ok); s[1] += len(ok)
    if not all(ok):
        print(f"  miss {r['model']} {r['condition']} {r['scene']}: {r.get('clicked', r.get('error'))} vs {r['truth']}")
print("\n| model | condition | clicks right | prompts all right | $/run | turns/run |\n|---|---|---|---|---|---|")
for (m, c), a in sorted(agg.items()):
    print(f"| {m} | {c} | {a[0]}/{a[1]} | {a[2]}/{a[3]} | {a[4]/a[3]:.3f} | {a[5]/a[3]:.1f} |")
print("\nper scene:", {f"{m}/{c}/{s}": f"{v[0]}/{v[1]}" for (m, c, s), v in sorted(scene.items())})
