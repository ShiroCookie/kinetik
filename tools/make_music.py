#!/usr/bin/env python3
"""Generates the game's music tracks and sound effects.

Every track consists of two files that play in sync: the song itself and a
"_boost" layer (melody, extra percussion) that the game fades in with the
combo. Output: music/*.ogg, music/tracks.json and the sound effects in sfx/.
Run from the project root:  python3 tools/make_music.py
With --new only tracks without files are rendered.
"""
import json
import multiprocessing
import os
import sys

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))


def note_freq(midi):
    return 440.0 * 2 ** ((midi - 69) / 12)


def times(length):
    return np.arange(int(length * SR)) / SR


# ---------- sounds ----------------------------------------------------------

_cache = {}


def cached(fn):
    """Notes repeat a lot, so every sound is computed only once."""
    def wrapper(*args):
        key = (fn.__name__,) + args
        if key not in _cache:
            _cache[key] = fn(*args)
        return _cache[key]
    return wrapper


@cached
def kick():
    t = times(0.36)
    phase = 2 * np.pi * np.cumsum(47 + 130 * np.exp(-t * 34)) / SR
    click = np.exp(-t * 400) * 0.3
    return np.tanh(np.sin(phase) * np.exp(-t * 7.5) * 1.5) * 0.85 + click


@cached
def snare(seed):
    rng = np.random.default_rng(seed)
    t = times(0.26)
    noise = rng.uniform(-1, 1, len(t))
    noise = np.diff(noise, prepend=0) * 0.6 + noise * 0.4
    return noise * np.exp(-t * 17) * 0.42 + np.sin(2 * np.pi * 190 * t) * np.exp(-t * 28) * 0.35


@cached
def clap(seed):
    rng = np.random.default_rng(seed)
    t = times(0.22)
    noise = np.diff(rng.uniform(-1, 1, len(t)), prepend=0)
    env = sum(np.exp(-np.maximum(t - d, 0) * 90) * (t >= d) for d in (0, 0.011, 0.022)) * 0.4
    return noise * (env + np.exp(-t * 20) * 0.5) * 0.35


@cached
def hat(seed, open_):
    rng = np.random.default_rng(seed)
    t = times(0.22 if open_ else 0.06)
    noise = np.diff(np.diff(rng.uniform(-1, 1, len(t)), prepend=0), prepend=0)
    return noise * np.exp(-t * (16 if open_ else 75)) * 0.09


@cached
def crash():
    rng = np.random.default_rng(99)
    t = times(2.2)
    noise = np.diff(rng.uniform(-1, 1, len(t)), prepend=0)
    return noise * np.exp(-t * 2.2) * 0.16


@cached
def riser(length):
    """Noise and a tone that rise into the next section."""
    rng = np.random.default_rng(98)
    t = times(length)
    x = t / length
    noise = rng.uniform(-1, 1, len(t))
    noise = np.diff(noise, prepend=0) * x + noise * (1 - x) * 0.15
    sweep = np.sin(2 * np.pi * np.cumsum(180 * 2 ** (x * 3)) / SR)
    return (noise * 0.16 + sweep * 0.05) * x ** 2


def saw(freq, t, bright, detune=0.0, phase=0.0):
    """Band-limited saw. bright: how slowly the overtones fall off (0..1)."""
    out = np.zeros(len(t))
    for k in range(1, 24):
        f = freq * (1 + detune) * k
        if f > 13000:
            break
        out += np.sin(2 * np.pi * f * t + phase * k) / k ** (2.4 - 1.4 * bright)
    return out


def shape(t, length, attack, release):
    return np.minimum(1, t / attack) * np.clip((length - t) / release, 0, 1)


@cached
def bass_note(midi, length, sound):
    t = times(length)
    f = note_freq(midi)
    sub = np.sin(2 * np.pi * f * t)
    if sound == "round":
        body = sub + 0.4 * np.sin(4 * np.pi * f * t) * np.exp(-t * 8)
    elif sound == "saw":
        # The filter closes during the note: bright start, dark end.
        close = np.exp(-t * 11)
        body = sub * 0.8 + saw(f, t, 0.75) * 0.42 * close + saw(f, t, 0.2) * 0.3
    else:  # "fm": metallic growl
        body = sub * 0.6 + np.sin(2 * np.pi * f * t + 2.6 * np.exp(-t * 7) * np.sin(4 * np.pi * f * t)) * 0.7
    return np.tanh(body * np.exp(-t * 2.5)) * shape(t, length, 0.004, 0.02) * 0.36


@cached
def arp_note(midi, length, sound):
    t = times(length)
    f = note_freq(midi)
    if sound == "glass":
        out = np.sin(2 * np.pi * f * t + 1.6 * np.exp(-t * 14) * np.sin(2 * np.pi * f * 3.5 * t)) * np.exp(-t * 8)
    elif sound == "square":
        out = sum(np.sin(2 * np.pi * f * k * t) / k for k in (1, 3, 5, 7)) * np.exp(-t * 11) * 0.9
    else:  # "pluck"
        out = saw(f, t, 0.8) * np.exp(-t * 22) * 0.7 + saw(f, t, 0.1) * np.exp(-t * 7) * 0.5
    return out * shape(t, length, 0.003, 0.02) * 0.105


