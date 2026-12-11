#!/usr/bin/env python3
"""Synthesizes the MVP sound effects as small WAV files (44.1 kHz, mono, 16-bit).

Run from the repository root:  python3 Tools/make_sounds.py
Placeholders until real recordings exist (see the spec, section "Звук").
"""
import math
import random
import struct
import wave
from pathlib import Path

RATE = 44100
OUT = Path(__file__).resolve().parent.parent / "HappyBus" / "Resources" / "Sounds"


def write(name, samples):
    OUT.mkdir(parents=True, exist_ok=True)
    peak = max(1e-9, max(abs(s) for s in samples))
    gain = 0.85 / peak
    with wave.open(str(OUT / f"{name}.wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(b"".join(struct.pack("<h", int(max(-1, min(1, s * gain)) * 32767)) for s in samples))
    print(f"✓ {name}.wav  {len(samples) / RATE:.2f}s")


def env(i, n, attack=0.01, release=0.05):
    t, dur = i / RATE, n / RATE
    a = min(1.0, t / attack) if attack > 0 else 1.0
    r = min(1.0, (dur - t) / release) if release > 0 else 1.0
    return max(0.0, min(a, r))


def tone(freq, dur, harmonics=((1, 1.0),), attack=0.01, release=0.05, decay=0.0):
    n = int(dur * RATE)
    out = []
    for i in range(n):
        t = i / RATE
        v = sum(a * math.sin(2 * math.pi * freq * h * t) for h, a in harmonics)
        if decay:
            v *= math.exp(-t * decay)
        out.append(v * env(i, n, attack, release))
    return out


def silence(dur):
    return [0.0] * int(dur * RATE)


def horn():
    """Bulb-horn "би-бииип" from the design: two sawtooth beeps (G4 + B4), low-passed at 1400 Hz."""
    def beep(dur):
        n = int(dur * RATE)
        out = []
        lp = 0.0
        alpha = 1 - math.exp(-2 * math.pi * 1400 / RATE)  # one-pole low-pass
        for i in range(n):
            t = i / RATE
            v = 0.0
            for f in (392.0, 494.0):
                v += 2 * ((f * t) % 1.0) - 1  # sawtooth
            lp += alpha * (v - lp)
            out.append(lp * env(i, n, 0.02, 0.04))
        return out
    return beep(0.16) + silence(0.06) + beep(0.30)


def door():
    """Pneumatic hiss: low-passed noise with a soft swell."""
    random.seed(7)
    n = int(0.42 * RATE)
    out, y = [], 0.0
    for i in range(n):
        y += 0.18 * (random.uniform(-1, 1) - y)
        t = i / n
        out.append(y * math.sin(math.pi * t) ** 0.7)
    return out


def ding():
    return tone(1318.5, 0.7, ((1, 1.0), (2, 0.35), (3, 0.12)), attack=0.003, release=0.05, decay=6.0)


def pop():
    n = int(0.11 * RATE)
    out, ph = [], 0.0
    for i in range(n):
        f = 520 + 700 * (i / n)
        ph += 2 * math.pi * f / RATE
        out.append(math.sin(ph) * env(i, n, 0.004, 0.03))
    return out


def boing():
    """Cheerful "бум": a low thump that bounces up."""
    n = int(0.55 * RATE)
    out, ph = [], 0.0
    for i in range(n):
        t = i / RATE
        if t < 0.15:
            f = 180 - 600 * t
        else:
            f = 160 + 420 * (t - 0.15) + 25 * math.sin(2 * math.pi * 14 * t)
        ph += 2 * math.pi * f / RATE
        out.append(math.sin(ph) * math.exp(-t * 3.5) * env(i, n, 0.005, 0.08))
    return out


NOTES = {"c4": 261.63, "e4": 329.63, "f4": 349.23, "g4": 392.00, "a4": 440.00, "c5": 523.25}


def bell(freq):
    return tone(freq, 0.6, ((1, 1.0), (2, 0.4), (3, 0.15), (4.2, 0.05)), attack=0.004, release=0.06, decay=5.0)


if __name__ == "__main__":
    write("horn", horn())
    write("door", door())
    write("ding", ding())
    write("pop", pop())
    write("boing", boing())
    for name, f in NOTES.items():
        write(f"note_{name}", bell(f))
