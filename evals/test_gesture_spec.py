#!/usr/bin/env python3
"""**What each side-button gesture does, as a table, checked against the source.**

Victor, 2026-09-23 (dictated):

    "The forward click should be transcribing, basically prompting, at the caret.
     There will be those metadata, the screenshot of the screen, the fact that is
     dictated, and any other feature, including prompting and picking pictures
     for an agent. Clicking the back button on the mouse starts a plain voice
     transcription with no sorts of prompting tweaks around it. It should be just
     clean voice that I had. The bound dictation is activated by forward click and
     moving the mouse to the right. Forward click and moving the mouse upwards
     starts a terminal in a new session."

    "If during a plain transcription … the back button ends it, there is no
     screenshot in a clean dictation. Enter is dispatched if I do a back click
     and move the mouse to my right."

    "Make the dictation [at the caret]. Hit Enter to trigger … if I am putting my
     [caret] into a Claude Code terminal prompt, it should already submit the
     prompt as it's actually a prompt."

Victor, 2026-09-28 (dictated) — the back button's two gestures swapped back,
superseding the 09-23 swap (268b111) for 🔽 and 🔽 →:

    "The plain transcription, the simple dictation with no prompting, should be
     started on the gesture with back key and move the mouse to the right, not
     just by pressing back key. The back key should result in an Enter key being
     pressed, unless I'm doing a dictation of a prompt, in which case it results
     in a screenshot being taken."

Victor, 2026-10-05 (dictated) — the bare click starts the plain dictation too,
and every plain dictation ends in a Return:

    "butonul de back de pe mouse, gestul de back simplu, ar trebui să pornească
     dictarea curată. Nu doar gestul de back cu swipe la dreapta … Iar după ce
     inserezi textul, să pui un Enter întotdeauna."

Victor, 2026-10-07 (dictated) — only the bare click's stop submits:

    "when I dictate cleanly with back mouse and swipe to right, that shortcut
     should just insert the text, not hit the enter. The same with the back mouse
     and drag the mouse down at the same time. … However, the normal back should
     insert dictation and hit enter."

The gesture map has been rewritten five times in two weeks and every rewrite
left a path behind that still did the previous thing (the back click that was
still a shutter, the forward click that still went to the bound terminal). So
the spec is a table here, and every row is checked against **the real Swift**:
the `case VK_Fn:` branch in `HotkeyTap.handle`, the `AppDelegate` callback it
raises, and the delivery that callback ends in. A row passes only if the chain
does what the row says.

    evals/test_gesture_spec.py              # check the tree
    evals/test_gesture_spec.py --self-test  # break each rule, prove it is caught

Exit 0 when every row holds, 1 when one does not (the message names the row, the
file and what to edit), 2 when the parser cannot find a branch at all — a test
that has stopped matching must not read as a pass.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

SOURCES = Path(__file__).resolve().parent.parent / "Sources" / "WalkieTalkie"
FILES = ("HotkeyTap.swift", "AppDelegate.swift", "TerminalBinding.swift", "WisprFlowSource.swift",
         "BoundPromptGate.swift", "InterruptGate.swift")


class ParseError(Exception):
    pass


# ── Extraction ─────────────────────────────────────────────────────────────

def _strip_comments(text: str) -> str:
    return "\n".join(line for line in text.splitlines()
                     if not line.lstrip().startswith("//"))


def _braced(text: str, start: int) -> str:
    """The body of the `{ … }` block whose opening brace is at or after `start`."""
    open_at = text.index("{", start)
    depth = 0
    for i in range(open_at, len(text)):
        if text[i] == "{":
            depth += 1
        elif text[i] == "}":
            depth -= 1
            if depth == 0:
                return text[open_at + 1:i]
    raise ParseError(f"unbalanced braces from offset {start}")


def gesture_case(src: dict, key: str) -> str:
    """`case VK_F7:` … up to the next `case VK_` / `default:` of the Logi switch."""
    text = _strip_comments(src["HotkeyTap.swift"])
    m = re.search(rf"^\s*case {key}:\s*$", text, re.MULTILINE)
    if not m:
        raise ParseError(f"no `case {key}:` in HotkeyTap.swift")
    end = re.search(r"^\s*(case VK_F\d+:|default:)", text[m.end():], re.MULTILINE)
    return text[m.end(): m.end() + (end.start() if end else len(text))]


def plain_toggle(src: dict) -> str:
    """`HotkeyTap.plainToggle` — 🔽 →'s body, and the bare 🔽's at rest."""
    return function(src, "HotkeyTap.swift", "plainToggle")


def function(src: dict, file: str, name: str) -> str:
    text = _strip_comments(src[file])
    m = re.search(rf"func {re.escape(name)}\(", text)
    if not m:
        raise ParseError(f"no `func {name}(` in {file}")
    return _braced(text, m.end())


def closure(src: dict, assignment: str) -> str:
    """`hotkeys.onPasteToggle = { … }` in AppDelegate."""
    text = _strip_comments(src["AppDelegate.swift"])
    i = text.find(assignment + " = {")
    if i < 0:
        raise ParseError(f"no `{assignment} = {{` in AppDelegate.swift")
    return _braced(text, i)


def has(body: str, pattern: str) -> bool:
    return re.search(pattern, body, re.DOTALL) is not None


def before(body: str, first: str, then: str) -> bool:
    a, b = re.search(first, body, re.DOTALL), re.search(then, body, re.DOTALL)
    return bool(a and b and a.start() < b.start())


# ── The spec ───────────────────────────────────────────────────────────────
#
# (button, gesture) → destination · enrichment · submit, and the checks that
# make it true. Each check is (what it asserts, where to edit, predicate).

def spec(src: dict):
    ad = "AppDelegate.swift"
    return [
        {
            "row": ("🔼 forward", "click"),
            "does": "caret · PROMPT (context shot, [Dictated…], attachments) · Enter iff Claude Code prompt",
            "checks": [
                ("F7 raises onPasteToggle", "HotkeyTap `case VK_F7`",
                 lambda: has(gesture_case(src, "VK_F7"), r"onPasteToggle\?\(\)")),
                ("onPasteToggle starts a caret dictation", "AppDelegate `hotkeys.onPasteToggle`",
                 lambda: has(closure(src, "hotkeys.onPasteToggle"), r"forwardClickToggle\(\)")
                 and has(function(src, "AppDelegate.swift", "forwardClickToggle"), r"startDictation\(paste: true\)")),
                ("startDictation(paste:) marks the sentence a caret PROMPT", "AppDelegate `startDictation`",
                 lambda: has(function(src, ad, "startDictation"), r"caretPrompt = paste")),
                ("the prompt takes the context shot at the press", "AppDelegate `dictationBegan`",
                 lambda: has(function(src, ad, "dictationBegan"),
                             r"if !cleanSentence, caretPrompt \|\|[^\n]*\{\s*if contextAtWheelRelease.*?captureContext\(\)")),
                ("the prompt's words are the full envelope", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"), r"caretLine\(words: result\.text, full: prompt\)")),
                # 2026-11-13: `caretLine` is `caretEnvelope(…).line` — the envelope is built in both
                # lengths there (long, and short for an agent that holds `AgentRules`).
                ("the full envelope is terminalLine (screen + [Transcribed…])", "AppDelegate `caretLine` → `caretEnvelope`",
                 lambda: has(function(src, ad, "caretLine"), r"caretEnvelope\(words: words, full: full\)\.line")
                 and has(function(src, ad, "caretEnvelope"),
                         r"if full \{.*?screen: screen.*?Self\.terminalLine\(m\)")),
                # 2026-11-12: `dictatedHint(m, short: rulesKnown)` — `[dictated 💻 · 🎤]` for an agent with the rules.
                ("terminalLine carries [Transcribed in RO or EN by <engine>] (short for an agent that holds the rules)",
                 "AppDelegate `terminalLine`",
                 lambda: has(function(src, ad, "terminalLine"), r"dictatedHint\(m, short: rulesKnown\)")),
                ("the prompt is delivered through the Claude Code check", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"), r"if prompt \{\s*deliverCaretPrompt\(")),
                ("…which submits only into a detected Claude Code prompt, else pastes", "AppDelegate `deliverCaretPrompt`",
                 lambda: has(function(src, ad, "deliverCaretPrompt"),
                             r"frontClaudePromptTTY.*?submitPrompt.*?guard submitted.*?pasteText\(line")),
                ("detection: Terminal.app, a non-shell in front, a live Claude Code session file",
                 "TerminalBinding `frontClaudePromptTTY`",
                 # `claudePromptOn(tty:)` holds the second half since 64943b8.
                 lambda: all(has(function(src, "TerminalBinding.swift", "frontClaudePromptTTY")
                                 + function(src, "TerminalBinding.swift", "claudePromptOn"), p)
                             for p in (r'"com\.apple\.Terminal"', r"!(isShell|refusesDelivery)\(", r"publishedDirectory\(onTTY:"))),
                ("submitting is the bound terminal's own write (text + Return + review Return)",
                 "TerminalBinding `submitPrompt`",
                 lambda: has(function(src, "TerminalBinding.swift", "submitPrompt"), r"writeToTerminalApp\(")),
            ],
        },
        {
            "row": ("🔼 forward", "drag right"),
            "does": "BOUND terminal · prompt; mid-sentence flips bound ⇄ caret (2026-10-05); "
                    "NOTHING BOUND: no start, a flash — and a caret sentence stays at the caret (2026-11-22)",
            "checks": [
                ("F10 raises onForwardRight", "HotkeyTap `case VK_F10`",
                 lambda: has(gesture_case(src, "VK_F10"), r"onForwardRight\?\(\)")),
                ("onForwardRight is toggleDictation with the flip — no paste, no spawn", "AppDelegate `hotkeys.onForwardRight`",
                 lambda: has(closure(src, "hotkeys.onForwardRight"), r"toggleDictation\(flipsDestination: true\)")),
                ("⌘⌃D keeps its stop: onLocalToggle never flips", "AppDelegate `hotkeys.onLocalToggle`",
                 lambda: has(closure(src, "hotkeys.onLocalToggle"), r"toggleDictation\(\)")),
                ("a bound sentence goes to the caret, the caret one back — by BoundPromptGate.flip", "AppDelegate `toggleDictation`",
                 lambda: all(has(function(src, ad, "toggleDictation"), p)
                             for p in (r"switch BoundPromptGate\.flip\(gesture: flipsDestination, atCaret: pasteMode, spawn: spawnPending,",
                                       r"case \.toBound:\s*aimAtBoundTerminal\(\)",
                                       r"case \.toCaret:\s*aimAtCaret\(\)"))),
                ("the table: caret + bound → terminal, terminal → caret, caret + nothing bound → stays", "BoundPromptGate `flip`",
                 lambda: all(has(src["BoundPromptGate.swift"], p)
                             for p in (r"if atCaret \{ return bound \? \.toBound : \(gesture \? \.stay : \.end\) \}",
                                       r"if gesture, !spawn, !pickInFlight \{ return \.toCaret \}"))),
                ("nothing bound mid-sentence: the hint, no flip, no stop (2026-11-22)", "AppDelegate `toggleDictation`",
                 lambda: has(function(src, ad, "toggleDictation"),
                             r"case \.stay:\s*Log\.info\([^\n]*\)\s*overlay\.flash\(BoundPromptGate\.nothingBound")),
                ("nothing bound at rest: the start is refused before anything opens (2026-11-22)", "AppDelegate `startDictation`",
                 lambda: all(has(function(src, ad, "startDictation"), p)
                             for p in (r"switch BoundPromptGate\.start\(spawn: spawn, paste: paste, bound: isBound, bindInFlight: bindInFlight\)",
                                       r"case \.refuse:\s*return refuseUnbound\("))
                         and has(src["BoundPromptGate.swift"],
                                 r"if spawn \|\| paste \|\| bound \{ return \.open \}\s*return bindInFlight \? \.bank : \.refuse")),
                ("no sentence is held for a bind any more (2026-11-22)", "AppDelegate",
                 lambda: not any(has(src[ad], p) for p in (r"var awaitingBind", r"func holdForBind", r"static let holdsForBind"))),
            ],
        },
        {
            "row": ("🔼 forward", "drag up"),
            "does": "NEW terminal + session · prompt",
            "checks": [
                ("F8 raises onGestureSpawn", "HotkeyTap `case VK_F8`",
                 lambda: has(gesture_case(src, "VK_F8"), r"onGestureSpawn\?\(\)")),
                ("onGestureSpawn starts a spawn dictation", "AppDelegate `hotkeys.onGestureSpawn`",
                 lambda: has(closure(src, "hotkeys.onGestureSpawn"), r"startDictation\(spawn: true\)")),
            ],
        },
        {
            # Victor, 2026-11-22: "dictarea curată start: fără 🔽 →" — the bare 🔽
            # and right ⌘ ×2 start it. The remaining checks are the plain
            # sentence's own, whichever of the two opened it.
            "row": ("🔽 back", "drag right, nothing open"),
            "does": "NOTHING (2026-11-22) — swallowed; the plain dictation (caret, CLEAN words) starts on the bare 🔽 or right ⌘ ×2",
            "checks": [
                ("F5 at rest starts nothing: no plain toggle, swallowed", "HotkeyTap `case VK_F5`",
                 lambda: not has(gesture_case(src, "VK_F5"), r"plainToggle\(")
                         and has(gesture_case(src, "VK_F5"), r'return swallow\("\\\(gesture\) — nothing at rest", type, event\)\s*$')),
                ("the toggle posts Wispr's toggle and arms the plain sentence", "HotkeyTap `plainToggle`",
                 lambda: has(plain_toggle(src),
                             r"setWisprArm\(CACurrentMediaTime\(\)\)\s*Self\.postWisprHandsFree\(\)")),
                ("the toggle never presses Return itself, never takes a picture", "HotkeyTap `plainToggle`",
                 lambda: not has(plain_toggle(src), r"postReturn|onScreenshot")),
                ("the arm makes the sentence clean and aims it at the caret", "AppDelegate `noteCleanStart`",
                 lambda: has(function(src, ad, "noteCleanStart"),
                             r"hotkeys\.backStopsWispr.*?cleanSentence = true.*?pasteMode = true")),
                ("both Wispr begin callbacks latch it", "AppDelegate `wisprSource.didMaybeBegin` / `didBegin`",
                 lambda: has(closure(src, "wisprSource.didMaybeBegin"), r"noteCleanStart\(\)")
                         and has(closure(src, "wisprSource.didBegin"), r"noteCleanStart\(\)")),
                ("a clean sentence is latched to the caret whatever is bound", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"), r"if pasteMode \|\| clean \{ latchedAtCaret = true \}")),
                ("its words are delivered alone", "AppDelegate `deliver` → `cleanLine`",
                 lambda: has(function(src, ad, "deliver"), r"clean \? cleanLine\(words: result\.text\)")
                         and has(function(src, ad, "cleanLine"), r"return words\s*$")),
                ("no marker splicing (a highlight inlined into the words)", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"), r"result\.text = clean \? spokenText :")),
                ("no kamikaze word", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"), r"if clean(?: \|\| quick)? \{ kamikaze = false \}")),
                ("the Return rides a flag every stop sets (2026-11-22)", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"), r"let submitClean = clean && submitAfterClean")),
            ],
        },
        {
            # Victor, 2026-09-25: "changing the transcription engine from wispr to
            # elevenlabs should change it as well for «clean dictation»" — the
            # gesture is 🔽 → since 2026-09-28.
            # 2026-10-20: every Engine, Wispr included — a relay sentence has the
            # hang guards and the local fallback the raw toggle lacked.
            "row": ("🔽 back", "drag right, any Engine"),
            "does": "the same CLEAN dictation, a relay sentence on the Engine (Wispr behind the firewall included)",
            "checks": [
                ("the tap knows which Engine is live", "AppDelegate `wireDictationSource`",
                 lambda: has(function(src, ad, "wireDictationSource"),
                             r"hotkeys\.backUsesOwnEngine = true")),
                ("the toggle starts the Engine's clean sentence instead of posting Wispr's chord",
                 "HotkeyTap `plainToggle`",
                 lambda: before(plain_toggle(src), r"if !wisprSentence, backUsesOwnEngine \{.*?onCleanToggle",
                                r"postWisprHandsFree")),
                ("the toggle starts a clean caret sentence, and stops only a clean one",
                 "AppDelegate `hotkeys.onCleanToggle`",
                 lambda: has(closure(src, "hotkeys.onCleanToggle"),
                             r"if self\.cleanSentence \{ self\.endDictation\(\) \}.*?startDictation\(paste: true, clean: true\)")),
                ("startDictation(clean:) makes it clean, not a caret prompt", "AppDelegate `startDictation`",
                 lambda: has(function(src, ad, "startDictation"),
                             r"caretPrompt = paste && !clean.*?cleanSentence = clean")),
                ("🔽 stops it and submits", "HotkeyTap `case VK_F6`",
                 lambda: has(gesture_case(src, "VK_F6"),
                             r"if ownClean \{\s*if ownMicOpen \{.*?onBackSubmit\?\(\).*?onCleanToggle\?\(\)")),
            ],
        },
        {
            # Victor, 2026-09-25: "If I hold down the right command and the right
            # option, that should enable the clean dictation for as long as I hold
            # the two buttons."
            # Victor, 2026-10-23: "Butonul ăsta Command din partea dreaptă să funcționeze doar
            # ca toggle de on/off la dublu click … Nu țin niciodată tasta aia apăsată." — no key
            # held dictates any more: the pair's watch (`cleanPairDown`, `enginePairHeld`) is gone
            # from the tap; right ⌘ ×2 is the keyboard's only way (the row "plain dictation").
            "row": ("⌘⌥ right", "held (a clean dictation 2026-09-25 … 2026-10-22)"),
            "does": "NOTHING since 2026-10-23 — no key held dictates; `onCleanHold` is left as AppDelegate's entry point, unreached",
            "checks": [
                ("the tap no longer watches the pair or raises onCleanHold",
                 "HotkeyTap (no `cleanPairDown`, no `enginePairHeld`, no `onCleanHold?(`)",
                 lambda: not has(_strip_comments(src["HotkeyTap.swift"]),
                                 r"cleanPairDown|enginePairHeld|onCleanHold\?\(")),
                ("the entry point left behind would still start a clean caret sentence", "AppDelegate `hotkeys.onCleanHold`",
                 lambda: has(closure(src, "hotkeys.onCleanHold"), r"case \.press:.*?startDictation\(paste: true, clean: true\)")),
                ("…and its release would end it", "AppDelegate `hotkeys.onCleanHold`",
                 lambda: has(closure(src, "hotkeys.onCleanHold"), r"case \.release, \.shortcut:.*?self\.endDictation\(\)")),
                ("…and a shortcut under it (`.shortcut`) would end it the same way — nothing in the tap sends one",
                 "AppDelegate `hotkeys.onCleanHold`, HotkeyTap",
                 lambda: has(closure(src, "hotkeys.onCleanHold"), r"case \.release, \.shortcut:")
                 and not has(_strip_comments(src["HotkeyTap.swift"]), r"\.shortcut\)")),
                ("a Wispr ⌘V with no capture is never rescued into delivery (Q9 step 2, W17)", "WisprFlowSource `injected`",
                 lambda: not has(_strip_comments(function(src, "WisprFlowSource.swift", "injected")), r"rescueFromRow\(")),
            ],
        },
        {
            # Victor, 2026-10-05: "gestul de back simplu, ar trebui să pornească
            # dictarea curată" — Return at rest from 2026-09-28 until then.
            "row": ("🔽 back", "click, nothing open"),
            "does": "START the plain dictation — 🔽 →'s own toggle, no Return",
            "checks": [
                ("F6 falls through to the plain toggle", "HotkeyTap `case VK_F6`",
                 lambda: has(gesture_case(src, "VK_F6"), r"return plainToggle\(gesture, type, event\)\s*$")),
                ("…and never presses Return at rest", "HotkeyTap `case VK_F6`",
                 lambda: not has(gesture_case(src, "VK_F6"), r"postReturn")),
            ],
        },
        {
            "row": ("🔽 back", "click while a prompt is dictating"),
            "does": "the SHUTTER — a picture, no Return",
            "checks": [
                ("F6 takes the picture while the relay's own prompt records", "HotkeyTap `case VK_F6`",
                 lambda: has(gesture_case(src, "VK_F6"),
                             r"if !wisprSentence, !ownClean, dictating, ownDictation \{.*?onScreenshot\?\(cursor\).*?return swallow\(")),
                ("a prompt still in flight is refused, not given a Return", "HotkeyTap `case VK_F6`",
                 lambda: before(gesture_case(src, "VK_F6"), r"if ownDictation \{\s*refuseBackClick\(\)",
                                r"plainToggle\(")),
            ],
        },
        {
            "row": ("🔽 back", "click during a plain dictation"),
            "does": "STOP it, insert the clean words, then Enter — never a shutter",
            "checks": [
                ("the plain sentence is decided before the shutter", "HotkeyTap `case VK_F6`",
                 lambda: before(gesture_case(src, "VK_F6"), r"let wisprSentence = !promoted && \(backStopsWispr",
                                r"onScreenshot")),
                ("a Wispr sentence is excluded from the shutter branch", "HotkeyTap `case VK_F6`",
                 lambda: has(gesture_case(src, "VK_F6"), r"if !wisprSentence, !ownClean, dictating, ownDictation")),
                ("a clean sentence on the relay's own engine is excluded too", "HotkeyTap `case VK_F6`",
                 lambda: has(gesture_case(src, "VK_F6"),
                             r"let ownClean = !promoted && !wisprSentence && ownDictation && ownCleanSentence")),
                ("F6 stops a Wispr plain sentence with 🔽 →'s own stop, before the toggle",
                 "HotkeyTap `case VK_F6`",
                 lambda: before(gesture_case(src, "VK_F6"), r"if wisprSentence \{.*?postWisprRawStop\(\)",
                                r"plainToggle\(")),
                ("…and asks for the Return after the words", "HotkeyTap `case VK_F6`",
                 lambda: has(gesture_case(src, "VK_F6"),
                             r"postWisprRawStop\(\)\s*setWisprArm\(0\)\s*DispatchQueue\.global\(\)\.async \{ \[weak self\] in self\?\.onBackSubmit\?\(\) \}\s*return swallow\(")),
                ("every stop of a plain sentence asks for the Return — 🔼, the menu, right ⌘ ×2 (2026-11-22)",
                 "AppDelegate `endDictation`",
                 lambda: has(function(src, ad, "endDictation"), r"if cleanSentence, !cleanRedirected \{ submitAfterClean = true \}")),
                ("the request is recorded for this sentence", "AppDelegate `hotkeys.onBackSubmit`",
                 lambda: has(closure(src, "hotkeys.onBackSubmit"), r"submitAfterClean = true")),
                # 2026-11-22: the landing pin is told between the two (`pinLanded`); 2026-10-22: the
                # ✍️ Redactor's branch pastes the edited words later and submits after them too.
                ("the Return follows the paste", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"),
                             r"pasteText\(line, to: result\.focusPid\)\s*pinLanded\([^\n]*\)\s*if submitClean \{ submitAfterCleanWords\(\) \}")),
                ("…after the ✍️ Redactor's edited words as well", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"),
                             r"let submit = submitClean, pid = result\.focusPid.*?self\.pasteText\(edited, to: pid, settles: false\)\s*self\.pinLanded\([^\n]*\)\s*if submit \{ self\.submitAfterCleanWords\(\) \}")),
                ("…and is this app's stamped Return", "AppDelegate `submitAfterCleanWords`",
                 lambda: has(function(src, ad, "submitAfterCleanWords"), r"HotkeyTap\.postReturn\(\)")),
            ],
        },
        {
            # Victor, 2026-11-22: "nici kamikaze nu are sens în dictarea curată.
            # elimină și gesturile de back - swipe right sau down. și toate
            # stopurile să dea și enter la final. deci dictation mai are doar
            # cancel 🗑️ și stop pe butonul de forward sau back. atât." Then:
            # "scoate și ctrl-p".
            "row": ("🔼 / 🔽", "any flick but 🔼 ← during a plain dictation"),
            "does": "NOTHING — 🔼 → ↑ ↓ and 🔽 → ← ↑ ↓ are swallowed: no kamikaze, no new session, no terminal, no stop, no flash; ⌃P passes through",
            "checks": [
                ("the seven flicks are named once: not F7 / F6 (the stops), not F11 (the cancel)", "HotkeyTap `plainIgnores`",
                 lambda: has(src["HotkeyTap.swift"],
                             r"static let plainIgnores: Set<CGKeyCode> = \[0x6D, 0x64, 0x65, 0x60, 0x63, 0x76, 0x6F\]")),
                ("a plain dictation swallows them before any gesture's branch", "HotkeyTap `handle`",
                 lambda: has(src["HotkeyTap.swift"],
                             r"if Self\.plainIgnores\.contains\(keyCode\), cleanSentenceOpen \{\s*Log\.info\([^\n]*\)\s*"
                             r"return swallow\([^\n]*\)\s*\}.*?switch keyCode \{")
                         and before(src["HotkeyTap.swift"], r"if Self\.plainIgnores\.contains\(keyCode\), cleanSentenceOpen \{",
                                    r"\n            switch keyCode \{\s*// ➡️")),
                ("⌃P over a plain dictation is not taken (2026-10-22's switch to a prompt is gone)", "HotkeyTap keyDown",
                 lambda: not has(_strip_comments(src["HotkeyTap.swift"]), r"onPlainToPrompt\?\(")),
                ("…and the prompting mark is a prompt's alone, so Victor Mac keeps ⌃P", "HotkeyTap `relayPlainOpen`",
                 lambda: has(_strip_comments(src["HotkeyTap.swift"]),
                             r"var relayPlainOpen: Bool \{\s*get \{[^\n]*\}\s*set \{ stateLock\.lock\(\); relayPlainOpenFlag = newValue; stateLock\.unlock\(\) \}\s*\}")),
                ("it gathers no copies: the clipboard watch rides `attachable`", "AppDelegate `syncBorrowedGestures`",
                 lambda: has(function(src, ad, "syncBorrowedGestures"), r"syncClipboardWatch\(attachable && ")),
            ],
        },
        {
            # Right ⌘ ×2 is `plainToggle`'s one caller over an open plain
            # sentence since 2026-11-22 (🔽 → / 🔽 ↓ never reach it there).
            "row": ("⌨️ right ⌘ ×2", "during a plain dictation"),
            "does": "STOP it, insert the clean words, then Enter (2026-11-22 — no Enter from 2026-10-07)",
            "checks": [
                ("the stop is the toggle, disarming the sentence", "HotkeyTap `plainToggle`",
                 lambda: has(plain_toggle(src), r"let closing = wisprSentence.*?if closing \{\s*postWisprRawStop\(\)\s*setWisprArm\(0\)")),
                ("…and a stop younger than 2 s is dropped", "HotkeyTap `plainToggle`",
                 lambda: has(plain_toggle(src), r"lastPlainStartAt < Self\.gestureStopDwellSeconds")),
                ("the Engine's stop asks for the Return, then stops", "HotkeyTap `plainToggle`",
                 lambda: has(plain_toggle(src), r"if ownClean \{ self\?\.onBackSubmit\?\(\) \}\s*self\?\.onCleanToggle\?\(\)")),
                ("Wispr's stop asks for it too", "HotkeyTap `plainToggle`",
                 lambda: has(plain_toggle(src), r"postWisprRawStop\(\)\s*setWisprArm\(0\)\s*DispatchQueue\.global\(\)\.async \{ \[weak self\] in self\?\.onBackSubmit\?\(\) \}")),
            ],
        },
        {
            # Victor, 2026-10-07: "The same with the back mouse and drag the mouse
            # down … should just insert the text without hitting the enter."
            # 2026-11-22: over the app's own plain dictation the flick never gets
            # here (`plainIgnores`); what is left of these branches is a sentence
            # his own Wispr chord started, and the unbind at rest.
            "row": ("🔽 back", "drag down, no plain dictation of the app's open"),
            "does": "a Wispr sentence his own chord started: its stop; otherwise unbind",
            "checks": [
                ("F12 stops an open plain sentence with 🔽 →'s own toggle, before the unbind",
                 "HotkeyTap `case VK_F12`",
                 lambda: before(gesture_case(src, "VK_F12"),
                                r"if wisprSentence \|\| \(ownClean && ownMicOpen\) \{\s*return plainToggle\(gesture, type, event\)",
                                r"onGestureUnbind")),
                ("a plain sentence in flight is not unbound under it", "HotkeyTap `case VK_F12`",
                 lambda: before(gesture_case(src, "VK_F12"), r"if ownClean \{.*?return swallow\(", r"onGestureUnbind")),
                ("F12 never asks for the Return", "HotkeyTap `case VK_F12`",
                 lambda: not has(gesture_case(src, "VK_F12"), r"onBackSubmit|postReturn")),
                ("at rest it is still the unbind", "HotkeyTap `case VK_F12`",
                 lambda: has(gesture_case(src, "VK_F12"), r"onGestureUnbind\?\(\) \}\s*return swallow\(gesture, type, event\)\s*$")),
            ],
        },
        {
            # Victor, 2026-10-07: "the back button moved to the bottom … would open
            # up a very tiny input text right next to the cursor … submitted by
            # hitting enter … inserted into the dictation".
            "row": ("🔽 back", "drag down during a prompt"),
            "does": "open the typing box at the pointer; its text goes into the prompt",
            "checks": [
                ("a prompt on the relay's own engine opens the box, before the unbind",
                 "HotkeyTap `case VK_F12`",
                 lambda: before(gesture_case(src, "VK_F12"),
                                r"if !wisprSentence, ownDictation, ownMicOpen \{.*?onTypeIn\?\(cursor\)",
                                r"onGestureUnbind")),
                ("…and only after the plain sentence's own branches", "HotkeyTap `case VK_F12`",
                 lambda: before(gesture_case(src, "VK_F12"), r"return plainToggle\(", r"onTypeIn")),
            ],
        },
        {
            # Victor, 2026-10-09: "a quick fast mode … that will answer as fast as
            # it can … the key to bind it to. I think forward and left".
            "row": ("🔼 forward", "drag left"),
            "does": "mid-sentence: CANCEL it; at rest: a ⚡ QUICK QUESTION — a prompt to the fast model, answer in the reply pop-up",
            "checks": [
                ("F11 raises the cancel, and only the cancel", "HotkeyTap `case VK_F11`",
                 lambda: has(gesture_case(src, "VK_F11"), r"onLocalCancel\?\(\)") and
                         not has(gesture_case(src, "VK_F11"), r"onForwardRight|onPasteToggle|onCleanToggle")),
                # 2026-11-25: the question opens in `openQuickQuestion(by:)` — 🔼 ← and the DJI
                # Link ×2 (`POST /question/toggle`) share it, and it offers the room's last words.
                ("a cancel comes first; the question only when nothing was cancelled", "AppDelegate `onLocalCancel`",
                 lambda: before(closure(src, "hotkeys.onLocalCancel"),
                                r"if self\.cancelSentenceOrPanel\(.*?\) \{ return \}",
                                r"self\.openQuickQuestion\(by:")
                 and has(function(src, ad, "openQuickQuestion"), r"startDictation\(paste: true, quick: true\)")),
                ("…an answer still coming is dropped before a new question opens", "AppDelegate `onLocalCancel`",
                 lambda: before(closure(src, "hotkeys.onLocalCancel"),
                                r"if QuickAsk\.shared\.cancel\(\) \{.*?return\s*\}", r"self\.openQuickQuestion\(by:")),
                # 2026-11-25: asked inside `settledRoom` — a 🎙️ room window, if one was picked, is
                # the topic (`header` / `framed`); none picked, they are the words and the envelope.
                ("the words go to the quick model before any caret or terminal route", "AppDelegate `deliver`",
                 lambda: before(function(src, ad, "deliver"),
                                r"if quick \{.*?let framed = room\.map \{ \$0\.prompt\(question: line\) \} \?\? line.*?self\.askQuick\(header, prompt: framed",
                                r"if case \.alreadyInserted = result\.delivery")),
                # 2026-10-15: "if I do the gesture for forward … right … on the
                # surface of the little panel, that would follow up a question".
                ("🔼 → at rest over a ⚡ answer asks it a follow-up", "AppDelegate `onForwardRight`",
                 lambda: before(closure(src, "hotkeys.onForwardRight"),
                                r"ReplyPanel\.quickUnderPointer \{\s*return self\.askFollowUp\(\)",
                                r"self\.toggleDictation\(flipsDestination: true\)")),
            ],
        },
        {
            # Victor, 2026-11-24: "să pot să schimb din modul de întrebare în modul
            # de agent, dând … Forward swipe up … Vreau să-mi facă, nu să-mi răspundă".
            "row": ("🔼 forward", "drag up over a ⚡ question"),
            "does": "the question becomes a NEW SESSION's prompt — same recording, the folder menu, no quick answer",
            "checks": [
                ("F8 is not swallowed over a question", "HotkeyTap `questionIgnores`",
                 lambda: not has(src["HotkeyTap.swift"], r"static let questionIgnores: Set<CGKeyCode> = \[[^\]]*0x64")),
                ("mid-sentence 🔼 ↑ converts the sentence to a spawn", "AppDelegate `onGestureSpawn`",
                 lambda: has(src[ad], r"hotkeys\.onGestureSpawn = \{[\s\S]{0,600}?self\.convertDictationToSpawn\(\)")),
                ("the conversion drops the question, so it is not also answered", "AppDelegate `convertDictationToSpawn`",
                 lambda: has(function(src, ad, "convertDictationToSpawn"), r"dropQuestion\(for: \"a new session\"\)")),
            ],
        },
        {
            # Victor, 2026-11-22: "din modul question nu are sens să am ✨ sau
            # prompt bound" — first the hint bar, then ("și-și") the flicks too.
            # 2026-11-24: 🔼 ↑ is back — "Vreau să-mi facă, nu să-mi răspundă".
            "row": ("🔼 forward", "drag right over a ⚡ question"),
            "does": "NOTHING — swallowed, no flash: a question is not turned into the bound terminal's prompt (🔼 → over the ANSWER's pop-up, at rest, still asks the follow-up)",
            "checks": [
                ("the one flick is named once: F10 (F8 left on 2026-11-24)", "HotkeyTap `questionIgnores`",
                 lambda: has(src["HotkeyTap.swift"], r"static let questionIgnores: Set<CGKeyCode> = \[0x6D\]")),
                ("an open question swallows them before any gesture's branch — the bind chord included", "HotkeyTap `handle`",
                 lambda: has(src["HotkeyTap.swift"],
                             r"if Self\.questionIgnores\.contains\(keyCode\), relayQuickOpen \{\s*Log\.info\([^\n]*\)\s*"
                             r"return swallow\([^\n]*\)\s*\}\s*switch keyCode \{")),
                ("the flag is the open question: listening and ⚡", "AppDelegate `syncBorrowedGestures`",
                 lambda: has(function(src, ad, "syncBorrowedGestures"), r"hotkeys\.relayQuickOpen = listening && quickAsk")),
            ],
        },
        {
            # Victor, 2026-10-25: "dacă în timpul întrebării fac … butonul back și
            # swipe la dreapta, se deschidă în loc de dialogul mic inline … Google
            # Search cu … un query extras din ce am spus".
            "row": ("🔽 back", "drag right over a ⚡ question"),
            "does": "END the question and GOOGLE it — a query the quick model makes of it; no reply pop-up",
            "checks": [
                ("F5 over an open question raises the Google, before the plain toggle", "HotkeyTap `case VK_F5`",
                 lambda: before(gesture_case(src, "VK_F5"),
                                r"if relayQuickOpen, ownMicOpen \{.*?onQuickGoogle\?\(\)", r"nothing at rest")),
                ("the app marks the sentence and ends it as 🔼 would", "AppDelegate `onQuickGoogle`",
                 lambda: before(closure(src, "hotkeys.onQuickGoogle"),
                                r"self\.quickGoogle = true", r"self\.endDictation\(\)")),
                ("its words go to Google instead of the reply pop-up", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"),
                             r"if google \{ self\.googleQuestion\(header, prompt: framed, images: pictures\) \}\s*else \{ self\.askQuick\(")),
            ],
        },
        {
            # Victor, 2026-11-11: "dacă în timpul unei întrebări (în modul ask) fac
            # gestul forward-swipe down … să deschidă Google în browser cu un search
            # query succint … și în același timp … continui cu răspunsul tău din
            # training data, apoi research pe net, adversarial".
            "row": ("🔼 forward", "drag down over a ⚡ question"),
            "does": "END the question, GOOGLE it AND answer it — the reply pop-up and its 🌐 + 🧐 checks as ever",
            "checks": [
                ("the flick over a question marks it and ends it, before any kamikaze", "AppDelegate `onGestureKamikaze`",
                 lambda: before(closure(src, "hotkeys.onGestureKamikaze"),
                                r"if wordsComing, self\.quickAsk \{.*?self\.quickGoogleToo = true.*?self\.endDictation\(\)",
                                r"self\.kamikaze\.toggle\(\)")),
                ("its words go to the reply pop-up, with the Google beside", "AppDelegate `deliver`",
                 lambda: has(function(src, ad, "deliver"),
                             r"else \{ self\.askQuick\(header, prompt: framed, images: pictures, followUp: followUp, google: googleToo\) \}")),
            ],
        },
        {
            # Victor, 2026-10-05: "If I do the gesture for back and swipe to the
            # left at any point, this means an Enter." A cancel until then.
            # 2026-10-21: "during a dictation or a prompt … either the Forward
            # button swipe left or the back button swipe left … should do cancel".
            "row": ("🔽 back", "drag left"),
            # 2026-11-13: "vreau back + swipe left … alternativa ChatGPT" — at
            # rest it was ChatGPT's voice conversation; the Return is gone.
            # 2026-12-04: "scoate și scurtătura către ChatGPT" — at rest: nothing, swallowed.
            # 2026-11-21: "curăță butonul de Back cu swipe stânga … fac mereu cancel cu forward swipe stânga".
            # 2026-11-22: "la gestul de back cu swipe stânga în timpul dictării, dacă e dictare
            # bound, doar dacă e bound dictarea, să însemne interrupt".
            "does": "a sentence bound for the terminal open: 🛑 INTERRUPT (again = off); any other microphone open: NOTHING (🔼 ← is the cancel); at rest: NOTHING — never a Return, no ChatGPT",
            "checks": [
                ("F3 at rest does nothing and is swallowed", "HotkeyTap `case VK_F3`",
                 lambda: has(gesture_case(src, "VK_F3"), r"flicked left at rest — nothing\"\)\s*return swallow\(gesture, type, event\)\s*$")
                         and not has(gesture_case(src, "VK_F3"), r"onChatVoice|DispatchQueue\.global")),
                ("…and no longer presses Return", "HotkeyTap `case VK_F3`",
                 lambda: not has(gesture_case(src, "VK_F3"), r"postReturn")),
                ("…but with any microphone open it is swallowed and does nothing", "HotkeyTap `case VK_F3`",
                 lambda: before(gesture_case(src, "VK_F3"),
                                r"if relayPromptOpen \|\| relayPlainOpen \|\| ownMicOpen \|\| backStopsWispr\s*\|\| wisprMicIsOpen\?\(\) == true \{.*?return swallow",
                                r"flicked left at rest — nothing") and not has(gesture_case(src, "VK_F3"), r"onBackCancel")),
                ("…except over a sentence bound for the terminal: 🛑 interrupt, inside the microphone-open branch", "HotkeyTap `case VK_F3`",
                 lambda: before(gesture_case(src, "VK_F3"),
                                r"if relayPromptOpen \|\| relayPlainOpen \|\| ownMicOpen \|\| backStopsWispr",
                                r"InterruptGate\.flick\(boundOpen: relayBoundOpen, ownDictation: ownDictation,\s*quick: relayQuickOpen\) == \.interrupt \{.*?onInterruptToggle\?\(\) \}\s*return swallow")
                         and before(gesture_case(src, "VK_F3"), r"onInterruptToggle\?\(\)", r"nothing \(🔼 ← cancels\)")),
                ("only a bound sentence is one: not a ⚡ question, a new session, the caret, a plain dictation", "InterruptGate `bound`",
                 lambda: has(src["InterruptGate.swift"],
                             r"listening && isBound && !quick && !spawn && !caret && !plainAtCaret")),
                ("the tap is told by the app, which drops the mark when the sentence leaves the terminal", "AppDelegate `syncBorrowedGestures`",
                 lambda: has(src["AppDelegate.swift"], r"hotkeys\.relayBoundOpen = boundSentenceOpen") and has(src["AppDelegate.swift"], r"if listening, interrupt, !boundSentenceOpen \{\s*interrupt = false")),
                ("…not 🔼 ←'s, which asks a ⚡ question at rest", "HotkeyTap `case VK_F3`",
                 lambda: not has(gesture_case(src, "VK_F3"), r"onLocalCancel")),
                ("the back cancel cancels, else nothing — never a question, a Return or ChatGPT", "AppDelegate `onBackCancel`",
                 lambda: has(closure(src, "hotkeys.onBackCancel"), r"if self\.cancelSentenceOrPanel\(.*?\) \{ return \}")
                         and not has(closure(src, "hotkeys.onBackCancel"), r"startDictation|quick|postReturn|ChatGPTVoice")),
                ("the ChatGPT shortcut is gone from the app", "no `ChatGPTVoice`, no `onChatVoice`",
                 lambda: "ChatGPTVoice.swift" not in src and not has(src["AppDelegate.swift"], r"onChatVoice|ChatGPTVoice\.")
                         and not has(src["HotkeyTap.swift"], r"onChatVoice")),
            ],
        },
        {
            "row": ("🔽 back", "plain dictation, any moment"),
            "does": "NO screenshot — not at the start, not during, not at the end",
            "checks": [
                ("no context shot at the start", "AppDelegate `dictationBegan`",
                 lambda: has(function(src, ad, "dictationBegan"), r"if !cleanSentence, caretPrompt")),
                ("captureContext refuses while a clean sentence is open", "AppDelegate `captureContext`",
                 lambda: has(function(src, ad, "captureContext"), r"if hotkeys\.cleanSentenceOpen \{.*?return")),
                ("the ⌃⌥P shutter refuses too", "AppDelegate `plusOneShot`",
                 lambda: has(function(src, ad, "plusOneShot"), r"if refusesAttachment\(.*?\) \{ return \}")),
                ("…through the one door every attachment asks", "AppDelegate `refusesAttachment`",
                 lambda: has(function(src, ad, "refusesAttachment"), r"guard hotkeys\.cleanSentenceOpen else \{ return false \}")),
                # 2026-10-08: plain words attach nothing at all, not only pictures.
                ("no crop: the wheel drag does not arm", "HotkeyTap `areaDrag`",
                 lambda: has(src["HotkeyTap.swift"], r"guard dictating, bare, !promptHeld, !leftIsHeld, !rightIsHeld else \{ return false \}\s*(//[^\n]*\s*)*guard !cleanSentenceOpen else \{\s*(//[^\n]*\s*)*plainWheelAnchorCG = event\.location\s*return false\s*\}")),
                ("…but its drag says how to get a prompt (2026-10-22)", "HotkeyTap `areaDrag` / AppDelegate `warnPlain`",
                 lambda: has(src["HotkeyTap.swift"], r"onPlainRefused\?\(\"✂️ the area crop\"\)")
                         and has(function(src, ad, "refusesAttachment"), r"if warn \{ warnPlain\(what\) \}")),
                ("…nor does the area shot", "AppDelegate `areaShot`",
                 lambda: has(function(src, ad, "areaShot"), r"refusesAttachment\(")),
                ("no highlight, no film, no typing box", "AppDelegate `fileSelection` / `startFilm` / `openTypeIn`",
                 lambda: all(has(function(src, ad, f), r"refusesAttachment\(")
                             for f in ("fileSelection", "startFilm", "openTypeIn"))),
                ("the highlight watcher rides `attachable`, not `live`", "AppDelegate `syncBorrowedGestures`",
                 lambda: all(has(function(src, ad, "syncBorrowedGestures"), p)
                             for p in (r"let attachable = live && !hotkeys\.cleanSentenceOpen",
                                       r"syncSelectionWatch\(attachable[ )]"))),
                ("🔼 → / 🔼 ↑ turn it into a prompt: the tap is told", "AppDelegate `syncBorrowedGestures`",
                 lambda: before(function(src, ad, "syncBorrowedGestures"),
                                r"hotkeys\.relayPromptOpen = listening && !plainToTheHand",
                                r"let attachable")),
                ("…but the auto-bind over a Claude Code tab keeps it plain to the hand (2026-10-28)",
                 "AppDelegate `plainToTheHand` / `bindClaudeInFront`",
                 lambda: has(src["AppDelegate.swift"],
                             r"var plainToTheHand: Bool \{ cleanSentence && \(!cleanRedirected \|\| cleanAutoBound\) \}")
                 and has(function(src, ad, "bindClaudeInFront"),
                         r"self\.aimAtBoundTerminal\(\)\s*self\.cleanAutoBound = true\s*self\.syncBorrowedGestures\(\)")
                 and has(function(src, ad, "retarget"), r"cleanAutoBound = false")),
                ("…and a prompt is no longer clean to the tap", "HotkeyTap `cleanSentenceOpen`",
                 lambda: has(src["HotkeyTap.swift"], r"var cleanSentenceOpen: Bool \{.*?return !prompt && \(own \|\| plain \|\| backStopsWispr\)")),
                ("once attached, 🔼 → back to the caret stays a prompt", "AppDelegate `aimAtCaret`",
                 lambda: has(function(src, ad, "aimAtCaret"),
                             r"if hasAttachments \{.*?cleanSentence = false.*?caretPrompt = true.*?\} else \{\s*cleanRedirected = false")),
                ("…whichever engine hears it (Wispr's arm, or the relay's own clean sentence)",
                 "HotkeyTap `cleanSentenceOpen`",
                 lambda: has(src["HotkeyTap.swift"],
                             r"var cleanSentenceOpen: Bool \{.*?ownDictationFlag && ownCleanSentenceFlag.*?relayPlainOpenFlag.*?own \|\| plain \|\| backStopsWispr")),
                ("no highlight probe either", "AppDelegate `dictationBegan`",
                 lambda: has(function(src, ad, "dictationBegan"), r"if !cleanSentence \{ probeRecentSelection\(\) \}")),
            ],
        },
        {
            # Q10 (2026-09-26): IntelliJ's Step Into / Resume are bare F7 / F9.
            "row": ("⌨️ fn+F7/F9", "keyboard, not a button"),
            "does": "halo style −1/+1 only with the fn key down; bare F7/F9 pass to the front app",
            "checks": [
                ("the halo-step branch requires the tracked fn key", "HotkeyTap `onHaloStep` branch",
                 lambda: has(_strip_comments(src["HotkeyTap.swift"]),
                             r"if \(keyCode == VK_F7 \|\| keyCode == VK_F9\) && \(fnKeyHeld != cmd\) &&[^\n]*\{.*?onHaloStep\?\(step\)")),
                ("fnKeyHeld follows the fn key's own flagsChanged (keycode 63)", "HotkeyTap `.flagsChanged`",
                 lambda: has(_strip_comments(src["HotkeyTap.swift"]),
                             r"== VK_FUNCTION \{\s*fnKeyHeld = event\.flags\.contains\(\.maskSecondaryFn\)")),
            ],
        },
        {
            # Victor, 2026-09-28: "a local fallback that I can access during the
            # dictation, at any point, through a key combination displayed in the
            # tooltip". ⌘⌃L is Victor Mac' calendar, ⌘⌃W Wispr Flow's paste.
            "row": ("⌨️ ⌘⌃X", "keyboard, while recording or waiting"),
            "does": "the take goes to the local model now (via local-forced); idle: a flash; always swallowed",
            "checks": [
                ("⌘⌃X is swallowed, autorepeat included, and raises onLocalNow", "HotkeyTap keyDown branch",
                 lambda: has(_strip_comments(src["HotkeyTap.swift"]),
                             r"if keyCode == VK_X && cmd && ctrl && !opt \{\s*if event\.getIntegerValueField\(\.keyboardEventAutorepeat\) != 0 \{ return swallow\(.*?onLocalNow\?\(\).*?return swallow\(")),
                ("it is one of the app's own chords while frozen", "HotkeyTap `isOwnChordWhileFrozen`",
                 lambda: has(function(src, "HotkeyTap.swift", "isOwnChordWhileFrozen"), r"code == VK_X")),
                ("onLocalNow runs transcribeLocallyNow", "AppDelegate `hotkeys.onLocalNow`",
                 lambda: has(_strip_comments(src[ad]), r"hotkeys\.onLocalNow = \{[^\n]*transcribeLocallyNow\(")),
                ("…which hands the take to the local model, or flashes at rest", "AppDelegate `transcribeLocallyNow`",
                 lambda: has(function(src, ad, "transcribeLocallyNow"),
                             r"guard a\.available else \{.*?Nothing to transcribe locally.*?source\.handToLocal\(\)")),
                ("the local model's answer says local-forced", "AppDelegate `transcribeLocally`",
                 lambda: has(function(src, ad, "transcribeLocally"), r'via: forced \? \(byClock \? "local-auto" : "local-forced"\)')),
            ],
        },
    ]


# ── Running ────────────────────────────────────────────────────────────────

def load() -> dict:
    return {name: (SOURCES / name).read_text() for name in FILES}


def run(src: dict, quiet: bool = False) -> tuple[int, list[str]]:
    failures: list[str] = []
    for row in spec(src):
        button, gesture = row["row"]
        for what, where, check in row["checks"]:
            try:
                ok = check()
            except ParseError as e:
                if not quiet:
                    print(f"✗ parser: {e}")
                return 2, [str(e)]
            if not ok:
                failures.append(f"{button} {gesture} — {what}  (edit: {where})")
        if not quiet:
            print(f"{'✓' if not any(f.startswith(f'{button} {gesture} ') for f in failures) else '✗'} "
                  f"{button:10} {gesture:38} → {row['does']}")
    return (1 if failures else 0), failures


def main(argv: list[str]) -> int:
    if "--self-test" in argv:
        return self_test()
    code, failures = run(load())
    if failures:
        print("\nThe gesture spec (2026-09-23, back button swapped back 2026-09-28, bare click plain 2026-10-05, 🔽 ← Return 2026-10-05, a plain dictation = cancel + stop with Return, 🔽 → nothing at rest 2026-11-22) no longer holds:")
        for f in failures:
            print(f"  ✗ {f}")
    return code


# Each mutation is one rule broken the way it is most likely to break: the
# previous behaviour coming back.
MUTATIONS = [
    ("forward click back to the old caret envelope", "AppDelegate.swift",
     "caretLine(words: result.text, full: prompt)", "caretLine(words: result.text)"),
    ("forward click skips the context shot again", "AppDelegate.swift",
     "if !cleanSentence, caretPrompt || (!pasteMode && (isBound || spawnPending)) {",
     "if !pasteMode, isBound || spawnPending {"),
    ("forward click goes to the bound terminal", "HotkeyTap.swift",
     "a dictation at the caret\")\n                DispatchQueue.global().async { [weak self] in self?.onPasteToggle?() }",
     "a dictation at the caret\")\n                DispatchQueue.global().async { [weak self] in self?.onLocalToggle?() }"),
    ("🔼 → stops a bound sentence again (before 2026-10-05)", "BoundPromptGate.swift",
     "if gesture, !spawn, !pickInFlight { return .toCaret }", "if false { return .toCaret }"),
    ("a bound prompt starts with nothing bound again (before 2026-11-22)", "BoundPromptGate.swift",
     "return bindInFlight ? .bank : .refuse", "return .open"),
    ("🔼 → flips a caret sentence to a terminal that is not bound (before 2026-11-22)", "BoundPromptGate.swift",
     "return bound ? .toBound : (gesture ? .stay : .end)", "return .toBound"),
    ("⌘⌃D flips the destination too, losing its stop", "AppDelegate.swift",
     "if self.toggleCoalescedByStall() { return }\n                self.toggleDictation()\n",
     "if self.toggleCoalescedByStall() { return }\n                self.toggleDictation(flipsDestination: true)\n"),
    ("Enter pressed without the Claude Code session check", "TerminalBinding.swift",
     "return publishedDirectory(onTTY: (tty as NSString).lastPathComponent) != nil", "return true"),
    ("plain text follows the binding again", "AppDelegate.swift",
     "if pasteMode || clean { latchedAtCaret = true }", "if pasteMode { latchedAtCaret = true }"),
    ("plain text carries the attachments", "AppDelegate.swift",
     "clean ? cleanLine(words: result.text)", "clean ? caretLine(words: result.text)"),
    ("plain dictation takes a ⌃⌥P picture", "AppDelegate.swift",
     "        if refusesAttachment(\"📸 the shutter\") { return }", ""),
    ("plain dictation attaches a highlight (2026-10-08)", "AppDelegate.swift",
     "        if refusesAttachment(\"👁 the highlight\", warn: false) { return }", ""),
    ("a plain sentence turned prompt still refuses pictures (2026-10-08)", "HotkeyTap.swift",
     "return !prompt && (own || plain || backStopsWispr)", "return own || plain || backStopsWispr"),
    ("a plain Wispr sentence whose arm expired takes pictures again (2026-10-08)", "HotkeyTap.swift",
     "return !prompt && (own || plain || backStopsWispr)", "return !prompt && (own || backStopsWispr)"),
    ("back to the caret drops the attachments with the envelope (2026-10-08)", "AppDelegate.swift",
     "            if hasAttachments {", "            if false {"),
    ("back click is a shutter before it is a stop", "HotkeyTap.swift",
     "if !wisprSentence, !ownClean, dictating, ownDictation {", "if dictating, ownDictation {"),
    ("the back click stops a plain sentence without its Return", "HotkeyTap.swift",
     "                    setWisprArm(0)\n                    DispatchQueue.global().async { [weak self] in self?.onBackSubmit?() }",
     "                    setWisprArm(0)"),
    ("a plain dictation answers every flick again (before 2026-11-22)", "HotkeyTap.swift",
     "if Self.plainIgnores.contains(keyCode), cleanSentenceOpen {", "if false {"),
    ("🔼 → / 🔼 ↑ redirect a ⚡ question again (before 2026-11-22)", "HotkeyTap.swift",
     "if Self.questionIgnores.contains(keyCode), relayQuickOpen {", "if false {"),
    ("🔼 ↑ does nothing over a ⚡ question again (2026-11-22 → 11-24)", "HotkeyTap.swift",
     "static let questionIgnores: Set<CGKeyCode> = [0x6D]", "static let questionIgnores: Set<CGKeyCode> = [0x6D, 0x64]"),
    ("kamikaze works over a plain dictation again (before 2026-11-22)", "HotkeyTap.swift",
     "[0x6D, 0x64, 0x65, 0x60, 0x63, 0x76, 0x6F]", "[0x6D, 0x64, 0x60, 0x63, 0x76, 0x6F]"),
    ("🔽 → starts the plain dictation at rest again (before 2026-11-22)", "HotkeyTap.swift",
     "                return swallow(\"\\(gesture) — nothing at rest\", type, event)",
     "                return plainToggle(gesture, type, event)"),
    ("right ⌘ ×2 stops a plain sentence without its Return (2026-10-07 → 11-22)", "HotkeyTap.swift",
     "                if ownClean { self?.onBackSubmit?() }\n", ""),
    ("🔼 stops a plain sentence without its Return (before 2026-11-22)", "AppDelegate.swift",
     "        if cleanSentence, !cleanRedirected { submitAfterClean = true }\n", ""),
    ("a plain dictation gathers copies again (2026-10-22 → 11-22)", "AppDelegate.swift",
     "syncClipboardWatch(attachable && ", "syncClipboardWatch(live && "),
    ("🔽 ↓ unbinds mid plain dictation (before 2026-10-07)", "HotkeyTap.swift",
     "                if wisprSentence || (ownClean && ownMicOpen) {\n                    return plainToggle(gesture, type, event)\n                }\n",
     ""),
    ("the toggle presses Return at the start", "HotkeyTap.swift",
     "            setWisprArm(CACurrentMediaTime())\n            Self.postWisprHandsFree()\n",
     "            setWisprArm(CACurrentMediaTime())\n            Self.postReturn()\n            Self.postWisprHandsFree()\n"),
    ("the bare back click is Return at rest again (the 09-28 mapping)", "HotkeyTap.swift",
     "                    refuseBackClick()\n                    return swallow(gesture, type, event)\n                }\n                return plainToggle(gesture, type, event)",
     "                    refuseBackClick()\n                    return swallow(gesture, type, event)\n                }\n                Self.postReturn()\n                return swallow(gesture, type, event)"),
    ("a prompt in flight starts a plain dictation instead of the refusal", "HotkeyTap.swift",
     "                if ownDictation {\n                    refuseBackClick()\n                    return swallow(gesture, type, event)\n                }\n                return plainToggle(gesture, type, event)",
     "                return plainToggle(gesture, type, event)"),
    ("🔽 → stops a plain sentence it opened a moment ago", "HotkeyTap.swift",
     "if wisprSentence || ownClean, f5Now - lastPlainStartAt < Self.gestureStopDwellSeconds {",
     "if false {"),
    # The pair's watch left the tap on 2026-10-23; the two mutations that broke it (W1's own-post
    # guard, the pair never reaching onCleanHold) had nothing left to mutate. Its return is the break now.
    ("a held key dictates again: the tap raises onCleanHold (before 2026-10-23)", "HotkeyTap.swift",
     "    var onCleanHold: ((CleanHold) -> Void)?",
     "    var onCleanHold: ((CleanHold) -> Void)?\n    func heldPair(_ down: Bool) { onCleanHold?(down ? .press : .release) }"),
    ("an unclaimed Wispr ⌘V is rescued again", "WisprFlowSource.swift",
     "                Log.info(\"🛡️ ⌘V from \\(process) with no capture open and no relay sentence to compare its row with — nothing delivered\")",
     "            rescueFromRow(after: process)"),
    ("plain dictation gets the kamikaze word", "AppDelegate.swift",
     "if clean || quick { kamikaze = false }", "if quick { kamikaze = false }"),
    ("🔼 ↓ over a ⚡ question is a kamikaze again (before 2026-11-11)", "AppDelegate.swift",
     "                if wordsComing, self.quickAsk {", "                if false {"),
    ("⌘⌃X passes to the front app on autorepeat (acted on twice)", "HotkeyTap.swift",
     "if event.getIntegerValueField(.keyboardEventAutorepeat) != 0 { return swallow(\"⌘⌃X (autorepeat)\", type, event) }", ""),
    ("⌘⌃X stops the take the ordinary way (the cloud still gets it)", "AppDelegate.swift",
     "        guard source.handToLocal() else {", "        guard { endDictation(); return true }() else {"),
    # 🔽 ← as it is since 2026-12-04 (nothing at rest) and 2026-11-21 (nothing mid-sentence): each
    # thing it once did, put back, must fail.
    ("🔽 ← cancels at rest, as 🔼 ← (before 2026-10-05)", "HotkeyTap.swift",
     "                Log.info(\"🔽 ← back button flicked left at rest — nothing\")\n",
     "                Log.info(\"🔽 ← back button flicked left at rest — nothing\")\n                DispatchQueue.global().async { [weak self] in self?.onLocalCancel?() }\n"),
    ("🔽 ← is the Return at rest again (2026-10-05 → 11-13)", "HotkeyTap.swift",
     "                Log.info(\"🔽 ← back button flicked left at rest — nothing\")\n",
     "                Log.info(\"🔽 ← back button flicked left at rest — nothing\")\n                Self.postReturn()\n"),
    ("🔽 ← opens ChatGPT's voice at rest again (2026-11-13 → 12-04)", "HotkeyTap.swift",
     "                Log.info(\"🔽 ← back button flicked left at rest — nothing\")\n",
     "                Log.info(\"🔽 ← back button flicked left at rest — nothing\")\n                DispatchQueue.global().async { [weak self] in self?.onChatVoice?() }\n"),
    ("🔽 ← cancels mid-sentence again (2026-10-21 → 11-21)", "HotkeyTap.swift",
     "                    Log.info(\"🔽 ← back button flicked left with a microphone open — nothing (🔼 ← cancels)\")\n",
     "                    Log.info(\"🔽 ← back button flicked left with a microphone open — nothing (🔼 ← cancels)\")\n                    DispatchQueue.global().async { [weak self] in self?.onBackCancel?() }\n"),
    ("bare F7/F9 swallowed for the halo again (Q10)", "HotkeyTap.swift",
     "(keyCode == VK_F7 || keyCode == VK_F9) && (fnKeyHeld != cmd) && ", "(keyCode == VK_F7 || keyCode == VK_F9) && "),
]


def self_test() -> int:
    base = load()
    code, failures = run(base, quiet=True)
    if code != 0:
        print("self-test FAILED — the tree itself does not pass, so a mutation proves nothing:")
        for f in failures:
            print(f"  ✗ {f}")
        return 1
    missed = []
    for name, file, old, new in MUTATIONS:
        if old not in base[file]:
            print(f"self-test FAILED — mutation '{name}' no longer applies (text not found in {file})")
            return 1
        src = dict(base)
        src[file] = base[file].replace(old, new, 1)
        code, _ = run(src, quiet=True)
        print(f"{'✓' if code != 0 else '✗'} caught: {name}")
        if code == 0:
            missed.append(name)
    # **The mapping this spec was rewritten against must fail it** (2026-09-28):
    # the tap as it stood before the swap back — 🔽 the plain toggle, 🔽 → only
    # Return (268b111, 2026-09-23) — read out of git, the whole file, not a
    # one-line mutation.
    for commit, label in OLD_MAPPINGS:
        old = old_mapping_tap(commit)
        if old is None:
            print(f"self-test FAILED — cannot read HotkeyTap.swift at {commit} from git")
            return 1
        src = dict(base)
        src["HotkeyTap.swift"] = old
        code, _ = run(src, quiet=True)
        print(f"{'✓' if code != 0 else '✗'} caught: {label} ({commit})")
        if code == 0:
            missed.append(label)
    if missed:
        print(f"self-test FAILED — {len(missed)} mutation(s) not caught")
        return 1
    print(f"self-test ok — all {len(MUTATIONS)} broken rules and the {len(OLD_MAPPINGS)} old mappings are caught")
    return 0


# The last commit whose HotkeyTap still had each superseded mapping.
OLD_MAPPINGS = [
    ("c8d918b", "the 2026-09-23 mapping: 🔽 = plain toggle, 🔽 → = Return"),
    ("6efad93", "the 2026-09-28 mapping: 🔽 at rest = Return"),
    ("9b2aa72", "the 2026-10-05 mapping: 🔽 →'s stop presses Return, 🔽 ↓ unbinds mid-sentence"),
]


def old_mapping_tap(commit: str) -> str | None:
    import subprocess
    root = SOURCES.parent.parent
    try:
        return subprocess.run(["git", "-C", str(root), "show", f"{commit}:Sources/WalkieTalkie/HotkeyTap.swift"],
                              capture_output=True, text=True, check=True).stdout
    except (subprocess.CalledProcessError, FileNotFoundError):
        return None


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
