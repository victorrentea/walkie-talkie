# click-proof — a click as a pointer (2026-12-18)

Victor, 2026-12-18: *"Atunci când apăs cu mouse-ul butonul stâng, pe ecranul pe care s-a făcut și
poză, aș vrea ca promptul dat agentului să-i spună că am apăsat cu mouse-ul la poziția aia … să
fim mai rapid decât a trage decupajul … și fă niște evaluări să verifici că se înțelege agentul."*

A wheel click while a prompt records (a left click, the first morning) travels as `[📸n👆x,y]` where he clicked in the words:
`n` is the newest picture of the prompt that shows that spot, `x,y` its pixels. **Does an agent
find what he clicked on?**

```sh
python3 render.py            # three scenes → out/<scene>/ (headless Chrome, 3456×2234)
python3 ask.py --models sonnet --repeats 3 ; python3 ask.py --models opus --repeats 2
python3 score.py
```

Three scenes, each a field of look-alikes so a click read one row or column off is a wrong
answer: **tiles** (70 settings tiles, 2 clicked), **table** (26 rows × 7 columns at 14 px, a date,
an owner and a customer clicked), **tree** (38 file names at 13 px, 2 clicked). Clicks sit off the
item's centre, as a hand's do. The dictation is Romanian, the short envelope Claude Code gets, the
rules in `--append-system-prompt` (where the `walkie-inbox` mod puts them); each run a fresh
`claude -p` in an empty folder with Read and Bash.

| condition | the token's x,y | files on disk |
|---|---|---|
| `orig` — **what ships** | pixels of `screenshot-n-original.jpg` | 800 px copy + original |
| `small` | pixels of the 800 px copy | the same |
| `zoom` | as `orig` | + each click cut out round it, 600×400, the click at its centre |

## Results (2026-12-18, 45 runs, 105 clicks)

| model | condition | clicks right | prompts all right | $/run | turns/run |
|---|---|---|---|---|---|
| Opus 5.5 | **orig** | **14/14** | 6/6 | 0.34 | 6.2 |
| Opus 5.5 | small | 13/14 | 5/6 | 0.32 | 3.8 |
| Opus 5.5 | zoom | 14/14 | 6/6 | 0.35 | 6.2 |
| Sonnet 5.5 | **orig** | **21/21** | 9/9 | 0.17 | 5.7 |
| Sonnet 5.5 | small | 21/21 | 9/9 | 0.15 | 2.0 |
| Sonnet 5.5 | zoom | 21/21 | 9/9 | 0.16 | 4.7 |

- **The original's pixels: 35/35.** Agents open the original and crop round the point
  themselves (the rule says to); the dense table and the 13 px tree are no harder than the tiles.
- **The 800 px copy's pixels find the right cell but read it worse**: Opus answered
  `Indigo Ltd` for `Indigo SRL`. It is cheaper (fewer turns), and that is the whole trade.
- **A cut-out per click bought nothing** over the original, so none is made: a click adds no file.

Nothing of his screen is here; `out/` is generated and ignored.
