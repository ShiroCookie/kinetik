#!/usr/bin/env python3
"""Generates the game's music tracks and their beat maps.

Every note is placed by this script, so the beat map knows exactly when
each kick and snare happens. Output: music/<name>.wav + music/<name>.json
and a few short sound effects in sfx/.
Run from the project root:  python3 tools/make_music.py
"""
import json
import os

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


def render(sections, bpm, seed, progression):
    rng = np.random.default_rng(seed)
    beat = 60.0 / bpm
    bar = beat * 4
    bars = [s for sc in sections for s in [sc] * sc["bars"]]
    total = len(bars) * bar + 2.0
    buf = np.zeros(int(total * SR))
    for b, sec in enumerate(bars):
        t0 = b * bar
        root, chord = progression[b % 4]
        on = ENERGY_PARTS[sec["energy"]]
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


# ---------- tracks ----------------------------------------------------------
# Beat maps are no longer written here: the game builds them at runtime
# (scripts/map_gen.gd) from each track's BPM and section energies, so every
# track can be played in every mode. Energy: 0 calm, 1 groove, 2 full, 3 peak.

ENERGY_PARTS = {
    0: {"pad", "hats"},
    1: {"kick", "hats", "bass"},
    2: {"kick", "snare", "hats", "bass", "arp"},
    3: {"kick", "snare", "hats", "hats16", "bass", "arp", "pad"},
}

PROGRESSIONS = {
    "am": [(45, [57, 60, 64]), (41, [53, 57, 60]), (48, [55, 60, 64]), (43, [55, 59, 62])],
    "em": [(40, [52, 55, 59]), (36, [48, 52, 55]), (43, [55, 59, 62]), (38, [50, 54, 57])],
    "dm": [(38, [50, 53, 57]), (46, [50, 53, 58]), (41, [53, 57, 60]), (45, [52, 57, 61])],
    "c": [(36, [48, 52, 55]), (43, [55, 59, 62]), (45, [57, 60, 64]), (41, [53, 57, 60])],
    "fm": [(41, [53, 56, 60]), (37, [49, 53, 56]), (44, [56, 60, 63]), (39, [51, 55, 58])],
}


def sec(name, bars, energy):
    return {"name": name, "bars": bars, "energy": energy}


TRACKS = [
    {"id": "morgenlicht", "title": "Morgenlicht", "role": "warmup", "bpm": 100, "seed": 11, "key": "c",
     "sections": [sec("intro", 4, 0), sec("a", 12, 1), sec("b", 12, 1), sec("c", 8, 2), sec("outro", 4, 0)]},
    {"id": "neon_puls", "title": "Neon-Puls", "role": "main", "bpm": 128, "seed": 1, "key": "am",
     "sections": [sec("intro", 4, 0), sec("build", 8, 1), sec("drop", 16, 3), sec("break", 4, 0),
                  sec("drop2", 12, 3), sec("outro", 4, 1)]},
    {"id": "tiefgang", "title": "Tiefgang", "role": "main", "bpm": 116, "seed": 2, "key": "em",
     "sections": [sec("intro", 4, 0), sec("main", 12, 2), sec("break", 4, 0), sec("main2", 16, 3),
                  sec("outro", 4, 1)]},
    {"id": "hochspannung", "title": "Hochspannung", "role": "main", "bpm": 136, "seed": 3, "key": "dm",
     "sections": [sec("intro", 4, 0), sec("build", 8, 2), sec("drop", 16, 3), sec("break", 4, 1),
                  sec("drop2", 16, 3), sec("outro", 4, 1)]},
    {"id": "glasfaser", "title": "Glasfaser", "role": "main", "bpm": 122, "seed": 4, "key": "c",
     "sections": [sec("intro", 4, 0), sec("a", 8, 1), sec("b", 16, 2), sec("break", 4, 0),
                  sec("c", 16, 3), sec("outro", 4, 1)]},
    {"id": "nachtfahrt", "title": "Nachtfahrt", "role": "main", "bpm": 110, "seed": 5, "key": "fm",
     "sections": [sec("intro", 4, 0), sec("a", 12, 2), sec("break", 4, 1), sec("b", 16, 3),
                  sec("outro", 4, 1)]},
    {"id": "sturmfront", "title": "Sturmfront", "role": "main", "bpm": 140, "seed": 6, "key": "em",
     "sections": [sec("intro", 4, 1), sec("drop", 16, 3), sec("break", 4, 0), sec("drop2", 20, 3),
                  sec("outro", 4, 1)]},
    {"id": "ausklang", "title": "Ausklang", "role": "cooldown", "bpm": 90, "seed": 7, "key": "am",
     "sections": [sec("intro", 4, 0), sec("a", 16, 1), sec("b", 8, 0), sec("outro", 4, 0)]},
]


