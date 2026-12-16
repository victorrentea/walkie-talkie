---
paths:
  - "Sources/WalkieTalkie/Transcriber.swift"
  - "Sources/WalkieTalkie/MicRecorder.swift"
  - "Sources/WalkieTalkie/DecodeRate.swift"
  - "Sources/WalkieTalkie/InputDevice.swift"
  - "Sources/WalkieTalkie/VoiceCorpus.swift"
  - "helpers/**"
  - "evals/**"
---

# Whisper, the microphone and the voice corpus

Rules for the local recogniser (`LocalWhisper` + `helpers/whisper_helper.py`), the decode-time
estimate, the input device, the level meter and the corpus that every dictation is filed in.
Full history and reasoning: docs/journal.md — see the sections named after each rule below.

## The local recogniser

- **The local model is one of the Engine rows** (ElevenLabs is the default — `dictation-source.md`).
  It records through `MicRecorder` and transcribes with `mlx_whisper` (`pip install mlx-whisper`)
  plus `ffmpeg`; the default weights are `mlx-community/whisper-large-v3-turbo`, overridable with
  `RELAY_WHISPER_MODEL`. → journal: *The recogniser*
- **Which weights is a pick in the Engine list since 2026-10-03** (`WhisperModels`): the published
  turbo (default) or any folder under `~/.walkie-talkie/models/` with `config.json` +
  `weights.safetensors` — first `whisper-turbo-victor`, the LoRA on his 3,086 Wispr-labelled clips
  (held-out WER 20.4 → 15.3 %). Titles/tooltips come from the folder's `model-card.json` only (names since 2026-10-21: `Local Turbo` / `Local Turbo LoRA` / `Local Large LoRA`).
  `UserDefaults` `localWhisperModel` → `RELAY_WHISPER_MODEL` in `helperEnvironment` at each spawn
  (stored pick > env > original). A pick with the helper up replaces it via
  `AppDelegate.applyWhisperModelWhenIdle` — waits while `restartBlockers` is non-empty or it is
  loading. `LocalWhisper.stop()` clears `ready` synchronously: before that `restartHelper()` only
  ever stopped (its `bringUpModel` saw `ready` still true).
- **The card is the tooltip's only source, structured since 2026-10-21** (`WhisperModels.Card`): flat
  `name`, `tagline`, `recommended`, `base`, `params`, `layers`, `data`, `cost_usd`, `trained`, plus
  `lora{rank,on,trainable,epochs,lr}`, `wer{before,after,ro[],en[],vocab_recall[],held_out,before_is}`,
  `speed{mac,s_per_10s,s_per_min,x_audio,source}` (10 s / 1 min derived from `x_audio` when the medians
  are missing), `training{machine,usd_per_hour,rented_min,train_min,session,buy,buy_source}`; every field
  but `name` optional, old flat cards still render. The published Turbo's card is
  `models/whisper-large-v3-turbo.model-card.json` (built-in `builtInOriginal` when absent). **Speeds are
  measured, not quoted:** `decode-rate.jsonl` does not record the model, so each warm `whisper-local`
  decode is attributed to the last `local model ready — <path>` in `relay.log` (EEST → UTC), median of
  5–15 s takes (`10 s`) and 50–90 s takes (`1 min`) — on 2026-10-21: Turbo 0.9 / 3.0 s (23 Sep–3 Oct),
  Turbo LoRA 1.2 / 2.8 s (3–20 Oct), Large LoRA 2.4 / 5.2 s (20–21 Oct), M1 Max 64 GB. Training: Runpod
  H100 SXM 80 GB at $3.49/h (`voice-distill/train/CLOUD.md`), $3.60 ⇒ ≈ 62 min for all four variants;
  GPU time per model from `voice-distill/runs/gpu/lora-*.log` `train_runtime` (Turbo 10.8, Large 8.4 min).
  Originals of the cards: `model-card.json.bak-2026-10-21`.
- **Word timings on request, starts snapped to the voice** (2026-10-04, for the screenshot markers —
  `dictation-source.md`, *Markers*). `{"wav", "words": true}` → `word_timestamps=True` + OpenAI's six
  large-v3-turbo alignment heads (mlx_whisper reads none from the folder; default = all 40 of the last
  two layers, measured no better) → `words[{text,start,end}]`. **+45 % decode time** (60 `-11l` clips,
  952 s audio, words off 70.7 s vs on 102.4 s, same process alternating; text identical 59/60), so the
  relay asks only when a cue is pending (`LocalWhisperSource.wantsWordTimings`). **Whisper starts the
  word after a pause in the pause** (median 620 ms before the voice): `helpers/word_onsets.py` moves a
  start that is silent, or a ≤ 240 ms voiced stub + ≥ 200 ms silence, to the next voice onset (20 ms
  RMS, floor p10 + 12 dB). A press mid-pause landed in that pause **45.7 % → 88.6 %** (35 real pauses,
  truth = the clip cut there and both halves decoded alone). `evals/local-word-timing/`.
- **Large-v3 has its own ten alignment heads** (2026-10-21, `LARGE_V3_ALIGNMENT_HEADS`, applied for a
  32 × 20 decoder with 128 mels). Without them `whisper-large-victor` fell back to mlx's 320 heads: the
  18:22:54 take's last 69 words came back at one instant (139.48 s, zero length), the 📸 went to the
  end, and the DTW's seek re-read the opening sentence four times. With them, through the helper: 367
  words, speech to 164.3 s, the press at *"as you can see here, to [📸1]"*. `ShotMarker.place` also
  refuses timings with ≥ 6 words stopped on one instant (footer `at m:ss` instead).
