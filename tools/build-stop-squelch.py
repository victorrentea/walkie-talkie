#!/usr/bin/env python3
"""The closing squelch, cut from the opening one (2026-12-04).

Victor: *"când închide microfonul să fie cumva faded out, să se diferențeze de cel care
deschide. Tot acel squelch, dar cumva diferit"*. Same samples, with the burst of static
fading out linearly from 10 ms after its onset to silence at its end:

    assets/start-squelch.wav  → assets/stop-squelch.wav        (burst 0.150–0.310 s, silence after)
    assets/chat-voice-on.wav  → assets/stop-squelch-bound.wav  (burst 0.150–0.290 s; the roger
                                                                beep after it kept, its last
                                                                80 ms faded)

    python3 tools/build-stop-squelch.py      # rewrites both, prints the 25 ms peak envelope
"""
import math
import os
import struct
import wave

ASSETS = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets")
LEAD = 0.010   # the onset is left whole, so it still opens like the radio


def build(src, dst, burst, tail=0.0, silent_after=False):
    w = wave.open(os.path.join(ASSETS, src))
    sr, n = w.getframerate(), w.getnframes()
    assert w.getnchannels() == 1 and w.getsampwidth() == 2
    s = list(struct.unpack("<%dh" % n, w.readframes(n)))
    a, b = int((burst[0] + LEAD) * sr), int(burst[1] * sr)
    for i in range(a, b):
        s[i] = int(s[i] * (1 - (i - a) / (b - a)))
    if silent_after:   # the source's own −36 dB tail would come back up after the fade's zero
        s[b:] = [0] * (n - b)
    if tail:
        t = n - int(tail * sr)
        for i in range(t, n):
            s[i] = int(s[i] * (1 - (i - t) / (n - t)))
    out = wave.open(os.path.join(ASSETS, dst), "w")
    out.setnchannels(1); out.setsampwidth(2); out.setframerate(sr)
    out.writeframes(struct.pack("<%dh" % n, *s))
    out.close()
    step = int(sr * 0.025)
    env = ["%4.0f" % (20 * math.log10(max(1, max(abs(x) for x in s[i:i + step])) / 32768)) for i in range(0, n, step)]
    print(f"{dst}: {n / sr:.3f} s  " + " ".join(env))


build("start-squelch.wav", "stop-squelch.wav", (0.150, 0.310), silent_after=True)
build("chat-voice-on.wav", "stop-squelch-bound.wav", (0.150, 0.290), tail=0.080)
