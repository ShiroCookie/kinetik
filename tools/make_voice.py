#!/usr/bin/env python3
"""Speaks the announcements in voice/<language>/*.ogg.

Needs:  pip install sherpa-onnx numpy, ffmpeg, and two voices from
https://github.com/k2-fsa/sherpa-onnx/releases/tag/tts-models (unpacked):
vits-piper-de_DE-thorsten-high and vits-piper-en_US-joe-medium.
Run from the project root:  python3 tools/make_voice.py <folder with the voices>
"""
import os
import subprocess
import sys

import numpy as np
import sherpa_onnx

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VOICES = {"de": ("vits-piper-de_DE-thorsten-high", "de_DE-thorsten-high.onnx", 1.12),
          "en": ("vits-piper-en_US-joe-medium", "en_US-joe-medium.onnx", 1.1)}
# id: (German, English). combo_N belongs to MapGen.COMBOS[N].
LINES = {
    "warmup": ("Aufwärmen. Ganz locker anfangen.", "Warm up. Nice and easy."),
    "rhythmus": ("Nächster Block: Rhythmus.", "Next up: rhythm."),
    "ausweichen": ("Nächster Block: Ausweichen.", "Next up: dodging."),
    "mix": ("Nächster Block: Mix.", "Next up: the mix."),
    "posen": ("Nächster Block: Posen.", "Next up: poses."),
    "kombi": ("Nächster Block: Kombinationen.", "Next up: combos."),
    "cooldown": ("Zum Schluss: locker auslaufen.", "Cool down. Take it easy."),
    "half": ("Halbzeit! Weiter so.", "Halfway there! Keep it up."),
    "sec30": ("Noch dreißig Sekunden!", "Thirty seconds left!"),
    "level_up": ("Stufe hoch!", "Level up!"),
    "level_down": ("Etwas ruhiger.", "Easing off a little."),
    "guard": ("Deckung hoch!", "Guard up!"),
    "pose": ("Mach die Pose nach!", "Match the pose!"),
    "streak_50": ("Fünfzig am Stück!", "Fifty in a row!"),
    "streak_100": ("Hundert am Stück!", "One hundred in a row!"),
    "done": ("Geschafft! Starkes Training.", "Workout complete. Great job!"),
    "record": ("Neuer Rekord!", "New record!"),
    "combo_0": ("Jab, Cross!", "Jab, cross!"),
    "combo_1": ("Jab, Jab, Cross!", "Jab, jab, cross!"),
    "combo_2": ("Jab, Cross, Haken!", "Jab, cross, hook!"),
    "combo_3": ("Haken, Haken!", "Hook, hook!"),
    "combo_4": ("Jab, Aufwärtshaken, Haken!", "Jab, uppercut, hook!"),
    "combo_5": ("Jab, Cross, Haken, Cross!", "Jab, cross, hook, cross!"),
    "combo_6": ("Aufwärts, Aufwärts, Haken!", "Uppercut, uppercut, hook!"),
    "combo_7": ("Jab, Cross, Haken, Aufwärts!", "Jab, cross, hook, uppercut!"),
}


def main(folder):
    for i, (lang, (name, model, speed)) in enumerate(VOICES.items()):
        d = os.path.join(folder, name)
        tts = sherpa_onnx.OfflineTts(sherpa_onnx.OfflineTtsConfig(model=sherpa_onnx.OfflineTtsModelConfig(
            vits=sherpa_onnx.OfflineTtsVitsModelConfig(model=os.path.join(d, model), tokens=os.path.join(d, "tokens.txt"),
                                                      data_dir=os.path.join(d, "espeak-ng-data")), num_threads=2)))
        out = os.path.join(ROOT, "voice", lang)
        os.makedirs(out, exist_ok=True)
        for key, texts in LINES.items():
            audio = tts.generate(texts[i], sid=0, speed=speed)
            x = np.array(audio.samples)
            loud = np.nonzero(np.abs(x) > 0.01)[0]
            x = x[max(0, loud[0] - 400): loud[-1] + 2500]  # no silence around it
            # Even loudness, a little compressed to be heard over the music.
            x = np.tanh(x / np.sqrt(np.mean(x ** 2)) * 0.22) * 0.9
            raw = (x * 32767).astype("<i2").tobytes()
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-f", "s16le", "-ar", str(audio.sample_rate), "-ac", "1", "-i", "-",
                            "-c:a", "libvorbis", "-q:a", "3", os.path.join(out, key + ".ogg")], input=raw, check=True)
            print(lang, key, "%.1f s" % (len(x) / audio.sample_rate))


if __name__ == "__main__":
    main(sys.argv[1])