def make_sfx():
    rng = np.random.default_rng(7)
    os.makedirs(os.path.join(ROOT, "sfx"), exist_ok=True)
    # Musical hit: a soft mallet pluck on C5 (MIDI 72). The game repitches it
    # to a chord tone of the current bar.
    n = int(0.35 * SR)
    t = np.arange(n) / SR
    f = note_freq(72)
    pluck = (np.sin(2 * np.pi * f * t) + 0.35 * np.sin(2 * np.pi * 2 * f * t) * np.exp(-t * 18)
             + 0.12 * np.sin(2 * np.pi * 3.01 * f * t) * np.exp(-t * 30))
    pluck *= np.exp(-t * 9) * np.minimum(1, t / 0.002)
    write_wav(os.path.join(ROOT, "sfx", "hit_pluck.wav"), pluck * 0.6)
    # Body of the hit: a short, round low thump (no harsh noise).
    n = int(0.12 * SR)
    t = np.arange(n) / SR
    thud = np.sin(2 * np.pi * np.cumsum(90 + 140 * np.exp(-t * 60)) / SR) * np.exp(-t * 32)
    thud += rng.uniform(-1, 1, n) * np.exp(-t * 120) * 0.08
    write_wav(os.path.join(ROOT, "sfx", "hit_thud.wav"), thud * 0.7)
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    bump = np.sin(2 * np.pi * (120 - 150 * t) * t) * np.exp(-t * 10) + rng.uniform(-1, 1, n) * np.exp(-t * 25) * 0.3
    write_wav(os.path.join(ROOT, "sfx", "bump.wav"), bump * 0.7)
    n = int(0.18 * SR)
    t = np.arange(n) / SR
    select = np.sin(2 * np.pi * 660 * t) * np.exp(-t * 20) + np.sin(2 * np.pi * 990 * t) * np.exp(-t * 25) * 0.5
    write_wav(os.path.join(ROOT, "sfx", "select.wav"), select * 0.5)


def encode(wav_path):
    """Compress to Ogg Vorbis with ffmpeg if available, else keep the WAV."""
    import shutil
    import subprocess

    if not shutil.which("ffmpeg"):
        return wav_path
    ogg = wav_path[:-4] + ".ogg"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", "4", ogg],
                   check=True)
    os.remove(wav_path)
    return ogg


def main():
    out = os.path.join(ROOT, "music")
    os.makedirs(out, exist_ok=True)
    for old in os.listdir(out):
        if old.endswith((".wav", ".ogg", ".json", ".import")):
            os.remove(os.path.join(out, old))
    index = []
    for tr in TRACKS:
        audio, length = render(tr["sections"], tr["bpm"], tr["seed"], PROGRESSIONS[tr["key"]])
        wav = os.path.join(out, tr["id"] + ".wav")
        write_wav(wav, audio)
        path = encode(wav)
        index.append({
            "id": tr["id"],
            "title": tr["title"],
            "role": tr["role"],
            "bpm": tr["bpm"],
            "length": round(length, 3),
            "audio": "res://music/" + os.path.basename(path),
            "sections": [{"bars": s["bars"], "energy": s["energy"]} for s in tr["sections"]],
            "chords": PROGRESSIONS[tr["key"]],
        })
        print("%-13s %3d BPM  %5.1f s" % (tr["title"], tr["bpm"], length))
    with open(os.path.join(out, "tracks.json"), "w") as f:
        json.dump(index, f, indent=1)
    make_sfx()


if __name__ == "__main__":
    main()