@cached
def lead_note(midi, length, sound):
    t = times(length)
    f = note_freq(midi)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 5.5 * t) * np.minimum(1, t / 0.3)
    ph = 2 * np.pi * np.cumsum(f * vib) / SR
    if sound == "bell":
        out = (np.sin(ph) + 0.5 * np.sin(2.76 * ph) * np.exp(-t * 9) + 0.3 * np.sin(5.4 * ph) * np.exp(-t * 16)) * np.exp(-t * 3.2)
    elif sound == "chip":
        out = np.tanh(np.sin(ph) * 5) * 0.55 * np.exp(-t * 1.5)
    else:  # "saw": three detuned voices
        out = sum(saw(f, t, 0.62, d, p) for d, p in ((-0.005, 0.3), (0, 1.1), (0.006, 2.2))) * 0.3 * np.exp(-t * 1.0)
    return out * shape(t, length, 0.008, 0.06) * 0.15


@cached
def pad_chord(midis, length, side):
    """Wide pad: left and right use different detuning and phases."""
    t = times(length)
    out = np.zeros(len(t))
    for i, m in enumerate(midis):
        for d in (-0.004, 0.003):
            out += saw(note_freq(m), t, 0.28, d * (1 if side else -1.3), i * 1.7 + side * 0.9 + d * 200)
    return out * shape(t, length, 0.25, 0.25) * 0.032


# ---------- mixing ----------------------------------------------------------

def add(buf, sig, start, gain=1.0, pan=0.0):
    """pan: -1 left .. 1 right."""
    i = int(start * SR)
    if i >= len(buf) or i < 0:
        return
    j = min(len(buf), i + len(sig))
    buf[i:j, 0] += sig[: j - i] * gain * min(1.0, 1.0 - pan)
    buf[i:j, 1] += sig[: j - i] * gain * min(1.0, 1.0 + pan)


def reverb(buf, seconds, seed=5):
    """Convolution with decaying stereo noise."""
    rng = np.random.default_rng(seed)
    t = times(seconds)
    size = 1 << int(np.ceil(np.log2(len(buf) + len(t))))
    out = np.zeros_like(buf)
    for ch in range(2):
        ir = rng.normal(0, 1, len(t)) * np.exp(-t * 5.5 / seconds)
        ir = np.convolve(ir, np.ones(6) / 6, "same")  # darker tail
        ir /= np.sqrt(np.sum(ir ** 2))
        out[:, ch] = np.fft.irfft(np.fft.rfft(buf[:, ch], size) * np.fft.rfft(ir, size), size)[: len(buf)]
    return out


def echo(buf, delay, feedback=0.42, taps=4):
    """Ping-pong echo."""
    out = np.zeros_like(buf)
    d = int(delay * SR)
    src = buf
    for k in range(1, taps + 1):
        src = src[:, ::-1] * feedback
        out[d * k:] += src[: len(buf) - d * k]
    return out


def melody(rng, progression):
    """A 4-bar tune from chord tones and steps between them; phrase A A' twice."""
    rhythm = [[(0, 3), (3, 3), (6, 2), (8, 4), (12, 4)], [(0, 2), (2, 2), (4, 4), (8, 6), (14, 2)],
              [(0, 4), (4, 2), (6, 6), (12, 4)], [(0, 3), (3, 3), (6, 4), (10, 2), (12, 4)]]
    motif = rhythm[rng.integers(len(rhythm))]
    contour = [int(x) for x in rng.integers(0, 3, len(motif))]
    out = []
    for b in range(4):
        chord = progression[b][1]
        for k, (start, dur) in enumerate(motif):
            m = chord[(contour[k] + (b == 3 and k > 2)) % 3] + 24
            while m > 84:
                m -= 12
            out.append((b * 16 + start, dur, m))
    return out