- **Never reintroduce the Wispr Flow database path.** Until 2026-08-29 the relay watched Wispr Flow's
  `flow.sqlite`, transcribed the WAV blob it found there, swallowed Wispr's own paste and fell back to
  Wispr's text. All of it went whole: `WisprWatcher.swift`, `FlowDB.swift`, `DictationMonitor.swift`,
  the `TranscriptionEngine` setting, `HotkeyTap.blockInjection`, and the `POST /test/corpus` and
  `POST /test/transcript` routes (today's `POST /engine` is the Engine picker, a different route).
  If a fallback recogniser is ever wanted, it
  is a second *local* model, not another app's database. → journal: *The recogniser*
- **`WisprWatch` is not that rule coming back** (2026-09-11). It reads no word, file or transcript —
  one CoreAudio boolean about a pid, so the halo can be up while Wispr Flow is listening. The rule
  above is about a *recogniser*; this is the orange dot. → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*
- **`MicRecorder.startMetering()` is `start(to: nil)` — the microphone open for a level and nothing
  else.** Same device, converter, tap and 16 kHz mono int16 the meter was fitted on, and no
  `AVAudioFile`: `append` writes only `if let file`, `stopMetering` discards. Nothing reaches the
  corpus, the model or the outbox, and it exists for exactly one caller — the halo, during a Wispr
  Flow dictation. Two clients on one input device is ordinary on macOS; Wispr's audio is untouched.
  → journal: *The ring covers Wispr Flow's dictations too (2026-09-11)*
- **A daemon, not a subprocess per dictation — measured.** Importing `mlx_whisper` costs 7.4 s and
  the first transcription another 2.8 s for the weights, against 1.3 s once warm; shelling out each
  time would put ten seconds between the end of a sentence and the agent seeing it.
  `whisper_helper.py` starts once, warms up on a second of silence, answers one JSON line per request
  at ~0.1× the audio's duration. → journal: *The recogniser*
- **Loaded at launch, released when the session ends** (2026-09-06). `applicationDidFinishLaunching`
  calls `startWhisper`; the relay is a login item, so the ten seconds are free at launch instead of
  charged to the first sentence of the day. Resident cost: relay 56 MB, helper 2.5 GB once a
  transcription has run. → journal: *The recogniser*
- **Keep the two gesture call sites; `startWhisper` is idempotent.** ⌘⌃B binding a terminal and a
  wheel hold on a model that is not up still call it — they are what retries a launch load that
  failed (no `mlx_whisper`, most likely) instead of leaving the relay deaf until restart.
  `RELAY_SHOOT` is excluded: that run draws the state pages and quits. → journal: *The recogniser*
- **A cold model never delays the microphone** (2026-09-26, Victor: *"eu nu trebuie să am nicio
  întârziere vizibilă în vorbă … le bufferizezi tu"*). `LocalWhisperSource.start` records whether or
  not `ready` (`bringUpModel()` beside it; `recordsOwnAudio` is true), and at the stop the WAV waits
  for the weights (`whenModelUp`: polled, 90 s, one retry of a failed load, phase
  `transcribing("loading the model")`, chip `Transcribing...`), then decodes; a cancel in the wait
  disowns it like a decode. The banked gesture (`recordWhenModelReady` → `recordWhenSourceReady`,
  `bringUpSource`, the `resumed:` start) is gone: it could not be cancelled (TG3, TL22), survived
  an engine switch (TG41) and lost the back click's `clean` (TG4). A load started by a bind still
  opens no microphone. → journal: *Fixes to the test plan's findings, batch 3*
- **The helper's death and its budgets are real** (2026-09-26). `LocalWhisper.ready` sits under
  `pidLock` and a `Process.terminationHandler` clears it the moment the helper dies, so `/engine`
  never says `ready` about a dead pid (TL7). `readLine` waits with `poll(2)` for the time left:
  **180 s** for the hello, **300 s** for a decode; past it the helper is SIGKILLed and `markDead`
  (a late reply would answer the next request), the sentence ends `.failed(audio:)` for *Recover*
  and a new helper is brought up (TL5, TL31). `POST /test/local-fallback` waits off the listener's
  queue. → journal: *Fixes to the test plan's findings, batch 3*
- **The load shows as ⏳ in the menu bar only** (`⏳🤖`, `<model> — loading…` in its menu); nothing
  on the chip. `AppDelegate.setEngineLoading` is a one-liner into `StatusItem`. → journal: *The recogniser*
- **`GET /engine` reports which model is loaded and whether it is ready** — enough for a test to
  wait out a load. `POST /test/dictation` enters *below* the recogniser with a fabricated string, so
  it says nothing about it. → journal: *The recogniser*

## The local model queues sentences and decodes long takes while he speaks (2026-10-21)

Victor: *"the ability to record immediately another [prompt] even though you are currently
transcribing the old snippet"* and *"if I'm exceeding … ten seconds of speech, start looking for
places in the WAV that don't seem to have me talking … chop the audio … feed already that part … to
the local model … don't feed too small chunks either"*.

- **Takes, like ElevenLabs' (Q12)**: `LocalWhisperSource.queuesSentences` (`WT_LOCAL_QUEUE=0` off),
  `take` / `answeringTake` / `unanswered` / `jobs[take]`, `cancelTake`. A `Job` lives from `start()`
  to its answer; the helper is serial, so take 2's chunks queue behind take 1's tail. The relay's
  Q12 rules (max 2 in flight, delivered in order) apply unchanged — `queueRefusal` reads only the flag.
- **Chunks** (`WT_LOCAL_CHUNKS=0` off): a 0.5 s main-queue tick while recording asks the pure
  `ChunkPlanner.cut` (tests: `ChunkPlannerTests`) — from `trigger` 10 s after the last cut, the
  **longest** pause ≥ 0.9 s (≥ 0.3 s past 28 s) whose middle is ≥ 8 s after it, with ≥ 2 s voiced
  before it, cut in its middle (0.4 s into one still going). The chunk is `MicRecorder.takeSlice`
  (the in-memory take, same ruler as the WAV) sent as `{"pcm"}`, **words only with a cue waiting**,
  like a whole take. At the stop the tail is sliced **on `audioQueue`, right after `meter.stop()`** (a
  next take's `start` resets `take`), sent with the chunks' agreed `language` (the helper skips its LID
  pass, −0.56 s), dropped under 0.1 s voiced (two hops; c5dc9e8). `join`: texts with one space, words moved by each
  chunk's start — a chunk decoded without them stands as one word over its span; kept only if they
  spell the text —, worst logprob, worst cr, the longest chunk's language (`ChunkJoinTests`).
- **Measured, `evals/chunked-decode/`** (40 takes > 25 s, Large LoRA, Wispr's raw text as reference):
  8 s / 0.9 s → WER **12.7 % chunked vs 13.1 % whole** (12.6 % with the previous chunk as prompt
  context, which the app does not send; noise ±1.5 pt), mean wait after the stop
  **3.86 → 2.35 s**; 6 s / 0.6 s cost +0.9 pt, 4 s chunks or 0.4 s gaps +1.5…2.1 pt. **Word timings on
  every chunk cost +5 pt** (13.1 → 18.2 %): mlx_whisper seeks past the last word and decodes the
  leftover silence as a new window, inventing *"La revedere!"* (82 of 119 chunks). With timings on, a
  ≤ 30 s clip's **later-window segment is kept only with ≥ 1 s of voice in its span, counted from
  0.3 s after the first window's last word, over the later window as a whole** (`first_window_only` + `_voice_meter`; waves 9–11 —
  0.25 s kept 7 of 28 invented Large-LoRA tails, which read 0.26–0.38 s through an early DTW end, and
  turbo's "Muzica" over room noise, 0.90 s). The first version dropped every `seek > 0`
  segment and lost real words: when the first window ends mid-segment (the 224-token cap on fast speech)
  mlx_whisper re-decodes them only in window 2 (`14-44-20-b0bb7123.wav`, last sentence gone). Proof both
  ways: `evals/chunked-decode/later_window_check.py <model>` — turbo keeps that sentence (1.86 s voiced)
  and drops "Muzica" (0.90 s), the Large LoRA's *"Thank you."* over appended silence is dropped, and 28/28
  of its invented chunk-edge tails. A real remainder under ~1 s of voice is still lost — the price.
- **Never a lost sentence for a speed-up**: a chunk with no answer, a tail no longer in memory
  (> 120 s since the last cut) or a marker spliced into the WAV (`markersInAudio`) → the whole WAV is
  decoded as before. The corpus and Recover always get the whole WAV.
- **Adversarial review, 2026-10-22** (three reviewers: gestures, audio rulers, threads): fixed — the
  tail past `MicRecorder.hopCap` (12.8 min) read as silent and was dropped; a decode queued behind a
  dying helper went to Recover (now waits for it once); the tail's word-timing decision is frozen at
  its stop; a cancel between the stop and the close answers once, with the WAV; **no engine borrow
  over a sentence in flight** (refused with a flash — the borrow swapped `source` under a parked Wispr
  sentence); one take counter for every source (`TakeSerial`); a cue inside a chunk decoded without
  timings (`TimedWord.untimed`) keeps its footer row; DecodeRate is not fed a dropped tail or a wait
  behind another take. Known, not fixed: Recover keeps one cancelled WAV (a second cancel replaces it).
- **The wait is what is left**: at the stop `DecodeRate.noteLeft(tail + chunks not yet answered)`;
  `seconds(for:)` / `predict` read that (60 s, local only) and the round trip is filed against it.
- Log: `✂️ local: chunk N cut at X s …`, `✂️ local: chunk N of take T answered in X s`, `✂️ local:
  take T assembled from N piece(s) — X s after the stop (Y s of Z were left to decode)`.
  Quality and the parameters: `evals/chunked-decode/`.
- **`📻 Ready for more` on the chip** (`Ready` until 2026-10-22, Victor: *"în loc de ready, scrie ready for more"*; `RelayWindow.readyRow`, top row, the walkie + green words;
  `AppDelegate.syncReadyRow`, `GET /test/state.readyForNext`): up while words are in flight and a start
  now would be queued (or a local fallback parked), from 0.8 s after the stop. Shot `transcribing-ready`.

## `🤷 Misheard? ⚠️` on a plain dictation the local model was unsure of (2026-10-22, the flash 2026-12-04)

- **The chip flashes `🤷 Misheard? ⚠️` for 2 s once the words have landed; nothing is pasted after
  them** (2026-12-04, Victor: *"în loc de acel microfon vreau, în tooltip-ul de lângă mouse, … acel „I
  don't know” emoji. După să zici „misheard?” … pentru 2 secunde … După semnul întrebării pui și un
  emoji de warning sign"*). It was ` 🎤` pasted after the plain words from 2026-10-22. `AppDelegate`'s
  caret branch (`warnMisheard`, `misheardNotice`, `misheardSeconds`), hopped so it stands over the
  landing's other flashes; after the redactor's paste too. Shot `flash-misheard`.

- The helper sends `mean_logprob` (segments' `avg_logprob` weighted by tokens) beside the worst
  segment's; `LocalWhisper.isUnsure` reads it (worst segment from an older helper) against
  **`micFloor` −0.25** → `DictationResult.unsure` → the flash above (`AppDelegate`, the
  caret branch). Chunks join it weighted by text length (`weightedMean`).
- Measured on 395 takes, `evals/local-confidence/`: 9 % flagged, 54 % of them > 30 % WER (base 26 %).
  **Never the worst segment for this** — it flags long takes at chance.

## A device turned down to nothing is named (2026-10-15, `InputDevice.silencedReason`)

- The Wave XLR sat at **input volume 0.00** from 19:02 that evening (peak 10–39 vs 5,000–32,000 an
  hour earlier) and every sentence ended *No words heard* while he talked; nothing in Walkie or
  Addons writes an input volume (Addons' `CoreAudioManager` only the output scope). Every
  `.failed` banner now reads the recorded device first: mute on, or volume < 5 %, →
  `⚠️ <why> — Elgato Wave XLR input gain is at 0%. Turn it up, then recover it from the menu`,
  log `🔇 <why> — <reason>`. A take that quiet still holds his words: ×400 gain brought a 25.8 s
  sentence back through the local model.
- **`GainGuard` puts the gain back** (same evening, *"I'd like to prevent it"*): every 2 s the
  recorded device's input volume is read; ≥ 5 % is remembered per device name (`UserDefaults`
  `gainGuard.level.<name>`), < 5 % is set back to it with the flash `🎚️ <device> gain fell to N% —
  put back to M%`. **Mute is said once, never undone** (the XLR's tap-to-mute is often deliberate).
  To silence the mic on purpose, mute it — turning the knob to zero bounces back within 2 s.

## Live captions from the local model (2026-10-05, `LocalLiveCaption`)

Victor: *"Pe stilul Eleven Labs Live Captions … cu ajutorul modelului local … un fel de sliding
window … să le trimiți atunci când fac o pauză în vorbire"*, then *"în niciun caz nu trebuie să
întârzii transcrierea finală … instantaneu anulezi orice se întâmpla în curs … vei tăia unde pare
că nu mai vorbesc"*. Engine submenu `Live captions (local)` (**off by default since 2026-11-22** —
Victor: *"subtitrarea live: da, off by default"*; on by default until then; `LocalLive.unset`,
pinned in `FreshInstallLookTests`; a saved value still wins — `UserDefaults`
`localLiveCaptions`, `WT_LOCAL_LIVE=0|1`); the band is `LiveCaptionBand`, fed through the
protocol's `didHearLive` / `didOpenLive` like ElevenLabs + Live.

- **A second helper, `LocalWhisper(live: true)`** — same weights, its own process, ~2 GB more.
  Up while a local model is the engine (`prepare`), let go when `didHearLive` is nilled
  (`setEngine` / `swapSource`). It never touches `DecodeRate`.
- **The final decode never waits on it.** `stop()` / `cancel()` call `live.end()` first; a window
  still decoding is **SIGKILLed** (`LocalWhisper.killNow`) and the helper comes back 1 s after the
  sentence's own decode answered (`warmLater`). **A cancel inside one helper was measured and
  rejected:** SIGUSR1 → a Python exception took up to **0.7 s** to land (MLX holds the
  interpreter; a whole 20 s window decodes in 0.9 s), and it would have queued the final behind it.
- **When:** 0.5 s of the meter's quiet after ≥ 0.3 s of new speech, or every 2.5 s of steady
  speech. **What:** the in-memory take (`MicRecorder.takeSlice`, absolute ruler `takeEnd` —
  `takeDropped` survives the 120 s cap) from `anchor` to the voice's end + 0.25 s, never the
  trailing silence; raw int16 to the helper's `{"pcm", "segments": true}` request (no ffmpeg).
  Started only once the microphone is open (before that `takeEnd` is the last take's).
- **Window size is free up to 30 s**: Whisper pads to 30 s, his decodes are 1.24 s median at
  3–6 s of audio and 1.68 s at 20–60 s. Measured on a 46 s dictation: 27 windows, median 0.87 s.
- **What stays fixed — `LiveAgreement`** (pure, `LiveAgreementTests`): LocalAgreement on
  Whisper's own segments (no word timings — +45 %). A segment two decodes in a row agree on
  (case/punctuation aside), not the last one, ending ≥ 1 s before the voice stopped, is settled and
  the window starts at its end. Segments starting in the trailing silence are dropped; a looped
  window (cr > 2.4) is not shown. Past 28 s with nothing settled, the pending segments that end
  before the kept last 20 s are settled as heard (`commitBefore`) — never a cut inside one, or
  its words come back twice; one segment spanning it all → kept, window starts afresh.
- Log: `💬 live: N s window (pause|steady) decoded in X s, on screen Y s after the ask — k settled,
  m moving`, `💬 live: a window was still decoding at the close — its helper killed…`, one
  summary per take. `GET /engine` → `whisper.live {on, ready, active, pid}`.
- **A/B against ElevenLabs + Live:** `evals/live-local-vs-eleven/` (`ab.py`, report in its README).

## The decode-time estimate (`DecodeRate.swift`)

- **One line per engine since 2026-09-23** — `Sample.engine` (`whisper-local` · `elevenlabs` ·
  `wispr-flow`; a line without it is the local model's). Until then only `LocalWhisperSource` ever
  called `record`: the file's last line was 2026-09-18, and every Scribe and Wispr sentence since
  had been timed against the local model's curve (2.7 s promised for a 0.7 s Wispr sentence). Each
  source files its own round trip **from its own close** and sets `DecodeRate.activeEngine`
  *before* `didStopListening`, so every `seconds(for:)` reader is asking about the right engine
  without naming one. Under eight samples the engine's `prior` is rescaled by the median
  measured/prior ratio (a ratio through the origin cannot describe a hosted engine's fixed round
  trip). `typical(for:)` is the line without headroom — what an animation that should end when the
  words land is fitted to; `seconds(for:)` stays the chip's near-worst case. Every filed sample
  logs `decode rate [engine]: …`, and one the rewind predicted logs `⏱️ transcription [engine]:
  predicted X (ceiling Y) … took Z — ±N%`. `swift test` covers it (`Tests/WalkieTalkieTests`).
- **The estimate is a line fitted to the last fifty decodes**, `intercept + slope × audio`; a decode
  is a fixed round trip (JSON out, ffmpeg, the answer back) *plus* a cost per second of audio, and
  one ratio can fit one of those or the other. It drives the filling `Transcribing...` word (no
  seconds readout since 2026-09-08); rounding is up, deliberately. → journal: *The recogniser*
- **The line is a median of slopes, and it carries measured headroom** (2026-09-16, *"estimările de
  timp cât durează transcrierea sunt subestimate"*). Theil–Sen — median of every pair's slope,
  intercept the median of the residuals — because one repetition loop in the window hands least
  squares the fit for the next fifty dictations. And the answer is `line × headroom`, where
  `headroom` is the **0.80 quantile of that line's own residual ratios**: the old fit was unbiased
  (median estimate/actual **1.10**) and still short on **40%** of dictations, and a bar that fills
  and sits there is the app claiming the words have landed. Replayed over the 640 decodes in the
  file: covered 60% → **74%** (short clips 52% → **65%**), bar-full-early 0.65 s → 0.55 s,
  unfinished bar 0.45 s → 0.63 s, median estimate/actual 1.10 → **1.27** — nowhere near the 4×
  that produced the 09-07 complaint below.
- **The machine load is recorded and still not modelled**, and that was re-asked with numbers on
  2026-09-16 rather than argued. The effect is real (median ratio **0.034×** under run queue 2,
  **0.085×** over 35) and it is already inside the window, because the last fifty decodes are the
  same machine in the same hours: against the fitted line's residuals the correlation is **0.13**
  with the load relative to the window's and **0.02** with the load itself. A `1 + c·ln(1+load)`
  term, a second regressor, the whole fit in log space and the twenty nearest samples in load each
  bought 1–3 points of coverage and paid for them one for one in unfinished bar.
- **Most of what is left is a Whisper repetition loop, and it cannot be predicted.** Pairing the
  file against `relay.log`'s `local whisper: … (cr N)` lines (577 decodes), the strongest signal is
  the transcript's **compression ratio** — 0.49 against the decode time, 0.52 against the line's
  residual — not the audio (0.42) and certainly not the load (0.03). The worst under-predictions
  are all one animal: 29.8 s decoded in 20.4 s at `cr 56.8`, 10.2 s in 9.4 s at `cr 51.5`, 4.1 s in
  9.6 s at `cr 37.1`, against `cr 1.3…1.5` for an ordinary sentence. It is known a second too late
  to predict anything, so **~4% of decodes will overrun any estimate this file can make by more
  than five seconds**; `chars` and `compression` are filed beside the seconds so the next person to
  ask can tell a slow machine from a Whisper talking to itself. Both are **optional** — six hundred
  lines were written before there was anywhere to put them.
- **Never put a narrow ratio filter back.** Until 2026-09-07 it was a mean ratio behind a
  `0.04…0.60` filter and `relay.log` shows it discarding the truth: `ignoring 0.033× (45.5s audio,
  1.5s decode) — outside 0.04…0.60` — nineteen such pairs, 22 s to 207 s of audio, every one warm,
  every one rejected for being *too fast*; this Mac decodes at 0.033×. What survived were short
  clips and cold decodes, the mean sat near 0.15, and a two-minute dictation was promised twenty
  seconds for four seconds of work (*"14 secunde și s-a terminat în 3"*). Least squares over those
  pairs is `0.0355 × audio − 0.10`, worst residual 0.39 s. → journal: *The recogniser*
- **The temperature ladder climbs only on a loop** (2026-10-04, after a 90 s take decoded in
  32.6 s into 669 × "AM"). mlx_whisper's own ladder climbed 0.2…1.0 on a *low-logprob* window
  (near-silence) and kept the last rung, which looped; it ended in a loop on 8 of the 9 clips it
  fired on (313 labelled clips). `_install_ladder` replaces `Whisper.decode`: greedy, climb to
  0.2/0.4 only while the rung's cr > 2.4, keep the least looped; `transcribe(temperature=0.0)`.
  On the 9: 111.9 s → **21.0 s**, loops 8 → **0**, WER 1.28 → 0.66; the 12 historical looped
  decodes all come back clean in 1–3.3 s. Greedy alone is faster still but keeps 2 of the 9 loops.
  **Never give the logprob climb back**, and never let the ladder reach 1.0. `evals/local-ladder/`.
- **What still loops is cut, not shipped** — `cut_loops`: in a segment with cr > 2.4, a run of
  ≥ 4 copies of one 1–40-char stretch with a letter in it keeps its first copy, on the words list
  too so text and timings still join. Raw `compression_ratio` is still reported (DecodeRate's
  evidence); `coverage.cut` > 0 turns the note into *the repeats were cut*.
- **`~/.walkie-talkie/decode-rate.jsonl` is appended forever**, one `{at, audio, decode, load, cold, chars?, compression?}`
  per decode; the estimate reads only the tail. It supersedes `decode-rate.json`, which held bare
  ratios with no audio beside them — the reason the fault above could only be diagnosed from the
  *dropped*-sample lines of `relay.log`. → journal: *The recogniser*
- **The first decode after the helper starts is recorded but not fitted** — 2.8 s against 1.3 s
  warm, visible as a 4.3 s clip that took 7.3 s. `LocalWhisper.stop()` resets the counter, so the
  next helper's first is cold again. → journal: *The recogniser*
- **Ratios outside 0.005…1.0 are written down but not fitted.** Wide on purpose. → journal: *The recogniser*
- **Below eight samples, or under 15 s of spread, use a median ratio through the origin**; least
  squares on clustered points is a line through noise, and a median survives one cold decode. With
  nothing at all the fallback is `0.3s + 0.045×`. → journal: *The recogniser*
- **File on the success path only.** A decode that returned nothing says nothing about how long
  one takes. → journal: *The recogniser*
- **Load is recorded, deliberately not modelled** — *"loghează … câtă încărcare are mașina și cât
  a durat efectiv"* — so a better rule can be derived later; the recent decodes already *are* the
  machine's load. → journal: *The recogniser*

## Results, failures and the confidence floor

- **An empty result says `No words detected`, and nothing else** (2026-09-08). → journal: *The recogniser*
- **A failure has to be loud**: `⚠️ Whisper unavailable — …` sits on screen for twelve seconds and
  the log says why. There is nothing else to transcribe with. → journal: *The recogniser*
- **The confidence floor is −0.6 and is measured, not chosen.** Over 442 dictations a gate on the
  worst segment's `avg_logprob` at −0.6 caught 7 of the 11 semantically broken outputs and falsely
  rejected 0 of 40 good ones; `no_speech_prob` caught none. The 11 are fluent inventions (`Nu uitați
  să vă abonați la revedere!` for a sentence about an invoice), nearly all under 5 s. → journal: *The recogniser*
- **A low score warns; it never swallows the dictation.** One reading, nothing to fall back on;
  silence is the one outcome Victor cannot notice and correct. The warning goes on the panel and
  into `dictatedHint`. → journal: *The recogniser*

## Language pin and vocabulary prompt (2026-09-07)

- **Read `evals/short-clip-lid.md` before touching either setting** — 803 of his clips, 3212
  decodes, four configs; C (pin + prompt) ships. → journal: *The language is pinned to {ro, en}, and the prompt carries his vocabulary (2026-09-07)*
- **The language is pinned to `{ro, en}`.** Wrong-language decodes went 3.2 % of all clips,
  19.3 % under 5 s, 50 % under 2 s → 0 % in every bucket, at −22 ms (faster: the encoder pass was
  already run to pick a language). The whole change:

  ```python
  model = ModelHolder.get_model(MODEL, mx.float16)   # the cache transcribe() uses
  mel   = A.log_mel_spectrogram(samples[:A.N_SAMPLES], n_mels=model.dims.n_mels, padding=A.N_SAMPLES)
  mel   = A.pad_or_trim(mel, A.N_FRAMES, axis=-2).astype(mx.float16)
  _, probs = model.detect_language(mel)
  language = max(("ro", "en"), key=lambda c: probs[c])   # ← the whole change
  ```

  `pick_language` returns **None** on anything unexpected, falling back to Whisper's own
  unrestricted pick: a helper whose job is to answer must not stop answering because a library
  moved a symbol. → journal: *B — the language pin removes an entire failure mode, for free*
- **Every term in the vocabulary prompt is attested in his own transcripts.** Recall on prompted
  identifiers 0.67 → 0.88 (`Claude` 0.33 → 0.85, `frontend` 0.10 → 0.70, `petclinic` 0.00 → 0.60);
  median WER under 5 s 0.300 → 0.222. `Devoxx`, `repo`, `VS Code` were guessed, checked (0, 1, 2
  occurrences) and thrown out. Capped at 224 tokens, attention weights the tail hardest — a short
  list of things that break, not a glossary. → journal: *C — the vocabulary prompt is the bigger win, and it is not free*
- **The prompt's cost cuts both ways.** 7.0 % of clips improved by >0.1 WER, 4.7 % got worse: it
  biases toward its own words, so `clone` and `cloud` both come out `Claude` on a clip that says
  neither. A trade, not a free win. → journal: *C — the vocabulary prompt is the bigger win, and it is not free*
- **Nothing changes past 12 s** — `condition_on_previous_text=False` drops the prompt after the
  first window. Both settings are short-clip medicine. → journal: *C — the vocabulary prompt is the bigger win, and it is not free*
- **The loop gate is `compressionRatio` at 2.4 (`loopCeiling`).** The prompt costs repetition
  loops (`af af af…` gzips at 39 where prose sits near 1.5); it catches all 12 catastrophic
  regressions and fires on none of the 802 good clips. It warns, it does not swallow.
  **`avg_logprob` cannot do this job** — it caught 2 of 14 loops, because a loop is *confidently*
  wrong. Two numbers, two failure modes. → journal: *The loop gate is the price of C, and it was already in the file*
- **The next move is a VAD gate, not a better prompt.** Every top regression is a clip with almost
  no speech (`you` 1.3 s, `VoxxedDays.` 0.6 s). `MicRecorder.voicedSeconds` is already that VAD;
  nothing gates on it yet. → journal: *Where the worst of it actually lives*

## What the model is worth, measured

442 dictations, 163 minutes, scored against the transcripts the relay was receiving at the time —
a disagreement rate, not an error rate. → journal: *What the local model is actually worth, measured*

| | all | ro | en |
|---|---|---|---|
| semantic similarity | 0.918 | 0.908 | 0.948 |
| rare-word recall | 87.1% | 84.2% | 94.9% |
| WER | 19.4% | 21.1% | 12.8% |

- **Judge by rare-word recall, not WER.** 86.0 % semantically equivalent, 2.5 % broken, the broken
  ones almost all under 5 s (13.6 % vs ~1 % longer). Romanian errors are wrong words, not endings
  (content-WER 21.8 %, unchanged). A mangled identifier costs the agent everything, a verb ending
  nothing. Median speed 0.105× realtime. → journal: *What the local model is actually worth, measured*

## The corpus manifest is not this model's evidence

- **`detectedLanguage` and `asr` in `corpus.jsonl` are Wispr Flow's fields, not this model's.**
  `corpus_harvest.py` copies Wispr's row wholesale (`asr` is `r["asrText"]`; *"No model runs here
  and none is called"*). The first voiced-seconds table read the language off that column and
  understated every figure about three times. `asr` is not a second opinion to score against: it
  disagrees with `text` at median WER 0.008 because they are two fields of the same row. Evidence
  about the local recogniser comes from re-decoding (`evals/short-clip-lid.md`). → journal: *It counts voiced seconds, not elapsed ones*
- **Voiced seconds, not wall clock, sort the failures.** Median dictation is 38 % voiced (p10
  14 %). The local model's own picks over 803 re-decoded clips, before the language pin:

  | voiced | decoded into a language Victor does not speak |
  |---|---|
  | 0–1s | **42%** |
  | 1–2s | **15%** |
  | 2–3s | **1%** |
  | 3–4s | 2% |
  | 4s+ | **0%** |

  against 50 / 28 / 19 / 2 / 0 % by wall clock. The pin removed that failure; the bar still stands
  for everything else that is worse with less to hear. → journal: *It counts voiced seconds, not elapsed ones*

## The microphone (`InputDevice.swift`)

- **Never list the inputs on the main thread** (2026-10-09). `InputDevice.inputs()` is a `coreaudiod` round trip; with the wireless receiver dropping in and out it did not answer for 30 s and froze the app (`hangs/hang-2026-10-09-19-05-11.txt`, under `pushMicMark` ← `dictationBegan`). `pushMicMark` asks off main; the newest ask wins.

Five devices Victor names by their picture — 🎙️ Elgato Wave XLR, 🎤 the DJI receiver, 🏛️ the
room's Stage Speakerphone (2026-09-22), 🎧 Bose, 💻 the built-in — one table (`InputDevice.known`),
and one resolver every reader shares. **The DJI transmitter over Bluetooth (`tx`, 📡/🎤) had a row
for one day and went on 2026-09-23** (Victor: *"vom scoate DJI mic mini tx din lista. pastram doar
RX pt moment cu emoji = 🎤"*); an old `tx` in `mic/choice` reads as `auto`. The receiver's needles
never include a bare `dji mic`, which is the transmitter's name (`DJI Mic Mini-B83BBE`).

- **The WH-1000XM3's microphone is never recorded through** (2026-09-23, Victor: *"niciodata nu voi
  folosi mic de pe WH casti bt"* — *"e f prost"*). `InputDevice.neverRecord` (`wh-1000`) sits
  beside the ladder; no row matches it, and the system-default fallback skips it too — to any other
  input, and with none left `select` answers nil and `MicRecorder.start` refuses. The HFP
  microphone is 16 kHz and opening it drags the headphones' playback down to 16 kHz mono as well.

- **The green `🎤 Listening to: <label>` tab is this app's** (2026-09-23, Victor: *"pune notificarea
  verde de jos sa vina de la walkie"*) — `MicAnnouncer`, on a device-list change or a `mic/choice`
  change, 0.6 s settle, never for the launch baseline, announcing `resolve()` and **not** the system
  default (addons moves the default off the WH on its own, and that must not raise a second tab).
  The look is addons' `BottomTabBanner`, reproduced here because this app may not depend on it.
- **The launch tab** (2026-09-28, Victor: *"when walkie starts up, it should show an overlay on the
  bottom saying what source/engine it uses. this way I know when it restarted"*) — the same
  `BottomTab`, **blue** (`MicAnnouncer.startupTint`), 3 s, with `StatusItem.engineBannerTitle`
  (`ElevenLabs + Live ☁️`, `Wispr ☁️` — not `Wispr Flow`, 2026-10-06 —, `Turbo💻 1.5 GB`), shown once from
  `applicationDidFinishLaunching` after the engine is restored; never under `RELAY_SHOOT`.
  `/test/state.startupBanner` holds its words. **The microphone and the engine are split by a drawn
  wave** (2026-10-08 — ` / ` that morning, then *"put such a wave, but symmetrical both sides"*):
  `WaveGlyph`, seven mirrored white bars at the text's cap height (**one wire since the same morning**,
  below; **his own icon since 10:40**: `WaveGlyph.corners`, traced off the waveform icon he pasted with
  *"use this"* — flat lead-in, sharp zigzag peaks with round joins, flat lead-out, aspect 1.4 — the
  light running along that polyline), written `MicAnnouncer.wave`
  (U+E000) in the text and `〰` in logs and `startupBanner`. **The green tab names the engine too**,
  after the same wave: `🎤 〰 Wispr ☁️` (no `Listening` prefix since 2026-10-13) (`MicAnnouncer.engine`, read on main). **A glint runs
  along it, microphone → engine** (same day, *"a bright section moving, from left to right … something
  gentle"*): the bars sit at 50 % white and a light runs **the wave's own trajectory** **once per tab**
  (`BottomTab.startGlint(after:lasting:)`, `WaveGlyph.image(glint:)`, redrawn at 30 fps while the tab is up):
  **since 2026-10-08 afternoon a beat of dim, empty wire on either side** (*"start animating half a second
  after the overlay flies in … end … 300 milliseconds [before] … no more signal to increase the suspense"*):
  the light sets off `glintLead` 0.5 s after the rise (0.32 s, a fresh tab) and has left the wave — tail
  included, `glint` 1 is now the head a tail past the right end — `glintQuiet` 0.5 s before the fall (0.3 s for one build; *"0.5s before + after"*); the
  pass is the hold − 1 s. Before that it ended exactly as the fall began (*"should get at its end when
  the overlay disappears, (not restart from left)"*, then *"it finishes too late now. When it's done … only
  then … falls out of screen"*; a 2.6 s loop until then, the fall included for one build). A `show` over a
  tab already up starts a new pass, 0.5 s on. Victor drew
  it on screen the same morning — a wave as one serpentine line and a short bright segment travelling
  along it (*"following the trajectory of the wavelength itself"*): `WaveGlyph.trajectory` reads the bars
  as that line — up bar 0, a small arc over the gap to bar 1's top, down it, an arc under to bar 2's foot
  … — and the light is a bar-wide stroke along it, bright head, a tail of 0.75 × the height fading
  behind, glowing. Drawn as discs with `.copy` inside a transparency layer, so overlaps never brighten
  (butt-capped segments striped through the arcs; a separate head disc read as a dot). Superseded the
  same morning: whole bars brightening as a band (*"no just fading left-right"*), then a light on the
  outline through the tips. **The wave itself is that wire** (same morning, *"it's not a contiguous
  wire. It's a set of lines … with the lines connected to each other"*, then *"the base shape should
  have the same rounded single line shape the light follows"*): `trajectory` is stroked at 50 % white,
  `wire` = 0.7 × the old bar width, round turns bulging 0.6 × (bar + gap); opaque inside a
  transparency layer dimmed whole — a translucent stroke showed brighter dots where each run met its
  turn. The glyph keeps a fixed margin for the arcs and glow on every frame, so the
  words never shift.
- **Three lights in one pass: the microphone, the wire, the engine** (2026-10-12, Victor: *"fă să
  strălucească microfonul, apoi, în continuare, să vină acel semnal și apoi să strălucească și emoji-ul
  din label-ul engine-ului … ca o strălucire așa diagonală"*). The glint's pass is split
  (`BottomTab.micSpan` 0–0.28, `waveSpan` 0.22–0.78, `engineSpan` 0.72–1, overlapping so the light is
  handed on); the wave's light is the old one, squeezed into its span. The first emoji before the wave
  (the microphone) and after it (the engine's ☁️/💻) are always `ShineGlyph` attachments: a white band
  at 45° crosses them bottom-left → top-right, painted only on the emoji's ink (`sourceAtop`), with a
  glow `sin(π·p)` around it. The glyph keeps `ShineGlyph.pad` (0.3 × the font, the glow's blur) on every
  side so the halo is never cut square, kerned back out of the line so nothing moves. Reviewed with
  **`WT_SHOOT_TAB=<png>`** (`WT_TAB_TEXT`, `〰` for the wave): nine moments of the pass, stacked; the tab
  itself is `sharingType = .none`. **The engine's name is part of its glyph** (2026-11-05, Victor: *"să
  strălucească și textul furnizorului de transcriere"*): `☁️ Wispr Flow` is one `ShineGlyph`, so one
  band and one halo; a last attachment on a truncating line came out as `…`, so the label clips, and its
  frame is `ShineGlyph.pad` wider each side, or the field cuts the glow square.
- **`resolve()` is the single answer**, read by `select` (what records), by the chip's mark and by
  the menu's top row. Three readers computing "which microphone" separately is three ways for the
  glyph, the tick and the recording to disagree. → journal: *The chip says which microphone, and the menu picks it (2026-09-19)*
- **A pick whose device is not plugged in falls back to automatic, and the glyph follows the
  fallback.** The menu greys those rows, but a receiver can be unplugged *after* it was picked, and
  a dictation that records nothing because a setting outlived a cable is the exact failure this
  file exists to prevent. → journal: same
- **`auto` is the default and walks a ladder: 🎙️ XLR ▸ 🎤 DJI ▸ 🏛️ Stage ▸ 🎧 Bose ▸
  💻 built-in** (Victor,
  2026-09-19: *"the preference of mic to use is: XLR>DJI>BOSE>MAC … order them like this in menu and
  impl autoselection"*). **This supersedes *the DJI receiver is the microphone whenever it is
  plugged in*** — what that rule could not express is a desk with both the XLR and the receiver on
  it, which is his ordinary desk. The ranking is quality, not convenience: a condenser through a
  preamp, then a lavalier on his collar, then a headset, then a microphone two feet away across a
  desk with a projector fan in the room. → journal: same
- **`InputDevice.known` is that order, once.** It is the menu's rows top to bottom *and* the ladder
  `resolve()` walks — a menu whose order disagreed with the automatic pick would teach the wrong
  thing every time he opened it. The `Auto` row spells it out
  (`Auto: 🎙️ > 🎤 > 🏛️ > 🎧 > 💻` since 2026-11-25, no line under it) rather than asking him to remember it. → journal: same
- **It is also `victor-mac`' list, row for row** (2026-09-22). That app transcribes the
  room continuously through the same five microphones and shows the same five rows in its own menu;
  `🏛️ Stage` is here only because it was there, and it sits *below* the two lavaliers rather than
  second, where addons used to rank it — a far-field room mic with AGC beats a condenser pointed at
  one chair in a hall, but the DJI is on his collar wherever he walks, and Victor's stated order
  wins. Its `MicRosterTests` reads **this file** and fails when the two drift; nothing here reads
  anything of its, which is the direction the rule requires. → journal: *One microphone, two menus*
- **The system default is the last line of defence, not a rung.** It is consulted only when none of
  the four is present, because macOS points it at whatever last claimed it — including the eleven
  virtual devices on this Mac. Everything below about the receiver is what *automatic* meant until
  2026-09-19 and why following the system default is not an option. → journal: same
- **Matched on name AND manufacturer, both lowercased into one haystack.** The Elgato is the mirror
  of the DJI's case: `Wave XLR` is the product and `Elgato Systems` the maker, while `Wave Link
  MicrophoneFX` / `Wave Link Stream` are the virtual devices its driver installs, made by `Corsair
  Memory, Inc.` — so neither needle reaches them. → journal: same
- **The preference is a file, `~/.walkie-talkie/mic/choice`** (`MicChoice`), holding one id —
  `auto` or one of `known`'s — and **Victor Mac reads and writes the same file**, so a pick made
  in either menu lands in the other without a restart (*"când o schimb într-una, să se schimbe
  automat și în cealaltă"*). `UserDefaults`' `micDevice` is still written and is read **once**, as a
  migration, so a device picked before the file existed survives the upgrade. A file rather than a
  route, although both apps run an HTTP server the other calls: a route only works while both are
  up, and the microphone is picked between sessions at least as often as during one. **Its own
  subfolder** because the change notification is a `DispatchSource` on the *directory* — an atomic
  write replaces the inode — and `~/.walkie-talkie/` itself has `relay.log` and `outbox.jsonl`
  appended to constantly. The watcher fires on this app's own writes too, deliberately: the handler
  only makes the menu agree with the file, and doing that twice is free. **This does not make
  Walkie depend on addons** — it reads and writes its own home folder and does not care whether
  anything else on the Mac has heard of it. → journal: *One microphone, two menus*
- **The resolver still lives in `InputDevice`** beside the matching table: the thing that resolves
  a pick into a device is the only thing that can say whether the pick is still possible.
  → journal: same

## The DJI receiver, second rung of *automatic* (`InputDevice.swift`)

- **Match on name AND manufacturer.** The receiver's USB product name is `Wireless Mic Rx`; the
  brand is only in the manufacturer string `DJI Technology Co., Ltd.`. Matching both is what keeps
  it working across the Mic 2 / Mic Mini line. → journal: *The DJI receiver is the microphone whenever it is plugged in*
- **The system default input is kept by Victor Mac, not here** (2026-11-13). Victor wanted the system's input on the microphone the apps listen on (ChatGPT's voice was on the MacBook's with the XLR on the desk); this app did it for an hour (`SystemMic`), then *"vreau ca addons să mențină doar el microfonul sistemului … Nu walkie"* — it is `SystemMicKeeper` in `victor-mac` now, same pick file and ladder. This app's one part: `POST /test/input` touches `~/.walkie-talkie/mic/default-hold`, and Addons stands back for 10 min so the harness keeps the default it set. **Do not set the default from here again.**
- **Never follow the system default input.** This Mac has four virtual inputs (Loopback's `🎙️TO
  Zoom`, Wave Link, Iriun, Teams) plus every headset that ever pairs; any can become the default
  between two dictations and hand back an empty transcript. Same room: peak 16552 through the
  receiver against 855 through the built-in. → journal: *The DJI receiver is the microphone whenever it is plugged in*
- **Chosen per recording, never cached.** `AudioDeviceID` is reassigned on every replug; nothing
  is remembered, which is also what makes unplugging mid-workshop fall back to the built-in. → journal: *The DJI receiver is the microphone whenever it is plugged in*
- **Always set a device, even the default one.** The input unit keeps whatever device it was last
  told about, so a recording after the receiver was unplugged would still aim at a device that is
  gone. → journal: *The DJI receiver is the microphone whenever it is plugged in*
- **Take the tap format from `inputFormat(forBus: 0)`, never `outputFormat`.** `outputFormat` does
  not refresh when `kAudioOutputUnitProperty_CurrentDevice` is set under it: with the receiver
  selected it still said 1ch 44100 while `inputFormat` said 2ch 48000. `installTap` then throws
  `Input HW format and tap format not matching` — an NSException Swift cannot catch — and the
  process aborts the instant a dictation starts (`SIGABRT`, three crash reports, 2026-09-01 18:28).
  Only reachable when the chosen device's format differs from the previous one's. → journal: *The DJI receiver is the microphone whenever it is plugged in*
- **Only the log line says which device.** `mic: recording through Wireless Mic Rx — 48000Hz ×
  1ch` is the only evidence if the switch ever fails; the chip has no room for it. → journal: *The DJI receiver is the microphone whenever it is plugged in*

## The voice corpus (`VoiceCorpus.swift`)

`~/.walkie-talkie/voice-corpus/<day>/HH-mm-ss-<ms>.wav` + `.txt`, one line per sample in
`corpus.jsonl`. It exists so a recogniser can be judged on Victor's own voice later.

- **Beside the outbox, not in Caches.** A corpus is worthless unless it accumulates; `--home` moves
  it with the outbox. → journal: *The voice corpus: audio kept beside the transcript, forever*
- **Day folders; ~35 MB/day of WAV, ~1 GB a month; nothing prunes it.** If that bites, `afconvert`
  to FLAC halves it losslessly — never compress lossily, which puts a second codec between his
  voice and the model being judged. → journal: *The voice corpus: audio kept beside the transcript, forever*
- **The `.txt` is the transcript and nothing else**, ending in a newline; duration, language, front
  app and `engine: "whisper-local"` live in the manifest. Every dictation is stamped with **no
  second reference transcript** — a duplicated text field reads as a comparison that never
  happened. → journal: *The voice corpus: audio kept beside the transcript, forever*
- **The line beside a recording is not ground truth.** It is what the model that produced it
  heard. A field that merely looks like a correction is not one either: the old "what the user
  edited afterwards" column recorded where the text had been pasted, not what was misheard. → journal: *The voice corpus: audio kept beside the transcript, forever*
- **`captureLocal` is called from `stopLocalRecording` beside `send`, never through it.** Filing is
  not acting on a dictation, so it runs for a delivery refused at a shell prompt and for a caret
  dictation alike. → journal: *The voice corpus: audio kept beside the transcript, forever*
- **Read the bytes on the caller's thread**, before the queue hop: the staged WAV is deleted as soon
  as `captureLocal` returns, and a copy queued for later would race it. → journal: *The voice corpus: audio kept beside the transcript, forever*
- **The clock is the key**, `HH-mm-ss` plus the millisecond — one microphone, so two samples cannot
  share a second, and the millisecond keeps a retry from overwriting one. → journal: *The voice corpus: audio kept beside the transcript, forever*
- **Every clip played into Wispr is announced in `voice-corpus/rig-runs/`, by `wispr_loopback.play()`
  itself** (2026-11-25), so `corpus_harvest.py` never files the rig's playback as his dictation —
  `teacher_label`, `wispr_probe`, every `wispr_loop` scenario. The file names its `pid`, is touched per
  clip, closed by `atexit`; 10 min without a clip closes it and the next clip opens another. **An
  unclosed window is open only while its pid lives and touched it in the last 10 min** — else it ended
  at its last touch (no `pid`: 24 h at most). Until then a run that died on 2026-09-20 with `to: null`
  kept the harvest at 0 for two months. A new player must go through `play()`, or call
  `touch_run_window()`.

## `MicRecorder`: format, floor, meter

- **16 kHz mono 16-bit through `AVAudioConverter`**, from the device's native rate — the format
  Whisper resamples to and the format every corpus sample is in. Anything under 0.35 s is dropped as
  a misfire. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **Ask for the microphone while the model loads, not at the first press.** The grant dialog is
  modal and a refusal costs a trip through System Settings; mid-sentence with an agent waiting is
  the wrong moment. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **A recording is sent even below the confidence floor**; the banner says the score and the panel
  holds it long enough to fix or cancel. → journal: *A cancelled sentence is kept for five minutes (2026-09-10)*
- **`MicRecorder.meter` runs on the converted 16 kHz buffer**, per 1024 frames (64 ms): RMS against
  an adaptive noise floor, 9 dB over it to count as speech, absolute floor 180 underneath. Constants
  come from the corpus replay `evals/voiced-seconds.py` and transfer only because the meter sees the
  same audio. → journal: *The meter*
- **The windows run over the stream, not over each buffer** (2026-09-27, Q13 — `VoicedMeter`).
  Loopback's 4096 frames at 48 kHz convert to **1365**: cut per buffer, 341 frames of every call were
  never metered (a quarter of the audio; `CLIP_EN`, 3.5 s, counted 1.1–1.9 s voiced). The remainder
  is carried into the next `append` under the same single `lock` take, and `close()` flushes the last
  partial window (seconds at its true length, **no `MeterHop`** — a hop is 64 ms by contract) after
  `removeTap`/`engine.stop()`, before `stop()` returns. The corpus replay was never affected: it
  windows whole files. `Tests/WalkieTalkieTests/VoicedMeterTests.swift` is the spec.
- **The meter also keeps the take hop by hop** (`meterHops`, 2026-09-27, for `VoiceAffect`): one
  `MeterHop {t, rms, voiced}` per 64 ms hop, `t` from `writtenFrames` (not a hop count — a spliced
  marker shifts every later hop), own `hopLock`, ≤ 12 000 hops, reset at `start`, kept after `stop`.
  Read at the close on the queue that closed the take, like `voicedSeconds`. → `dictation-source.md`
- **Adaptive, because one threshold cannot serve both microphones** (DJI peaks 16552, built-in
  855). Instant attack down, 2 % release up. The absolute floor catches a recording that is
  entirely room tone. **Both reset per recording** — a carried floor is a floor for a room,
  microphone and distance that may all have changed. → journal: *The meter*

## A take that gets no audio: restart, then say DEAF (2026-09-28)

- **Three watchdogs, one `🔁 mic:` prefix.** `AVAudioEngineConfigurationChange` → the tap is put back.
  No buffer for 1 s → the tap is put back (≤ 5 per take). **Buffers flowing but every sample 0 for
  ≥ 1 s before the take's first sound** (`ZeroPeakWatch`, pure, `ZeroPeakWatchTests`) → step 1 puts
  the tap back; steps 2–3 build a **new `AVAudioEngine`** and re-resolve the device. At most 3
  restarts, ≥ 1 s apart. Then `🔁 mic: audio came back after restart N — peak P`, or `N restart(s) did
  not bring audio back … the take stays DEAF` (→ Recover on the Wispr path). Every peak-0 line carries
  `[mute, input volume, nominal vs tap rate, running somewhere, IO buffer]`.
- **The watch is off after the first non-zero sample.** A Loopback gone quiet after its clip is not a
  stall. A real microphone never gives exact zeros: the room floor measured ≥ 41 on the built-in and
  the Elgato, so it never fires on his desk.
- **Step 1 stays a tap swap on the running engine, deliberately.** Desk clips start ~0.9–1.2 s after
  the mic opens (0.4 s sleep + `play`'s 0.5 s zero lead-in), so a late clip can meet the 1.5 s beat.
  A tap swap costs at most a buffer; an engine stop there would cost the first word. TM2 is the guard.
- **Why the VM's takes were zeros: BlackHole's read path**, not the relay. BlackHole 0.7.1 zeroes a
  reader that is "ahead of the last write" and clears the *whole* ring on it, against one static
  `lastOutputSampleTime` shared by every client. So a second reader (Wispr's `getUserMedia`) can
  starve the relay with no configuration change. Hardware inputs have no such path. Sources and the
  probe: `evals/plan/vm/wispr/report-wave3-2026-09-28.md` *Open question — BlackHole only?*
- **`mic: closed — <device>: N buffers, peak P, R tap restart(s), S s[ — DEAF]`** is logged for every
  recording, on every engine. `engine` is a `var` now: written under `lifecycle` (on `restartQueue`
  for a rebuild, by `close()` for every session), and the config observer is re-registered on each new engine.

## A microphone call that never returns is walked away from (2026-11-22, `MicLanes`)

- **What happened** (13:47:48, the installed app): `MicRecorder.start` → `-[AVAudioEngine inputNode]`
  on a fresh engine never returned — `sample`d spinning inside AVFAudio's own
  `AVAudioIOUnit_OSX::_GetHWFormat` (property queries to `coreaudiod`, which sat at 80 %; back to 7 %
  when the process died), 45 s after `could not switch to Elgato Wave XLR — OSStatus 1852797029`
  (`'nope'`) and a 4 s open. No loop of this app's: one call, one frame, for the whole sample. Take 9's
  stop and take 10's start/stop sat behind it on the source's serial queue; both sentences were lost
  with no WAV, `busy` never cleared, a Quit waited on them and the app was SIGKILLed.
- **Open, stop and cancel go through `MicLanes`** (ElevenLabs and the local model; a lane = one
  `MicRecorder` + its serial queue). A call not back by its deadline — **`MicFailure.openTimeout` /
  `closeTimeout`, 8 s** (ordinary opens log `mic: recording through` in the gesture's second; the
  slowest that still recorded took 4 s) — abandons the lane: every unfinished call on it is told on
  main, in order, and a **fresh recorder** is in place before they are. So `source.meter` is a
  reading, never kept across a hop (`LocalLiveCaption` asks each time).
- **The sentence fails where he can see it**: `.failed(why: MicFailure.didNotOpen, audio: nil)` →
  flash `⚠️ Microphone did not open — nothing was recorded` (12 s; no *recover it from the menu* —
  every `.failed` with no audio drops that tail now), 8 s in, while he is still talking. A take
  already stopped behind the open is failed the same way (`failUnclosed`), cancelled if he had
  cancelled it. `Microphone did not close — the recording is lost` for a close that never returns.
- **The chip does not claim a microphone it has not got**: 1.5 s (`MicFailure.openingAfter`) into an
  open that has not confirmed, the row reads `Opening microphone...` (`AppDelegate.watchMicOpening`,
  `DictationSource.micConfirmedOpen` / `didConfirmOpen`; Shot `listening-opening-mic`, flash Shot
  `flash-mic-not-open`).
- **A cancel never waits for a microphone that has not opened**: answered in the cancel itself
  (`.cancelled(audio: nil)`), the lane only puts down what the open still brings (file deleted). The
  local model's cancel of a stopped-but-unopened take too (`disown`).
- **If the stuck call comes back**, its `late` handler closes that recorder and deletes the file on
  the old lane; `mic lane: … came back N s after it was asked`. Until then it counts as `stuck`;
  **three stuck ⇒ `start()` refuses at once** (`MicFailure.notAnswering`) rather than add a fourth
  thread asking `coreaudiod` in a loop.
- **Desk:** `POST /test/mic-hang {"opens": n}` makes the next n `MicRecorder.start(to:)` calls never
  return (no CoreAudio touched); `GET /test/state.micLanes {stuck, abandoned, waiting, last}`. Tests:
  `MicLanesTests` (a stub that never returns; and `ElevenLabsSource` over the hang hook).
- **Not covered:** `WisprFlowSource.meterQueue` (the meter beside a Wispr sentence) is the same shape
  and has no deadline yet. Proven by unit tests only — not yet run against the app at a desk.

## The menu row

- **`Local Whisper — 1.6 GB RAM` is a disabled readout, read when the menu opens.** The number is
  `ri_phys_footprint` from `proc_pid_rusage` — Activity Monitor's "Memory", not `ps`'s RSS, since
  MLX puts weights in unified memory. A dead helper has no footprint and the row goes back to its
  bare name, so it doubles as proof the helper is alive. → journal: *The menu says what the model costs*

## `start(to:)` answers *is the microphone open*, and that is not *did I open it* (2026-09-20)

- **A session already open may not be answered with `nil`.** `nil` is this function's success, so
  `guard !isRecording else { return nil }` told every caller *the microphone is open* while opening
  nothing: the source logged `recording started`, the halo went up, the file it was handed was never
  created, and the upload of an empty WAV sat until the settle's timeout — **33 s, transcript lost,
  and not one line in `relay.log` saying why**. The only trace is an absence: `mic: recording
  through …` is logged once per real open, so a dictation without it recorded nothing.
- **The two cases it conflated.** The *same* destination twice (nil included) is one gesture
  arriving down two paths and keeps the old answer. A *different* destination means the open session
  is stale — a `cancel()` whose recogniser had nothing to cancel never reaches `meter.stop()`, and a
  `stop()` in flight is a CoreAudio teardown on another queue that the next gesture beats by
  seconds. The stale one is closed, its orphan file deleted, and the new recording starts, with a
  `Log.error` naming which it was: this defect's whole nature was its silence.
- **Metering never pre-empts a recording.** `destination == nil` arriving over an open recording is
  a ring wanting a level, and a ring is not worth a sentence; it reads the meter of the recording
  already open, which is what it wanted. The reverse — a recording over a metering session — is
  exactly the swallow above and is the case the fix exists for.
- **`close()` is the teardown `stop()` and the pre-emption share.** The caller holds `lifecycle`;
  `close()` takes `lock` only around field writes and **never across `removeTap` / `engine.stop()`**
  — see *Do not* below. Two copies of a close sequence whose order matters is
  the drift this repo keeps paying for.
- **A harness may not leave the relay `listening`.** `startDictation`'s first guard returns on it
  **silently**, so a stuck flag refuses every 🔼→ Victor makes with no log line and no chip change —
  measured 2026-09-20: a `evals/test_envelope.py` run left it set at 10:18 and the gesture was dead
  until a cancel was sent by hand at 10:39. That file cancels on `atexit` now
  (`_put_the_relay_down`), and `MicrophoneAfterACancel` in it is the regression test for the
  swallowed dictation — open, cancel, open, assert the device line both times. It never speaks.

## The labelling batch suspends itself when Victor is at the Mac (2026-09-22)

Rules for `helpers/human_watch.py` and `teacher_label.Gate`. Victor: *"dacă vezi
mouse move sau taste apăsate să auto-suspenzi scriptul pe durata activității
până la 5 min de inactivitate."* Full reasoning: `docs/teacher-loopback.md`, *The
gate*.

- **Never gate on `CGEventSourceSecondsSinceLastEventType`.** Measured
  2026-09-22: it read **0.02 s** immediately after this process posted two
  synthetic Shift events, so it counts the batch's own keystrokes as human
  activity — a run gated on it suspends after its first clip and never resumes.
- **The discriminator is the source pid**, from the same probe: hardware events
  carry `kCGEventSourceUnixProcessID == 0`, anything posted with `CGEventPost`
  carries the poster's pid and `kCGEventSourceStateID == 0`. The tap ignores
  **every** event with a pid, not only its own — Wispr's ⌘V is not Victor
  either, and treating it as activity would hold the batch down for ever.
- **Listen-only, and nothing else** (`kCGEventTapOptionListenOnly`): a bug in a
  watch that runs all night must not be able to swallow one of his keystrokes.
  Re-enable the tap on `kCGEventTapDisabledByTimeout` or the night goes deaf.
- **A cut-short clip is never a label.** `rig.dictate(abort=…)` raises
  `PlaybackAborted`; Wispr heard half a sentence, so anything it returns
  describes audio the corpus does not contain. The sample stays unlabelled and
  the next run takes it.
- **The locks follow the suspension, in both directions.** 🔒 standing over a
  batch that has stood down says *do not touch your own Mac* to a man already
  touching it, and a resume with no locks is the batch taking the keyboard back
  silently. `HandsOff.acquire()` is idempotent for exactly this.
- **Re-establish the paste sink before the first clip after a resume** — the
  front app is whatever he left there, and the alternative is a sentence of his
  own voice typed into it. `Gate.ensure_sink` waits rather than failing, and
  that is also why the *initial* front-app check no longer refuses: a gated run
  is launched from a terminal and walked away from.
- **`evals/test_human_gate.py`** covers the gate with a fake watch and fake
  locks; the tap itself is a measurement, not a test — `python3
  helpers/human_watch.py` is the live readout.

## 👂 "Hey Claude" (2026-11-12, `WakeWord` + `helpers/wake_word.py`)

Victor: *"să facem Hey Claude și apoi … I have a question … modul de întrebare … Dacă nu auzi, I have a
question, … să faci direct treaba într-un terminal nou"*.

- **A child process with its own input stream and its own venv** (`~/.walkie-talkie/wake/venv`:
  openwakeword, onnxruntime, sounddevice), never a second tap in `MicRecorder`. TCC attributes it to the
  app. Model `~/.walkie-talkie/wake/hey_claude.onnx` (gdiamos/hey-claude, Apache-2.0, synthetic-trained);
  `WT_WAKE_MODEL`, `WT_WAKE_THRESHOLD` (0.5), `WT_WAKE_PYTHON`. Missing venv/model → logged, off.
- **Its device is the resolver's** (`InputDevice.resolve()` by name), re-asked every 10 s; a change
  restarts the helper. Death → restart with 2 s × n backoff (≤ 60 s).
- **Protocol** (JSON lines): `ready`, `wake {score}`, `speech`, `silence {after}` (1.2 s quiet after
  speech — the app's meter shape), `timeout` (nothing in 6 s), `error`. stdin: `pause`/`resume`/`quit`.
- **A wake = `startDictation(spawn: true, wake: true)`** (no folder menu — `~/workspace`), refused in
  the log whenever a gesture would be. `silence` → `endDictation()`; `timeout` → cancelled, quiet.
  At `deliver`, words opening with *I have a question* / *am o întrebare* (`WakeWord.question`) become
  the ⚡ question (that opening taken off); anything else is the spawn's prompt, a leading *Claude,* off.
- **The app's take opens late; the helper's head does not** (2026-11-12, his first live test): the
  take opened ~0.5 s after the wake (plus a DJI tap restart) and lost *"I have a question"* twice — his
  Tokyo question went to a spawn. The helper now keeps the first 4 s from the wake on
  (`~/.walkie-talkie/wake/head.wav`, gapless, sent with `silence`); the app decodes it with the local
  model beside the take (`decodeWakeHead`) and `deliver` parks the sentence on it (`parkedWake`,
  ≤ 2.5 s, then the words alone decide). Question → the take's words minus what is left of the
  opening (`withoutQuestionRemnant`). Openings since that evening also **`question:`** / `întrebare`
  (a whole word — *Questionable…* is a task).
- **Under 0.6 s of voice after the wake (the first 0.25 s, the wake word's own tail, not counted) is
  nothing said** → `timeout`, cancelled. Same test: a 1.4 s take of nothing became Whisper's *"Thank
  you."*, the second listen's *"Da, vă mulțumim."*, and a spawned session with it.
- **His voice wakes it:** 0.63–0.98 on six live *Hey Claude*s (DJI receiver), 0.5 stays.
- **"Hey Santa" too** (same evening, *"more sound, easy to hear"*): a second detector in the same
  helper — Whisper tiny's encoder + a logistic regression (`--whisper-wake`,
  `~/.walkie-talkie/wake/hey_santa_whisper.npz`, `WT_SANTA_MODEL`, `WT_SANTA_THRESHOLD` 0.6), trained
  by `evals/wake-word/train_whisper_wake.py` on synthetic positives and **his corpus as the
  negatives**; numbers in `evals/wake-word/README.md`. Needs `faster-whisper scikit-learn` in the wake
  venv. `wake {word}` says which phrase. **From the hit to the verdict the chip's recording row reads
  `Hey Santa...` / `Hey Claude...` behind Santa Claude** (2026-12-05, `RelayWindow.setWakeCandidate`;
  the `🎅 Hey Santa — listening` flash until then), filling over `WakeWord.ConfirmClock` — 1.0 s on AC,
  2.6 s on battery until five verdicts are timed per power source, then their p90 (0.6…4 s). Measured:
  0.4 s of audio + the `base` decode, 0.21–0.38 s warm on AC, 1.71–2.10 s on battery (journal, *🎅 "Hey
  Santa..." fills on the chip while the decode decides*). `wake` lights the rest and hands the row back
  0.4 s later; `rejected` cancels the sentence with it.
- **Measured** (2026-11-12, `evals/wake-word/`): 1 false wake (0.87) in 116 min of his corpus (300
  clips); his two mid-sentence *hey Claude* scored 0.001 / 0.014 — the threshold waits for deliberate
  takes of the phrase.
- **A 0/h measured on dictations says nothing about a workshop** (2026-11-13): one teaching day gave
  38 false *hey santa* (0.60–1.00; his real one 0.93 — no threshold separates them). Retrained with
  `voice-corpus/mic/` (him teaching) as mined negatives: 4.3/h → 0.6/h at 0.6 on 99 held-out minutes,
  recall 91 → 87 % on held-out `say` voices. **Any retrain is judged on the teaching days**
  (`train_whisper_wake.py --score-only`), never on dictations alone.
- **Every wake leaves its audio** in `~/.walkie-talkie/wake/santa/triggers/` (3 s before + 1 s after,
  `.json` with `window_end`; newest 2,000) — the trainer labels each with the local Whisper and
  learns from it. `~/.walkie-talkie/wake/hold` touched in the last 5 s = no wake fires
  (`evals/wake-word/record_takes.py`, his own takes → `santa/real/`).
- **Every wake's outcome is kept too** (2026-11-13, *"dacă se aude wake word și apoi nu mai se aude
  nimic … sau să întrerupă repede acea sesiune"*): one line per wake in `santa/outcomes.jsonl`
  (`WakeWord.note`, `id` = the trigger's file name, given by the helper in `wake {id}`) —
  `silent` / `cancelled` (+ `after` s, `why`) / `session` / `question` (+ the words) / `busy` /
  `refused` / `lost`. `train_whisper_wake.py --triggers` lists every wake with its outcome and what
  Whisper heard. **A cancel is not proof of a false wake**: of the first 15, two cancelled ones were
  a clear *"Hey Santa!"* — so the words decide, and the outcome only overrules a bare *santa*
  (silent/cancelled + no *hey santa* → negative; *Santa Claude* in talk used to count as said).
- **The false wakes at home are Romanian talk in the room** (12 of 15 that evening, 0.66–1.00), a
  register none of the held-out sets has — a "0/h" on teaching + dictation does not see it.
- Switch: `WT_WAKE_WORD` / the menu row `Wake on "Hey Claude / Santa" → Claude Desktop voice` (default on; one row since 2026-12-16, both phrases named again the same evening — Victor read the Santa-less title as Santa gone; `Wake on "Hey, Claude" / "Hey, Santa"` from 2026-12-04, `👂 Wake: …` before). The
  orange microphone dot stays on while it listens.
- **A wake is a transcript, not a score** (2026-11-16, *"s-a mai activat astăzi aiurea wake word"* — 8 wakes that day, none said; 37 of 41 kept triggers were talk at 0.60–1.00 after two retrains): a detector's hit is a candidate; `helpers/wake_word.py --confirm base` (`WakeWord.confirm`, `WT_WAKE_CONFIRM`, `off` = detectors alone) decodes the last 3 s 0.4 s later (faster-whisper `base`, English, prompt = the three phrases — `HINT`) and wakes only if the text **ends** in *hey <word>* (`CONFIRM`); else `rejected {heard}` → log `👂 "hey santa" (0.89) rejected — the decode heard "…"`, outcome `rejected`, audio kept. The sentence's clock and head still start at the hit. Measured: false triggers 0/37, his takes 29/30, `say` gepetto 60/60, 0.3 s; 2/300 teaching windows decode to a phrase by themselves. **Do not drop the prompt** (gepetto 7/60 without), **do not use `hotwords`** (18/37 false pass), **do not loosen the rule to the word anywhere** (the decoder invents *"Santa, Santa, Santa."*). **A loop is rejected** (2026-12-16, `confirms` / `LOOP_AT` = 3): the 10:14 misfire passed on *"Hey Santa."* ×20 — the decoder echoing `HINT` — and opened Claude Desktop's voice; any three *hey <phrase>* in the decode reject it. Replayed over the log's 40 confirmed wakes: only that one fails. Numbers and scripts: `evals/wake-word/README.md`, `verify_check.py`, `replay_confirm.py`. Needs `Systran/faster-whisper-base` in the HF cache (fetched on first use; no network and no cache → an `error` line and unconfirmed wakes).
- **No wake without a voice** (2026-11-15, *"s-a activat singur Gepetto … wake word e prea sensibil"*): the helper drops a hit with under `--wake-voiced-s` (0.24 s = three voiced 80 ms chunks, the command meter's `voiced`) in the 2 s before it, for every phrase. 20 of the 33 kept triggers fired on room tone (loudest chunk under rms 160; both false *hey gepetto*, 0.93 / 0.99, at rms 20); the said ones had 9–14 voiced chunks, his takes ≥ 4. Never judge a detector's false wakes on speech sets alone — silence on the built-in microphone was the larger half. Numbers: `evals/wake-word/README.md`.
- **Three phrases end the panel, read off the session's own transcript** (2026-11-15, *"gepetto over, over and out și pinocchio ca fraze de stop din transcriere"*; `VoiceDialog.stopPhrase`, `VoiceStopPhraseTests`): his words, letters only and folded, **ending** in *Gepetto over* / *over and out* / *Pinocchio* (spellings allowed for: Geppetto, Jepeto, Pinokio) — checked at each `transcript/delta` and at `done`; mid-sentence it is talk. No detector (the wake word is paused under the panel anyway). The status row says `"Gepetto, over" ends it`. Proven with a synthetic *"Gepetto, over."* through the desk; not with his voice.
- **"Hey Gepetto" is removed** (2026-12-04, *"Scoate integrarea cu GPT … nu mai vreau deschis automat chat-ul cu voice … e posibil să mai revin pe ea"*): no wake word opens the voice panel. Gone: the `🗣️ Wake: "Hey Gepetto"` tick (`wakeGepetto`), `WT_GEPETTO_MODEL` / `WT_GEPETTO_THRESHOLD`, the `--also` launch argument, `WakeWord.restart`, the panel's 60 s idle close (`byWake`, `idleClose`). The panel itself stays, opened by hand (Link, the desk route) and still pausing the wake word while it is up; **⏸ Pause** (`VoiceDialog.setPaused`, desk `pause` / `resume`) and the voice `cedar` stay. `helpers/wake_word.py` keeps its generic `--also` head and the three-phrase decode prompt (`HINT` — the confirm numbers were measured with it); the trained head stays in `~/.walkie-talkie/wake/hey_gepetto_whisper.npz`, the recipe in `evals/wake-word/README.md`. **Back with one command:** `git revert` the commit titled *🗣️ "Hey Gepetto" is removed* (`git log --grep "Hey Gepetto\" is removed"`).
- **Never on battery (2026-11-13, *"nu e nevoie de wake word pe baterie … gri în meniu (ne-enablabil)"*):**
  `WakeWord.listens` = the switch **and** AC. Unplugged → `AppDelegate.syncWakeWordToPower` (on
  `BatteryFx.watch`'s flip) stops the helper and the microphone is let go; the row is grey and
  unticked, its click does nothing, `WT_WAKE_WORD` does not override. Plugged in → it starts again
  if the switch is on (the switch keeps its value). A sentence a wake already opened keeps the
  helper until it closes. `GET /test/state.wakeWord {enabled, onBattery, listens, running}`.
- **☎️ A wake opens Claude Desktop's voice mode, full screen, on a new chat** (2026-12-09, `ClaudeVoice`;
  Victor: Claude Desktop up full screen with voice in / voice out running, so he talks and still reads
  what it writes and asks for diagrams; the app's own voice shortcut, `hushedHeron`, is flag-gated off
  for his account, so Accessibility, chosen knowingly). ~~Menu tick `Hey Claude opens Claude Desktop
  voice` under the wake row~~ — **merged into the wake row on 2026-12-16** (Victor: *"I don't need two
  entries … Wake on Hey Claude, and Hey Claude opens Claude Desktop voice"*): the row reads
  `Wake on "Hey Claude / Santa" → Claude Desktop voice` (Santa named again that evening); `wakeOpensClaudeVoice` is no longer read (a stale off
  there routed the wake elsewhere behind a menu that no longer said so). Only `WT_CLAUDE_VOICE=0`
  (env → `elevenlabs.env`) sends a wake to the new Claude Code session above, and the row says
  `→ new Claude Code session` then.
  - **2026-12-16: the ticks never run unattended.** At 10:14 a misheard *Hey Santa* (the confirm decode
    heard *"Hey Santa"* ×20 — a loop) opened voice mode; the one press answered success (Claude Desktop had
    just left full screen) yet the microphone never opened, and `claude-connecting.wav` ticked until he
    quit Walkie 11 s later — nothing else stopped it. Now: **no microphone `repressAfter` (2.5 s) after
    the press with the start button still on the new chat → pressed once more** (27 calls before: it
    opens 0.25–0.75 s after a press that took); **🔼 ← before the microphone opens drops the opening**
    (`abortOpening`: ticks off, nothing more pressed, the watch ends, Walkie free — flash `🗑️ Claude
    voice cancelled`; in a call it still presses voice mode's end button). Each opening is a generation
    (`_gen` / `_cancelledGen`), so a cancel never leaks into the next wake. `CallWatch.openWithin` (15 s)
    stays the last resort. Not yet seen live.
  - **2026-12-10, Victor: on the Retina, maximized, never full screen; his screen pasted in; the
    radio when it listens.** *"on Retina always … with the window maximized to the screen but
    without clicking the green button"*: `maximizeOnRetina` sets `AXPosition`/`AXSize` to the
    built-in display's `visibleFrame` (`SpawnTerminal.isBuiltIn`; the primary screen with the lid
    closed), taking a full-screen window out first (the 0.8 s animation waited out). *"pass to that
    new conversation a screenshot of the current screen, where my mouse was"*: step 0 is
    `ScreenCapture.grab(cursor:)` at the wake's pointer, before Claude Desktop covers it; once the
    voice button is found, a PNG (≤ 2000 px) goes on the board, the first `AXTextArea` is focused,
    ⌘V to its pid, 0.6 s, then the voice button; the board's string comes back 1 s later (Q17).
    *"today I started speaking to Claude even before Claude opened its microphone"*: on
    `.micOpened` `StartChime.playCallOpen()` plays `chat-voice-on.wav` through the call's
    silencing (the `Start/Stop Sounds` tick still applies). **Not yet seen live:** whether voice
    mode sends the pasted picture with his first words. The full-screen step below is superseded.
    **The voice button is found again after the paste** (first live run: the attachment re-rendered
    the composer, the old element answered AXError -25202 and nothing pressed; retried ≤ 8 s, the
    failure lists the voice labels). *"also pick any selected text at the time of start"*: step 0b
    reads `SelectionCapture.read()` (AX, then the ⌘C probe — the front app is about to lose focus
    anyway) and pastes `Text I had selected in '<window>':` + the text `> `-quoted after the picture
    (`selectionBlock`).
  - **2026-12-11, Victor: static until it listens; 🔼 ← stops its voice; no sidebar, one zoom.**
    *"un radio squelch până când … deschide microfonul"*: `StartChime.startConnecting()` at `start`
    loops `claude-connecting.wav` (**a soft pip, never static** — the hiss was *"really, really
    annoying"* the same day; **since 2026-12-15 fast ticks**, *"tică-tică-tică rapide"*: 35 ms tick/tock
    1320/990 Hz, 8/s, peak -32 dB, from `helpers/make-connecting-ticks.py`) until `.micOpened` (then the
    two-tone opening), a failure or the call's end (`stopConnecting`); `Start/Stop Sounds` tick.
    *"Un gest din mouse. Tot Cancel … să opresc vocea doar … să lucreze dacă dau taskuri"*: **🔼 ←
    while `isBusy`** (no Walkie sentence open) → `ClaudeVoice.silence()` presses voice mode's
    `Stop` (`endLabels`), flash `🤫 Claude's voice stopped — the chat goes on`, `chat-voice-off.wav`;
    the watch frees the app 2 s later. **Not yet seen live:** whether `Stop` pressed *while Claude
    is answering* lets the answer finish as text. *"să nu se vadă bara de conversații … zoom-uit la
    o dimensiune standard"*: step 4b `prepareView` presses Claude Desktop's **View** menu by AX —
    `Hide Sidebar` (only when titled so; `Show Sidebar` = already hidden), `Actual Size`, `Zoom In`
    × `WT_CLAUDE_VOICE_ZOOM` (**5 = 158 % since 2026-12-15**; each step ×1.2^0.5). Desk: `POST /test/claude-voice {"silence": true}` · `{"view": true}`.
    Live 2026-12-11: static on → mic 0.75 s after the press (3.1 s in all) → static off; `Stop`
    AXError 0, call over 3 s later.
  - **⏸ The DJI Link button pauses the call** (2026-12-14, Victor: *"doar atunci să funcționeze
    butonul de link de pe DJI pe post de mut … doar pe Claude Desktop să nu ne asculte … să pot să port
    o conversație cu oamenii … să-l pauzez"*). While `ClaudeVoice.isBusy`, a single Link press goes to
    `ClaudeVoice.toggleMute()`, **not** the voice panel (`VoiceDialog`); before the call's microphone
    opened it does nothing. It presses voice mode's **own microphone switch** by AX (`micButton`:
    `Turn off microphone` measured 2026-12-09; the label it turns into is **not measured** —
    `unmuteLabels` guesses `Turn on microphone` / `Unmute …`; every switch logs `voice labels after the
    switch:` to hold the list to the app). Only Claude Desktop goes deaf: the device, Zoom and the room's
    transcription keep hearing him (Link ×2 is still the device's mute, `MicMute`). The label found says
    the state, so a click by hand in between is not fought. `chat-voice-off/on.wav`.
    **The sign is a quiet pill in the Retina's bottom-left corner** (`MicMuteHUD.showClaude`; same day,
    Victor: *"să nu stea prea vizibilă … în stânga jos ca celelalte overlay-uri de Victor Mac …
    persistentă … fără buton de dismiss"* — the first build used the 200 pt centred mute square):
    34 pt tall, dark glass at 0.8, flush to the corner (Victor Mac' `BottomLeftBanner` placement, about
    half its height), Clawd crossed out (`clawd(crossed:)` — Victor Effects' ⌘⌃Q geometry drawn here,
    a red slash with a dark rim) + `Claude is not listening`. No button, click-through, out of screen
    shares; gone when unpaused or when the call ends. Victor Mac's own pills can land on it for their
    few seconds — the two apps do not coordinate.
    **The watch knows the pause** (`CallWatch.tick(muted:voiceGone:)`): a microphone off while muted
    never ends the call; every 2 s it checks voice mode is still on the page (`voiceModeOnPage`: the
    switch or an end button), two misses = `voice mode closed while its microphone was off`; after an
    unmute the microphone gets `unmuteGrace` 3 s + `quietEnds`. 🔼 ← (`silence`) clears the pause.
    Desk: `POST /test/claude-voice {"mute": true}` (= the Link press in a call) · `{"hud": true|false,
    "png": path}` (the pill alone, no call). **Not yet seen live:** the unmute label, and whether Claude
    Desktop's input stops at all when muted.
    **Superseded 2026-12-15:** the mute was Victor Mac' seized `DjiLinkButton`, now not started. Link in a
    call = `ClaudeVoice.linkPress`: voice mode's end button (pause, chat remembered 30 min, Clawd crossed
    out), Link again = `Use voice mode` on that chat. Link ×2 = the ⚡ question. No device mute anywhere.
  - **A `.candidate` opens nothing while it is on** — an app switch and a call cannot be taken back
    like a silent sentence; only `.wake` (confirmed, or unconfirmed with no candidate) starts it, and
    only when a sentence could start (`wakeOpenBusy`, `startBlocker`) and no call is on. Outcome
    `claude-voice` in `santa/outcomes.jsonl`.
  - **The flow** (off main, every step logged `🎙️☎️ ✓/✗ <step> at N ms`): `open claude://claude.ai/new?surface=chat`
    → Claude Desktop frontmost with a window (≤ 8 s) → `AXManualAccessibility` on its app element
    (never on VS Code) → `AXFullScreen` true unless already → the button labelled **`Use voice mode`**
    (description/title/help, `isStartButton`) under a web area whose `AXURL` is `/new` (`pageIsNewChat` —
    another chat's button is never pressed; no URL = trusted), walked ≤ 80 deep / 6000 nodes / 1.5 s,
    retried every 0.3 s for 8 s → `AXPress`. Any failure: a 4 s chip flash `☎️ Claude voice: <what>`,
    nothing else touched, the app freed.
  - **From the start to the call's end the app is busy**: `WakeWord.shared.pause()`, `StartChime` and
    `SentSound` silent (`ClaudeVoice.silencing`), every `startDictation` refused with the flash
    `☎️ Claude voice call on — end it first` (both apps would hear him). The DJI voice panel is not gated.
  - **The call is read off CoreAudio**: any audio process object whose bundle id starts with
    `com.anthropic.claudefordesktop` (the app + `.helper`s) with `IsRunningInput` → on; off for
    `quietEnds` 2 s (`WT_CLAUDE_VOICE_QUIET`) → over; no microphone 15 s after the press → over;
    Claude Desktop's pid gone → over (`CallWatch`, pure, `ClaudeVoiceTests`). Then the wake word resumes.
    **Liveness is `ProcessClock.isAlive(pid)`, never `NSRunningApplication.runningApplications`** —
    asked off main it came back empty 12 s into the first live call and ended it as *quit*.
  - **Measured live, 2026-12-09, `POST /test/claude-voice`**: URL 19 ms → front 56 ms → manual AX 86 ms
    → full screen 161 ms → button found on the first look 426 ms → pressed → Claude Desktop's microphone
    on 0.75 s after the press (1.23 s in all). In voice mode the page shows `Turn off microphone` and
    `Stop`; **`Stop` ends voice mode** (the composer and `Use voice mode` come back). Not yet seen live:
    whether its input stays running while Claude speaks (if not, a 2 s pause would end the watch early —
    raise `WT_CLAUDE_VOICE_QUIET`), and the end detected by the microphone.
  - **Desk**: `POST /test/claude-voice {}` runs it all and answers `steps [{step, ok, ms, detail}]`,
    `micOpenedAfter`, `voiceLabels`; `{"end": true}` presses a labelled end button (`endLabels`, `Stop`
    first); `{"exitFullScreen": true}`; `{"state": true}` = `GET /test/state.claudeVoice {enabled, busy,
    phase, last}`. **It really opens a voice chat** — the room's sound is heard and a chat is saved
    (the first trial's got an Arabic title from 10 s of the room).

## Do not

- **Never start an `AVAudioEngine` that has already been stopped** (2026-10-13). `close()` swaps in a
  fresh engine and releases the old one on `mic.retire` 0.3 s later; `start` waits out the rest of
  that 0.3 s (off main). Re-aiming and restarting one AUHAL ~1 s after its stop, then stopping it
  again, crashed the app: CoreAudio's IO thread called a NULL IOProc while `AudioOutputUnitStop`
  waited for it (Wispr feed hand-over, 18:29:44). `AudioBridge` and `restartTap(.rebuild)` already
  did this. The full review of this class, with the findings still open (blocking `WisprWatch` IPC
  on main/tap, `ShotMarker` without `WTTry`): `docs/audio-lifecycle-review-2026-10-13.md`. **F4 and F5 are
  closed since 2026-11-25**: `MicRecorder` wires its tap through `WTTry` in `start` and `restartTap` (a
  raise fails the open / logs, never aborts), reads `engine` for the watchdog's readouts only under
  `lifecycle`, and `stallTimer` is `restartQueue`'s alone.
- **Never hold `MicRecorder.lock` across a call into `AVAudioEngine`** (2026-09-24). The tap
  callback runs inside AVFAudio's realtime-messenger mutex and takes `lock` in `append`;
  `removeTap` waits for that mutex. `stop()` holding `lock` across `removeTap` froze the whole app
  on a 🔼← cancel — `sample`: main in `cancelDictationInFlight → LocalWhisperSource.cancel →
  MicRecorder.stop → closeLocked → removeTap → RealtimeMessenger → mutex`, the messenger thread in
  `TapMessage::RealtimeMessenger_Perform → append → lock`. The log shape: `no rewind …` and then
  never `caret halo off`, followed by `back click refused — the relay's own engine is mid-sentence`.
  `lifecycle` (a second lock `append` never takes) serialises `start`/`stop` across the engine calls.
- **`MicRecorder.lock` is not recursive: take it exactly once per public entry point, never again
  inside one.** Until 2026-09-24 `start(to:)` took it on its first line and held it to the `return`. On 2026-09-07
  the voiced-seconds commit reset the meter's two fields halfway down `start` inside a second
  `lock.lock()` — the reflex every CoreAudio-thread write to `voiced`/`noiseFloor` correctly
  follows — and deadlocked the **main thread** on the first dictation of the build, with the tap
  still logging mouse edges that led nowhere. The log shape that dates it: `🎙️ forward button —
  Replace Wispr` and then never `🎙️ local recording started`. Victor reported *"cum apas forward pe
  mouse se blochează"*; the forward button was innocent. → journal: *The mic's own lock is not recursive, and `start` already holds it*
- **Do not answer `start(to:)` with `nil` for a session that is already open unless it is the same
  destination.** `nil` is *the microphone is open*, and saying it while opening nothing loses the
  whole sentence in silence — see the section above.
- **Do not leave a harness run with `listening` set.** Cancel on the way out; the guard that
  refuses the next gesture is silent.
- **Do not reintroduce any of the Wispr Flow database path** (see *One recogniser*). → journal: *The recogniser*
- **Do not touch the language pin or the prompt without re-reading `evals/short-clip-lid.md`.** → journal: *The language is pinned to {ro, en}, and the prompt carries his vocabulary (2026-09-07)*
- **Do not re-key the corpus manifest as evidence about this model** — its `detectedLanguage`/`asr`
  are Wispr's. → journal: *It counts voiced seconds, not elapsed ones*
