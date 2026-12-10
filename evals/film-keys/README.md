# Does an agent see the keys pressed during a screen recording?

2026-12-10, `FilmKeys`. Victor filmed himself pressing ⌃Space with nothing happening on screen; the
film was a still screen and the agent could not know a key had been pressed. The keys now travel as a
row in the envelope, as yellow labels under the contact sheet's cells, in `keys.txt` and as a subtitle
track in `video.mov`. `run.py` measures which of them an agent reads.

Two 3 s films of the screen, made by the app's own harness: one with ⌃⌥J "pressed" at 0.6, 1.2 and
1.8 s and `hi` typed (handed to `FilmKeys`, no key posted), one without. Two dictated questions in the
short envelope — *which keys did I press and how many times? say so if you cannot know* (Romanian) and
the real one, *I keep trying to open it and nothing shows up — what was I trying?* — to headless
`claude -p`, Sonnet and Opus, 2 runs each. Passing = the answer names ⌃⌥J (all that did also said ×3).

| variant | row in the envelope | labels on the sheet | named ⌃⌥J — Sonnet | Opus | turns | $ / run |
|---|---|---|---|---|---|---|
| none (control) | – | – | 0/4 | 0/4 | 5.0 | 0.15 |
| row | ✓ | – | 4/4 | 4/4 | 4.3 | 0.20 |
| sheet | – | ✓ | 4/4 | 4/4 | 5.5 | 0.14 |
| both (ships; + `keys.txt`, the video's track) | ✓ | ✓ | 4/4 | 4/4 | 4.0 | 0.19 |

- **Either channel alone is enough, on both models** (8/8 each); the control says *I can't tell* (0/8).
  The 10 pt yellow label under a 360 px cell is read off the sheet with no row to point at it.
- **No rule was needed**: `AgentRules` does not mention keys; the row and the labels say what they are.
- 32 runs, $5.41. Two reps a cell is thin — it shows the channels work, not which is better.
- **The first round used ⌃Space and its control was wrong**: on the open question the control "named"
  it 4/4, because a reply pop-up on the filmed screen happened to say *Ctrl+Space*. Hence ⌃⌥J — a
  chord no screen is showing — and a scorer that would have been fooled the same way.
- Not measured: Codex and Copilot; the long envelope; a film long enough for the row's 40-entry cut.
- The films are of whatever is on the screen at that moment and stay in `$WALKIE_SHOTS/eval-film-keys`
  — nothing of them is in the repo.
