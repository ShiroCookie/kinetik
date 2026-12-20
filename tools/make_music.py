#!/usr/bin/env python3
"""Generates the game's music tracks and their beat maps.

Every note is placed by this script, so the beat map knows exactly when
each kick and snare happens. Output: music/<name>.wav + music/<name>.json
and a few short sound effects in sfx/.
Run from the project root:  python3 tools/make_music.py
"""
import json
import os
import random

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def note_freq(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def env_exp(n, rate):
    t = np.arange(n) / SR
    return np.exp(-t * rate)


def kick(length=0.35):
    n = int(length * SR)
    t = np.arange(n) / SR
    freq = 48 + 110 * np.exp(-t * 32)
    phase = 2 * np.pi * np.cumsum(freq) / SR
    return np.sin(phase) * np.exp(-t * 7) * 0.95


def snare(rng, length=0.25):
    n = int(length * SR)
    t = np.arange(n) / SR
    noise = rng.uniform(-1, 1, n)
    noise = np.diff(noise, prepend=0) * 0.6 + noise * 0.4
    tone = np.sin(2 * np.pi * 185 * t)
    return noise * np.exp(-t * 16) * 0.45 + tone * np.exp(-t * 28) * 0.35


def hat(rng, length=0.06, open_=False):
    if open_:
        length = 0.22
    n = int(length * SR)
    noise = rng.uniform(-1, 1, n)
    noise = np.diff(noise, prepend=0)
    return noise * env_exp(n, 18 if open_ else 70) * 0.16


def tone(freq, length, harmonics, decay, attack=0.004):
    n = int(length * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for k, amp in harmonics:
        out += amp * np.sin(2 * np.pi * freq * k * t)
    env = np.exp(-t * decay)
    a = max(1, int(attack * SR))
    env[:a] *= np.linspace(0, 1, a)
    return out * env


def bass_note(midi, length):
    return tone(note_freq(midi), length, [(1, 1.0), (2, 0.45), (3, 0.2)], 5.0) * 0.38


def arp_note(midi, length):
    return tone(note_freq(midi), length, [(1, 1.0), (3, 0.33), (5, 0.2), (7, 0.1)], 9.0) * 0.11


def pad_chord(midis, length):
    n = int(length * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for m in midis:
        f = note_freq(m)
        out += np.sin(2 * np.pi * f * t) + 0.3 * np.sin(2 * np.pi * f * 2.003 * t)
    env = np.minimum(1, t / 0.4) * np.minimum(1, (length - t) / 0.4)
    return out * env * 0.035


def add(buf, sig, start):
    i = int(start * SR)
    if i >= len(buf):
        return
    j = min(len(buf), i + len(sig))
    buf[i:j] += sig[: j - i]


# Chords as MIDI root + triad; A minor flavoured pop progression.
PROGRESSION = [
    (45, [57, 60, 64]),  # Am
    (41, [53, 57, 60]),  # F
    (48, [55, 60, 64]),  # C
    (43, [55, 59, 62]),  # G
]


def render(sections, bpm, seed):
    rng = np.random.default_rng(seed)
    beat = 60.0 / bpm
    bar = beat * 4
    bars = [s for sec in sections for s in [sec] * sec["bars"]]
    total = len(bars) * bar + 2.0
    buf = np.zeros(int(total * SR))
    for b, sec in enumerate(bars):
        t0 = b * bar
        root, chord = PROGRESSION[b % 4]
        on = sec["parts"]
        for q in range(4):
            tq = t0 + q * beat
            if "kick" in on:
                add(buf, kick(), tq)
            if "snare" in on and q in (1, 3):
                add(buf, snare(rng), tq)
            if "hats" in on:
                add(buf, hat(rng), tq + beat / 2)
                add(buf, hat(rng) * 0.5, tq)
            if "hats16" in on:
                add(buf, hat(rng) * 0.35, tq + beat / 4)
                add(buf, hat(rng) * 0.35, tq + 3 * beat / 4)
        if "bass" in on:
            for e in range(8):
                m = root if e % 2 == 0 else root + 12
                add(buf, bass_note(m, beat / 2), t0 + e * beat / 2)
        if "arp" in on:
            pattern = [0, 1, 2, 1, 0, 2, 1, 2]
            for s in range(16):
                m = chord[pattern[s % 8]] + 12
                add(buf, arp_note(m, beat / 4 * 1.6), t0 + s * beat / 4)
        if "pad" in on:
            add(buf, pad_chord(chord, bar), t0)
    peak = np.max(np.abs(buf)) or 1.0
    buf = np.tanh(buf / peak * 1.3) * 0.85
    return buf, len(bars) * bar


def write_wav(path, data):
    import wave

    pcm = (np.clip(data, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ---------- beat maps -------------------------------------------------------
# Event types:
#   punch: hand L/R, kind jab|hook|upper, x/y offsets (metres) from the hand's lane
#   bar:   horizontal bar at head height, player must squat under it
#   wall:  side L/R, a wall covering that half, player must lean/step away


def punch(t, hand, kind="jab", y=0.0):
    return {"t": round(t, 4), "type": "punch", "hand": hand, "kind": kind, "y": y}


def map_neon_puls(bpm, sections):
    beat = 60.0 / bpm
    bar = beat * 4
    ev = []
    b = 0
    for sec in sections:
        for i in range(sec["bars"]):
            t0 = b * bar
            name = sec["name"]
            if name == "intro" and i >= 2:
                ev += [punch(t0, "L"), punch(t0 + 2 * beat, "R")]
            elif name == "build":
                for q in range(4):
                    ev.append(punch(t0 + q * beat, "L" if q % 2 == 0 else "R"))
            elif name in ("drop", "drop2"):
                if i % 4 == 3:
                    ev += [
                        punch(t0, "L", "upper", -0.12),
                        punch(t0 + beat, "R", "upper", -0.12),
                        punch(t0 + 2 * beat, "L"),
                        punch(t0 + 2.5 * beat, "R"),
                        punch(t0 + 3 * beat, "L"),
                    ]
                else:
                    ev += [
                        punch(t0, "L"),
                        punch(t0 + beat, "R"),
                        punch(t0 + 2 * beat, "L", "hook"),
                        punch(t0 + 3 * beat, "R", "hook"),
                    ]
                    if name == "drop2" and i % 2 == 1:
                        ev.append(punch(t0 + 3.5 * beat, "L"))
            elif name == "break":
                if i == 2:
                    ev.append({"t": round(t0, 4), "type": "bar"})
                else:
                    ev += [punch(t0, "L", "upper", -0.12), punch(t0 + 2 * beat, "R", "upper", -0.12)]
            elif name == "outro" and i < 3:
                ev += [punch(t0, "R"), punch(t0 + 2 * beat, "L")]
            b += 1
    return ev


def map_tiefgang(bpm, sections):
    beat = 60.0 / bpm
    bar = beat * 4
    ev = []
    b = 0
    wall_side = "L"
    for sec in sections:
        for i in range(sec["bars"]):
            t0 = b * bar
            name = sec["name"]
            if name == "intro" and i >= 2:
                ev += [punch(t0, "L"), punch(t0 + 2 * beat, "R")]
            elif name in ("main", "main2"):
                step = i % 4
                if step == 0:
                    ev.append({"t": round(t0, 4), "type": "bar"})
                    ev += [punch(t0 + 2 * beat, "L"), punch(t0 + 3 * beat, "R")]
                elif step == 1:
                    ev.append({"t": round(t0, 4), "type": "wall", "side": wall_side})
                    wall_side = "R" if wall_side == "L" else "L"
                    ev += [punch(t0 + 2 * beat, "L", "hook"), punch(t0 + 3 * beat, "R", "hook")]
                elif step == 2:
                    ev.append({"t": round(t0, 4), "type": "bar"})
                    if name == "main2":
                        ev.append({"t": round(t0 + 2 * beat, 4), "type": "bar"})
                    else:
                        ev += [punch(t0 + 2 * beat, "R"), punch(t0 + 3 * beat, "L")]
                else:
                    ev.append({"t": round(t0, 4), "type": "wall", "side": wall_side})
                    wall_side = "R" if wall_side == "L" else "L"
                    ev += [punch(t0 + 2 * beat, "L", "upper", -0.12), punch(t0 + 3 * beat, "R", "upper", -0.12)]
            elif name == "break":
                ev += [punch(t0, "L"), punch(t0 + 2 * beat, "R")]
            elif name == "outro" and i < 3:
                ev += [punch(t0, "R"), punch(t0 + 2 * beat, "L")]
            b += 1
    return ev


TRACKS = [
    {
        "id": "neon_puls",
        "title": "Neon-Puls",
        "subtitle": "Rhythmus",
        "bpm": 128,
        "seed": 1,
        "sections": [
            {"name": "intro", "bars": 4, "parts": {"pad", "hats"}},
            {"name": "build", "bars": 8, "parts": {"kick", "hats", "bass"}},
            {"name": "drop", "bars": 16, "parts": {"kick", "snare", "hats", "hats16", "bass", "arp"}},
            {"name": "break", "bars": 4, "parts": {"pad", "arp"}},
            {"name": "drop2", "bars": 12, "parts": {"kick", "snare", "hats", "hats16", "bass", "arp", "pad"}},
            {"name": "outro", "bars": 4, "parts": {"kick", "pad"}},
        ],
        "mapper": map_neon_puls,
    },
    {
        "id": "tiefgang",
        "title": "Tiefgang",
        "subtitle": "Ausweichen",
        "bpm": 116,
        "seed": 2,
        "sections": [
            {"name": "intro", "bars": 4, "parts": {"pad", "kick"}},
            {"name": "main", "bars": 12, "parts": {"kick", "snare", "hats", "bass"}},
            {"name": "break", "bars": 4, "parts": {"pad", "arp", "hats"}},
            {"name": "main2", "bars": 16, "parts": {"kick", "snare", "hats", "hats16", "bass", "arp"}},
            {"name": "outro", "bars": 4, "parts": {"kick", "pad"}},
        ],
        "mapper": map_tiefgang,
    },
]


def make_sfx():
    rng = np.random.default_rng(7)
    os.makedirs(os.path.join(ROOT, "sfx"), exist_ok=True)
    n = int(0.12 * SR)
    t = np.arange(n) / SR
    hit = (rng.uniform(-1, 1, n) * np.exp(-t * 60) * 0.6
           + np.sin(2 * np.pi * (900 - 2500 * t) * t) * np.exp(-t * 35) * 0.5)
    write_wav(os.path.join(ROOT, "sfx", "hit.wav"), hit * 0.8)
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    bump = np.sin(2 * np.pi * (120 - 150 * t) * t) * np.exp(-t * 10) + rng.uniform(-1, 1, n) * np.exp(-t * 25) * 0.3
    write_wav(os.path.join(ROOT, "sfx", "bump.wav"), bump * 0.7)
    n = int(0.18 * SR)
    t = np.arange(n) / SR
    select = np.sin(2 * np.pi * 660 * t) * np.exp(-t * 20) + np.sin(2 * np.pi * 990 * t) * np.exp(-t * 25) * 0.5
    write_wav(os.path.join(ROOT, "sfx", "select.wav"), select * 0.5)


def main():
    random.seed(0)
    os.makedirs(os.path.join(ROOT, "music"), exist_ok=True)
    for tr in TRACKS:
        audio, length = render(tr["sections"], tr["bpm"], tr["seed"])
        write_wav(os.path.join(ROOT, "music", tr["id"] + ".wav"), audio)
        events = sorted(tr["mapper"](tr["bpm"], tr["sections"]), key=lambda e: e["t"])
        meta = {
            "title": tr["title"],
            "subtitle": tr["subtitle"],
            "bpm": tr["bpm"],
            "length": round(length, 3),
            "audio": "res://music/%s.wav" % tr["id"],
            "events": events,
        }
        with open(os.path.join(ROOT, "music", tr["id"] + ".json"), "w") as f:
            json.dump(meta, f, indent=1)
        kinds = {}
        for e in events:
            k = e["type"] if e["type"] != "punch" else e["kind"]
            kinds[k] = kinds.get(k, 0) + 1
        print("%s: %.1f s, %d events %s" % (tr["title"], length, len(events), kinds))
    make_sfx()


if __name__ == "__main__":
    main()
