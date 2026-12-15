#!/usr/bin/env python3
"""assets/claude-connecting.wav — the fast ticks looped from a confirmed "Hey Claude"
until Claude Desktop's microphone opens (2026-12-15, Victor: "bipuri tică-tică-tică rapide",
quiet, no phone-ring pauses). Tick/tock pair: 35 ms sines at 1320 / 990 Hz, raised-cosine
fades, one every 125 ms (8/s), peak -32 dBFS. 1.0 s = 8 ticks, so the loop seam falls on a tick gap."""
import math, struct, sys, wave

RATE, PERIOD, TICK, LENGTH = 44100, 0.125, 0.035, 1.0
PEAK = 10 ** (-32 / 20)
FREQS = (1320.0, 990.0)

out = sys.argv[1] if len(sys.argv) > 1 else "assets/claude-connecting.wav"
n = int(RATE * LENGTH)
samples = [0.0] * n
tick_n = int(RATE * TICK)
for k in range(int(LENGTH / PERIOD)):
    start, f = int(k * PERIOD * RATE), FREQS[k % 2]
    for i in range(tick_n):
        env = 0.5 - 0.5 * math.cos(2 * math.pi * i / (tick_n - 1))
        samples[start + i] = PEAK * env * math.sin(2 * math.pi * f * i / RATE)
with wave.open(out, "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(RATE)
    w.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in samples))
print(out)