def render(track):
    """Returns (base, boost, length). boost is the layer the game fades in with
    the combo: lead melody, octave arpeggio and extra percussion."""
    st = track["style"]
    progression = PROGRESSIONS[track["key"]]
    rng = np.random.default_rng(track["seed"])
    beat = 60.0 / track["bpm"]
    s16 = beat / 4
    bar = beat * 4
    bars = [s["energy"] for s in track["sections"] for _ in range(s["bars"])]
    starts = np.cumsum([0] + [s["bars"] for s in track["sections"]])[:-1]
    n = int((len(bars) * bar + 2.5) * SR)
    drums, low, mid, pads, wet = (np.zeros((n, 2)) for _ in range(5))
    lead, perc = np.zeros((n, 2)), np.zeros((n, 2))
    duck = np.ones(n)
    tune = melody(rng, progression)

    def do_kick(t, gain=1.0):
        add(drums, kick(), t, gain)
        i = int(t * SR)
        d = 1 - 0.62 * gain * np.exp(-times(0.4) * 11)
        j = min(n, i + len(d))
        duck[i:j] = np.minimum(duck[i:j], d[: j - i])

    for b, energy in enumerate(bars):
        t0 = b * bar
        root, chord = progression[b % 4]
        chord = tuple(chord)
        on = ENERGY_PARTS[energy]
        following = bars[b + 1] if b + 1 < len(bars) else energy
        lift = following >= energy + 2  # a drop comes next
        if b in starts and energy >= 2:
            add(drums, crash(), t0)
        if lift:
            add(pads, riser(round(bar, 4)), t0)
        if "kick" in on:
            for s in st["kick"]:
                if not (lift and s >= 8):
                    do_kick(t0 + s * s16)
        if "snare" in on:
            for q in (1, 3):
                add(drums, snare(int(rng.integers(4))), t0 + q * beat)
                add(wet, snare(1), t0 + q * beat, 0.25)
        if lift or (energy >= 2 and b % 8 == 7):
            # Roll into the next section.
            steps = range(8, 16) if lift else (13, 14, 15)
            for s in steps:
                add(drums, snare(int(rng.integers(4))), t0 + s * s16, 0.25 + 0.06 * (s - 8))
        if "hats" in on:
            for q in range(4):
                add(drums, hat(int(rng.integers(6)), energy >= 2), t0 + q * beat + beat / 2, 1.0, 0.15)
                add(drums, hat(int(rng.integers(6)), False), t0 + q * beat, 0.5, -0.15)
        if "hats16" in on:
            for s in range(1, 16, 2):
                add(drums, hat(int(rng.integers(6)), False), t0 + s * s16, 0.45, 0.35 if s % 4 == 1 else -0.35)
        if "bass" in on:
            for start, dur, octave in st["bass"]:
                add(low, bass_note(root + 12 * octave, round(dur * s16 * 0.95, 4), st["bass_sound"]), t0 + start * s16)
        if "arp" in on:
            for s in range(16):
                k = st["arp"][s % len(st["arp"])]
                if k is None:
                    continue
                m = chord[k % 3] + 12 + 12 * (k // 3)
                add(mid, arp_note(m, round(s16 * 1.8, 4), st["arp_sound"]), t0 + s * s16, 1.0, 0.45 if s % 2 else -0.45)
        if "pad" in on:
            for side in (0, 1):
                sig = pad_chord(chord, round(bar + 0.2, 4), side)
                add(pads, sig, t0, 1.0, 1.0 if side else -1.0)

        # Boost layer. Calm sections get only soft, long notes.
        for start, dur, m in tune:
            if start // 16 != b % 4:
                continue
            calm = energy == 0
            if calm and start % 8:
                continue
            length = round(dur * s16 * (1.8 if calm else 0.95), 4)
            add(lead, lead_note(m, length, st["lead"]), t0 + (start % 16) * s16, 0.5 if calm else 1.0, 0.1)
        if energy >= 1:
            for s in range(16):
                accent = 0.8 if s % 4 == 2 else 0.35
                add(perc, hat(6 + s % 4, False), t0 + s * s16, accent, 0.6 if s % 2 else -0.6)
            for q in (1, 3):
                add(perc, clap(int(rng.integers(3))), t0 + q * beat, 0.7)
        if energy >= 2:
            for s in range(0, 16, 2):
                add(lead, arp_note(chord[(s // 2) % 3] + 24, round(s16 * 2.5, 4), "glass"), t0 + s * s16, 0.55, -0.7 if s % 4 else 0.7)

    d = duck[:, None]
    wet += mid * 0.35 + pads * 0.3
    base = drums + low * (0.35 + 0.65 * d) + (mid + echo(mid, beat * 0.75) * 0.5) * d + pads * d + reverb(wet, 1.6) * 0.5 * d
    lead_wet = lead + echo(lead, beat * 0.75) * 0.6
    boost = (lead_wet + reverb(lead_wet, 2.0) * 0.45) * (0.3 + 0.7 * d) + perc
    level = np.max(np.abs(base)) or 1.0
    # Same gain for both, so the layer keeps its place in the mix.
    base = np.tanh(base / level * 1.7) * 0.72
    boost = np.tanh(boost / level * 3.0) * 0.72
    return base, boost, len(bars) * bar


def write_wav(path, data):
    import wave

    data = np.atleast_2d(data.T).T
    pcm = (np.clip(data, -1, 1) * 32767).astype("<i2")
    with wave.open(path, "wb") as w:
        w.setnchannels(data.shape[1])
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())


# ---------- tracks ----------------------------------------------------------
# Beat maps are no longer written here: the game builds them at runtime
# (scripts/map_gen.gd) from each track's BPM and section energies, so every
# track can be played in every mode. Energy: 0 calm, 1 groove, 2 full, 3 peak.

ENERGY_PARTS = {
    0: {"pad", "hats"},
    1: {"kick", "hats", "bass", "pad"},
    2: {"kick", "snare", "hats", "bass", "arp"},
    3: {"kick", "snare", "hats", "hats16", "bass", "arp", "pad"},
}

PROGRESSIONS = {
    "am": [(45, [57, 60, 64]), (41, [53, 57, 60]), (48, [55, 60, 64]), (43, [55, 59, 62])],
    "em": [(40, [52, 55, 59]), (36, [48, 52, 55]), (43, [55, 59, 62]), (38, [50, 54, 57])],
    "dm": [(38, [50, 53, 57]), (46, [50, 53, 58]), (41, [53, 57, 60]), (45, [52, 57, 61])],
    "c": [(36, [48, 52, 55]), (43, [55, 59, 62]), (45, [57, 60, 64]), (41, [53, 57, 60])],
    "gm": [(43, [55, 58, 62]), (39, [51, 55, 58]), (46, [50, 53, 58]), (41, [53, 57, 60])],
    "bm": [(47, [54, 59, 62]), (43, [55, 59, 62]), (38, [50, 54, 57]), (45, [52, 57, 61])],
    "f": [(41, [53, 57, 60]), (38, [50, 53, 57]), (46, [50, 53, 58]), (36, [48, 52, 55])],
    "fm": [(41, [53, 56, 60]), (37, [49, 53, 56]), (44, [56, 60, 63]), (39, [51, 55, 58])],
}


# Drum, bass and arpeggio steps are sixteenths. bass: (start, length, octave).
# arp: chord tone index, 3..5 = one octave higher, None = rest.
FOUR = [0, 4, 8, 12]
STYLES = {
    "soft": {"kick": FOUR, "bass": [(0, 6, 0), (8, 4, 0), (12, 4, 1)], "bass_sound": "round",
             "arp": [0, None, 1, None, 2, None, 1, None], "arp_sound": "glass", "lead": "bell"},
    "synthwave": {"kick": FOUR, "bass": [(s, 2, s % 4 // 2) for s in range(0, 16, 2)], "bass_sound": "saw",
                  "arp": [0, 1, 2, 3, 2, 1, 2, 1], "arp_sound": "square", "lead": "saw"},
    "deep": {"kick": FOUR, "bass": [(2, 2, 0), (6, 2, 0), (10, 2, 0), (13, 1, 1), (14, 2, 0)], "bass_sound": "round",
             "arp": [0, None, None, 2, None, None, 1, None], "arp_sound": "pluck", "lead": "bell"},
    "peak": {"kick": FOUR, "bass": [(s, 1, 0) for s in range(16) if s % 4], "bass_sound": "saw",
             "arp": [0, 2, 1, 3, 0, 2, 4, 3], "arp_sound": "pluck", "lead": "saw"},
    "glass": {"kick": FOUR, "bass": [(0, 3, 0), (3, 3, 0), (6, 2, 1), (8, 3, 0), (11, 3, 0), (14, 2, 1)], "bass_sound": "round",
              "arp": [0, 1, 2, 3, 4, 5, 4, 3], "arp_sound": "glass", "lead": "chip"},
    "night": {"kick": [0, 4, 7, 8, 12], "bass": [(0, 4, 0), (4, 2, 0), (7, 1, 1), (8, 4, 0), (12, 2, 1), (14, 2, 0)],
              "bass_sound": "fm", "arp": [2, None, 1, 0, None, 1, 2, None], "arp_sound": "square", "lead": "saw"},
    "storm": {"kick": [0, 4, 8, 12, 14], "bass": [(0, 2, 0), (2, 1, 0), (3, 1, 1), (4, 2, 0), (6, 2, 0), (8, 2, 0), (10, 1, 0), (11, 1, 1), (12, 2, 0), (14, 2, 1)],
              "bass_sound": "fm", "arp": [3, 2, 1, 0, 3, 2, 1, 4], "arp_sound": "pluck", "lead": "chip"},
    # Disco: octave bass, offbeat chords, open hats.
    "disco": {"kick": FOUR, "bass": [(s, 2, s // 2 % 2) for s in range(0, 16, 2)], "bass_sound": "round",
              "arp": [None, None, 3, None, None, 4, 5, None], "arp_sound": "pluck", "lead": "bell"},
    # Broken beat instead of four on the floor.
    "breaks": {"kick": [0, 6, 10], "bass": [(0, 3, 0), (3, 1, 1), (6, 2, 0), (10, 3, 0), (13, 1, 1), (14, 2, 0)],
               "bass_sound": "fm", "arp": [0, None, 2, None, 3, None, 2, 1], "arp_sound": "glass", "lead": "saw"},
    # Trance: rolling bass between the kicks, fast wide arpeggio.
    "trance": {"kick": FOUR, "bass": [(s, 2, 0) for s in (2, 6, 10, 14)], "bass_sound": "saw",
               "arp": [0, 3, 1, 4, 2, 5, 1, 3], "arp_sound": "pluck", "lead": "saw"},
    # Industrial: hammering kicks and a metallic growl, hardly any melody.
    "steel": {"kick": [0, 4, 8, 10, 12], "bass": [(0, 1, 0), (1, 1, 0), (3, 2, 0), (6, 1, 1), (8, 1, 0), (9, 1, 0), (11, 2, 0), (14, 1, 1)],
              "bass_sound": "fm", "arp": [0, None, None, 0, None, None, 3, None], "arp_sound": "square", "lead": "chip"},
}


def sec(name, bars, energy):
    return {"name": name, "bars": bars, "energy": energy}


TRACKS = [
    {"id": "morgenlicht", "title": "Morgenlicht", "role": "warmup", "bpm": 100, "seed": 11, "key": "c", "style": STYLES["soft"],
     "sections": [sec("intro", 4, 0), sec("a", 12, 1), sec("b", 12, 1), sec("c", 8, 2), sec("outro", 4, 0)]},
    {"id": "neon_puls", "title": "Neon-Puls", "role": "main", "bpm": 128, "seed": 1, "key": "am", "style": STYLES["synthwave"],
     "sections": [sec("intro", 4, 0), sec("build", 8, 1), sec("drop", 16, 3), sec("break", 4, 0),
                  sec("drop2", 12, 3), sec("outro", 4, 1)]},
    {"id": "tiefgang", "title": "Tiefgang", "role": "main", "bpm": 116, "seed": 2, "key": "em", "style": STYLES["deep"],
     "sections": [sec("intro", 4, 0), sec("main", 12, 2), sec("break", 4, 0), sec("main2", 16, 3),
                  sec("outro", 4, 1)]},
    {"id": "hochspannung", "title": "Hochspannung", "role": "main", "bpm": 136, "seed": 3, "key": "dm", "style": STYLES["peak"],
     "sections": [sec("intro", 4, 0), sec("build", 8, 2), sec("drop", 16, 3), sec("break", 4, 1),
                  sec("drop2", 16, 3), sec("outro", 4, 1)]},
    {"id": "glasfaser", "title": "Glasfaser", "role": "main", "bpm": 122, "seed": 4, "key": "c", "style": STYLES["glass"],
     "sections": [sec("intro", 4, 0), sec("a", 8, 1), sec("b", 16, 2), sec("break", 4, 0),
                  sec("c", 16, 3), sec("outro", 4, 1)]},
    {"id": "nachtfahrt", "title": "Nachtfahrt", "role": "main", "bpm": 110, "seed": 5, "key": "fm", "style": STYLES["night"],
     "sections": [sec("intro", 4, 0), sec("a", 12, 2), sec("break", 4, 1), sec("b", 16, 3),
                  sec("outro", 4, 1)]},
    {"id": "sturmfront", "title": "Sturmfront", "role": "main", "bpm": 140, "seed": 6, "key": "em", "style": STYLES["storm"],
     "sections": [sec("intro", 4, 1), sec("drop", 16, 3), sec("break", 4, 0), sec("drop2", 20, 3),
                  sec("outro", 4, 1)]},
    {"id": "discokugel", "title": "Discokugel", "role": "main", "bpm": 118, "seed": 8, "key": "f", "style": STYLES["disco"],
     "sections": [sec("intro", 4, 0), sec("a", 8, 2), sec("b", 12, 3), sec("break", 4, 1), sec("c", 16, 3), sec("outro", 4, 1)]},
    {"id": "bruchwerk", "title": "Bruchwerk", "role": "main", "bpm": 130, "seed": 9, "key": "gm", "style": STYLES["breaks"],
     "sections": [sec("intro", 4, 0), sec("build", 8, 1), sec("drop", 16, 3), sec("break", 4, 0), sec("drop2", 16, 3), sec("outro", 4, 1)]},
    {"id": "hoehenflug", "title": "Höhenflug", "role": "main", "bpm": 138, "seed": 10, "key": "bm", "style": STYLES["trance"],
     "sections": [sec("intro", 4, 0), sec("build", 12, 2), sec("break", 4, 0), sec("drop", 20, 3), sec("outro", 8, 1)]},
    {"id": "stahlwerk", "title": "Stahlwerk", "role": "main", "bpm": 125, "seed": 12, "key": "dm", "style": STYLES["steel"],
     "sections": [sec("intro", 4, 1), sec("a", 12, 2), sec("drop", 12, 3), sec("break", 4, 0), sec("drop2", 12, 3), sec("outro", 4, 1)]},
    {"id": "ausklang", "title": "Ausklang", "role": "cooldown", "bpm": 90, "seed": 7, "key": "am", "style": STYLES["soft"],
     "sections": [sec("intro", 4, 0), sec("a", 16, 1), sec("b", 8, 0), sec("outro", 4, 0)]},
]


def band_noise(rng, n, low, high):
    spec = np.fft.rfft(rng.normal(0, 1, n))
    f = np.fft.rfftfreq(n, 1 / SR)
    # Soft band edges, hard ones would ring.
    spec *= np.exp(-(np.maximum(low - f, 0) / (low * 0.35)) ** 2) * np.exp(-(np.maximum(f - high, 0) / (high * 0.35)) ** 2)
    out = np.fft.irfft(spec, n)
    return out / np.max(np.abs(out))


def punch(rng, pitch, snap):
    """Glove on a pad: a dry smack, a short knock and a body. No clear note, so
    it fits every song. Most of it lies above 200 Hz, because the small speakers
    of a headset hardly play anything below."""
    t = times(0.3)
    n = len(t)
    body = np.sin(2 * np.pi * np.cumsum(pitch * (1 + 1.6 * np.exp(-t * 45))) / SR) * np.exp(-t * 34)
    knock = band_noise(rng, n, 260, 750) * np.exp(-t * 38)
    smack = band_noise(rng, n, 1300, 4200) * np.exp(-t * 75)
    air = band_noise(rng, n, 500, 2500) * np.exp(-t * 26)
    out = body * 0.5 + knock * 1.1 + snap * smack * 1.0 + air * 0.16
    return np.tanh(out * 1.3) * np.minimum(1, t / 0.0012) * np.clip((0.3 - t) / 0.05, 0, 1) * 0.75


def make_sfx():
    rng = np.random.default_rng(7)
    os.makedirs(os.path.join(ROOT, "sfx"), exist_ok=True)
    # Several versions, so a fast series does not sound like a machine gun.
    for i, pitch in enumerate((118, 127, 109, 122)):
        write_wav(os.path.join(ROOT, "sfx", "punch_%d.wav" % (i + 1)), punch(rng, pitch, 1.0))
    write_wav(os.path.join(ROOT, "sfx", "punch_soft.wav"), punch(rng, 100, 0.12) * 0.75)
    # Musical accent on C5 (MIDI 72), repitched to the current chord: a pure,
    # soft tone that sits behind the punch.
    t = times(0.7)
    f = note_freq(72)
    tone_ = np.sin(2 * np.pi * f * t) * np.exp(-t * 7) + 0.25 * np.sin(4 * np.pi * f * t) * np.exp(-t * 16)
    write_wav(os.path.join(ROOT, "sfx", "tone.wav"), tone_ * np.minimum(1, t / 0.004) * np.clip((0.7 - t) / 0.1, 0, 1) * 0.6)
    n = int(0.3 * SR)
    t = np.arange(n) / SR
    bump = np.sin(2 * np.pi * (120 - 150 * t) * t) * np.exp(-t * 10) + rng.uniform(-1, 1, n) * np.exp(-t * 25) * 0.3
    write_wav(os.path.join(ROOT, "sfx", "bump.wav"), bump * 0.7)


def make_sfx_jingles():
    """Synth sounds for the menu, the countdown and the end of a session."""
    def play(notes, length, sound="bell", gain=2.2):
        buf = np.zeros((int(length * SR), 2))
        for start, m, dur in notes:
            add(buf, lead_note(m, dur, sound), start, gain)
        return np.tanh(buf + reverb(buf, 1.2) * 0.35) * 0.8

    out = lambda name, data: write_wav(os.path.join(ROOT, "sfx", name + ".wav"), data)
    out("tick", play([(0, 76, 0.12)], 0.35, "chip", 1.2))
    out("go", play([(0, 88, 0.3), (0, 81, 0.3)], 0.8, "chip", 1.0))
    out("select", play([(0, 76, 0.2), (0.06, 83, 0.3)], 0.7))
    out("back", play([(0, 79, 0.2), (0.06, 72, 0.3)], 0.7))
    out("guard", play([(0, 57, 0.5), (0, 64, 0.5), (0.0, 69, 0.5)], 0.9, "bell", 1.8))
    out("finish", play([(0, 60, 0.3), (0.15, 64, 0.3), (0.3, 67, 0.3), (0.45, 72, 1.6), (0.45, 67, 1.6), (0.45, 64, 1.6),
                        (0.75, 79, 1.2), (0.9, 84, 1.4)], 3.0, "saw", 0.9))


def make_sfx_finale():
    """The big orb at the end of a block: it comes, gets hit and bursts."""
    rng = np.random.default_rng(21)
    out = lambda name, data: write_wav(os.path.join(ROOT, "sfx", name + ".wav"), data)

    # Two seconds of rising air; the game fits the length to one bar.
    t = times(2.0)
    n = len(t)
    x = t / 2.0
    low, high = band_noise(rng, n, 300, 900), band_noise(rng, n, 1800, 6000)
    hum = np.sin(2 * np.pi * np.cumsum(110 * 2 ** (x * 2)) / SR)
    flutter = 1 - 0.45 * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(4 + 12 * x) / SR))
    rise = (low * (1 - x) * 0.6 + high * x * 0.7 + hum * 0.3) * flutter * x ** 1.8
    out("finale_rise", rise * np.clip((2.0 - t) / 0.03, 0, 1) * 0.6)

    # A punch with more weight and a crack like breaking glass, without a clear
    # note. Two versions that take turns.
    for i, pitch in enumerate((92, 101)):
        t = times(0.42)
        n = len(t)
        body = np.sin(2 * np.pi * np.cumsum(pitch * (1 + 2.0 * np.exp(-t * 40))) / SR) * np.exp(-t * 17)
        knock = band_noise(rng, n, 220, 700) * np.exp(-t * 28)
        smack = band_noise(rng, n, 1500, 5000) * np.exp(-t * 70)
        crack = np.zeros(n)
        for at in np.sort(rng.uniform(0.0, 0.16, 7)):
            k = int(at * SR)
            crack[k:] += band_noise(rng, n - k, 2500, 8000) * np.exp(-t[: n - k] * 180) * rng.uniform(0.3, 0.8) * (1 - at * 4)
        hit = np.tanh((body * 0.9 + knock * 1.0 + smack * 0.8 + crack * 0.5) * 1.3)
        out("finale_hit_%d" % (i + 1), hit * np.minimum(1, t / 0.0012) * np.clip((0.42 - t) / 0.08, 0, 1) * 0.8)

    # The burst: a drop into the bass with overtones (small speakers play only
    # those), a blast and a long bright tail.
    t = times(2.6)
    n = len(t)
    ph = 2 * np.pi * np.cumsum(38 + 120 * np.exp(-t * 9)) / SR
    boom = np.tanh((np.sin(ph) + 0.45 * np.sin(2 * ph) + 0.25 * np.sin(3 * ph)) * 1.8) * np.exp(-t * 2.4)
    blast = band_noise(rng, n, 180, 1400) * np.exp(-t * 7)
    boom = np.tanh((boom * 0.75 + blast * 1.0) * 1.2) * np.minimum(1, t / 0.002)
    wide = np.stack([boom + 0.55 * band_noise(rng, n, 2500, 9000) * np.exp(-t * 2.6) for _ in range(2)], axis=1)
    out("finale_boom", wide / np.max(np.abs(wide)) * np.clip((2.6 - t) / 0.4, 0, 1)[:, None] * 0.9)

    # The chord on top: root, fifth and octaves of A, so it fits major and minor.
    buf = np.zeros((int(2.6 * SR), 2))
    for k, m in enumerate((57, 64, 69, 76, 81)):
        add(buf, lead_note(m, 2.0, "saw"), k * 0.012, 1.0, (-0.4, 0.4)[k % 2])
        add(buf, lead_note(m + 12, 1.6, "bell"), k * 0.05, 0.8, (0.5, -0.5)[k % 2])
    buf = np.tanh((buf + reverb(buf, 2.0) * 0.4) * 1.6)
    t = times(2.6)[: len(buf)]
    out("finale_chord", buf / np.max(np.abs(buf)) * np.clip((2.6 - t) / 0.5, 0, 1)[:, None] * 0.7)


def make_sfx_extras():
    """The armoured target, burst or only cracked, and the head under the rope."""
    rng = np.random.default_rng(33)
    out = lambda name, data: write_wav(os.path.join(ROOT, "sfx", name + ".wav"), data)

    def clang(t, freqs, decay):
        """Struck metal: tones that do not belong together, the high ones fade first."""
        return sum(np.sin(2 * np.pi * f * t + k) * np.exp(-t * decay * (1 + 0.5 * k)) / (1 + 0.4 * k) for k, f in enumerate(freqs))

    # Burst: a deep blow with overtones, breaking metal and plates that rattle away.
    t = times(1.1)
    n = len(t)
    ph = 2 * np.pi * np.cumsum(58 + 150 * np.exp(-t * 22)) / SR
    body = np.tanh((np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph)) * 1.6) * np.exp(-t * 7)
    blast = band_noise(rng, n, 220, 1500) * np.exp(-t * 16)
    smack = band_noise(rng, n, 1500, 5500) * np.exp(-t * 55)
    metal = clang(t, (311, 467, 743, 1129, 1693), 9) * 0.22
    rattle = np.zeros(n)
    for at in np.sort(rng.uniform(0.07, 0.6, 9)):
        k = int(at * SR)
        ts = t[: n - k]
        rattle[k:] += clang(ts, rng.uniform(700, 3200, 3), 40) * rng.uniform(0.1, 0.26) * (1 - at)
    burst = np.tanh((body * 1.0 + blast * 0.9 + smack * 0.8 + metal + rattle * 0.6) * 1.25)
    out("power_burst", burst * np.minimum(1, t / 0.0012) * np.clip((1.1 - t) / 0.25, 0, 1) * 0.85)

    # Crack: a dull knock on metal, much smaller.
    t = times(0.45)
    n = len(t)
    knock = band_noise(rng, n, 220, 800) * np.exp(-t * 34)
    dent = np.sin(2 * np.pi * np.cumsum(120 * (1 + 1.2 * np.exp(-t * 45))) / SR) * np.exp(-t * 24)
    crack = np.tanh((knock + dent * 0.6 + clang(t, (283, 431, 677), 17) * 0.3) * 1.1)
    out("power_crack", crack * np.minimum(1, t / 0.0012) * np.clip((0.45 - t) / 0.1, 0, 1) * 0.7)

    # Air rushing past: rises and falls.
    t = times(0.34)
    n = len(t)
    x = t / 0.34
    air = band_noise(rng, n, 500, 1400) * (1 - x) + band_noise(rng, n, 1400, 3600) * x
    out("swish", air * np.sin(np.pi * x) ** 2 * 0.5)


def make_menu_music():
    """A calm loop for the menu. The tail wraps around, so the loop is seamless."""
    beat = 60.0 / 84
    bar = beat * 4
    prog = PROGRESSIONS["am"]
    n = int(8 * bar * SR)
    buf = np.zeros((n + SR * 6, 2))
    for b in range(8):
        root, chord = prog[b % 4]
        for side in (0, 1):
            add(buf, pad_chord(tuple(chord), round(bar + 0.5, 4), side), b * bar, 1.5, 1.0 if side else -1.0)
        add(buf, bass_note(root, round(bar * 0.9, 4), "round"), b * bar, 0.5)
        for s, k in enumerate([0, 1, 2, 3, 2, 1, 4, 2]):
            m = chord[k % 3] + 12 + 12 * (k // 3)
            add(buf, arp_note(m, 0.7, "glass"), b * bar + s * beat / 2, 0.9, 0.5 if s % 2 else -0.5)
    buf += echo(buf, beat * 0.75) * 0.4
    buf += reverb(buf, 2.5) * 0.5
    loop = buf[:n]
    loop[: len(buf) - n] += buf[n:]
    return np.tanh(loop / np.max(np.abs(loop)) * 1.1) * 0.5


def encode(wav_path, quality):
    """Compress to Ogg Vorbis with ffmpeg if available, else keep the WAV."""
    import shutil
    import subprocess

    if not shutil.which("ffmpeg"):
        return wav_path
    ogg = wav_path[:-4] + ".ogg"
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav_path, "-c:a", "libvorbis", "-q:a", str(quality), ogg],
                   check=True)
    os.remove(wav_path)
    return ogg


def save(name, data, quality):
    wav = os.path.join(ROOT, "music", name + ".wav")
    write_wav(wav, data)
    return "res://music/" + os.path.basename(encode(wav, quality))


def make_track(track):
    files = ["res://music/%s%s.ogg" % (track["id"], x) for x in ("", "_boost")]
    if "--new" in sys.argv and all(os.path.exists(os.path.join(ROOT, f[6:])) for f in files):
        return files[0], files[1], sum(s["bars"] for s in track["sections"]) * 240.0 / track["bpm"]
    base, boost, length = render(track)
    return save(track["id"], base, 3), save(track["id"] + "_boost", boost, 2), length


def main():
    out = os.path.join(ROOT, "music")
    os.makedirs(out, exist_ok=True)
    for old in os.listdir(out):
        if "--new" not in sys.argv and old.endswith((".wav", ".ogg", ".json", ".import")):
            os.remove(os.path.join(out, old))
    index = []
    if "--new" not in sys.argv:
        save("menu", make_menu_music(), 3)
    with multiprocessing.Pool() as pool:
        results = pool.map(make_track, TRACKS)
    for tr, (audio, boost, length) in zip(TRACKS, results):
        index.append({
            "id": tr["id"],
            "title": tr["title"],
            "role": tr["role"],
            "bpm": tr["bpm"],
            "length": round(length, 3),
            "audio": audio,
            "boost": boost,
            "sections": [{"bars": s["bars"], "energy": s["energy"]} for s in tr["sections"]],
            "chords": PROGRESSIONS[tr["key"]],
        })
        print("%-13s %3d BPM  %5.1f s" % (tr["title"], tr["bpm"], length))
    with open(os.path.join(out, "tracks.json"), "w") as f:
        json.dump(index, f, indent=1)
    if "--new" not in sys.argv:
        make_sfx()
        make_sfx_jingles()
        make_sfx_finale()
        make_sfx_extras()


if __name__ == "__main__":
    if "--sfx" in sys.argv:  # only the sound effects, music stays untouched
        make_sfx()
        make_sfx_jingles()
        make_sfx_finale()
        make_sfx_extras()
    else:
        main()
