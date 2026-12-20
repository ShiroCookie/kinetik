# Kinetik

Ein Open-Source-VR-Fitnessspiel für PC-VR und die Steam Frame, gebaut mit
[Godot 4.6](https://godotengine.org) und OpenXR.

Du schlägst im Takt der Musik auf Ziele, duckst dich unter Balken durch und
weichst Wänden aus. Musik, Beat-Maps und Soundeffekte erzeugt ein Skript im
Projekt selbst, es gibt also keine Lizenzprobleme.

![Menü](docs/menu.png)
![Rhythmus-Modus](docs/rhythmus.png)
![Ausweich-Modus](docs/ausweichen.png)

*Die Screenshots stammen aus dem Desktop-Modus ohne Headset.*

## Stand: Prototyp

- Zwei Tracks:
  - **Neon-Puls** (128 BPM, Rhythmus): gerade Schläge, Haken und Aufwärtshaken
  - **Tiefgang** (116 BPM, Ausweichen): Kniebeugen unter Balken, Ausweichen vor Wänden, dazu Schläge
- Treffer werden nach Hand, Richtung und Tempo bewertet (PERFEKT, GUT, OK). Dazu gibt es Haptik, Funken, Combo und Multiplikator.
- Menü-Buttons werden ebenfalls per Schlag ausgelöst.
- Die Höhe der Ziele und Balken lässt sich auf die Körpergröße kalibrieren.
- Am Ende gibt es eine Auswertung mit Punkten, Trefferquote, Kniebeugen und einer groben Kalorienschätzung.
- Performance:
  - Das Spiel fordert mindestens 72 Hz an, bevorzugt 90 Hz.
  - Es nutzt den Mobile-Renderer und Foveated Rendering.
  - Auf ARM-Hardware ist Glow abgeschaltet.
  - Im Menü und im HUD steht eine FPS-Anzeige.

## Builds herunterladen

Bei jedem Push auf `main` testet und exportiert GitHub Actions das Spiel
automatisch. Die fertigen Dateien liegen unter **Actions → Builds → neuester
Lauf → Artifacts**:

| Artifact | Für |
|---|---|
| `kinetik-pc-windows` | PC-VR unter Windows (SteamVR) |
| `kinetik-pc-linux` | PC-VR unter Linux |
| `kinetik-steamframe-arm64` | nativ auf der Steam Frame |

## Starten

### Mit Headset am PC (SteamVR)
1. Starte SteamVR und setze es als OpenXR-Runtime.
2. Öffne das Projekt in Godot 4.6 und drücke F5, oder starte einen exportierten Build.

### Ohne Headset (Desktop-Modus zum Ausprobieren)
| Eingabe | Aktion |
|---|---|
| Maus | zielen |
| Linke / rechte Maustaste | Schlag links / rechts |
| C | ducken |
| A / D | nach links / rechts lehnen |
| Esc | zurück ins Menü |

### Steam Frame nativ
Exportiere das Preset **„Steam Frame (Linux arm64)“** (Projekt → Exportieren) und
kopiere die Datei aufs Gerät. Da der native Betrieb auf der Frame noch nicht
getestet ist, bitte Erfahrungen als Issue melden.

## Projektaufbau

```
scenes/main.tscn        Einstiegsszene (alles Weitere wird im Code gebaut)
scripts/main.gd         VR-Setup, Arena, Menü, Auswertung, Desktop-Steuerung
scripts/game.gd         Ein laufender Track: Spawning, Treffer, Ausweichen, HUD
scripts/target.gd       Schlagziel (Punkt = gerade, Pfeil = Haken/Aufwärtshaken)
scripts/obstacle.gd     Balken und Wände
scripts/hand.gd         Handschuh mit Geschwindigkeit und Haptik
scripts/punch_button.gd Menü-Button zum Draufschlagen
tools/make_music.py     Erzeugt Musik, Beat-Maps und Soundeffekte
music/*.json            Beat-Maps (Zeitpunkt, Typ, Hand, Schlagart)
```

## Musik neu erzeugen

```bash
pip install numpy
python3 tools/make_music.py
```

## Tests ohne Headset

```bash
# Autopilot spielt beide Tracks perfekt durch (erwartet: 0 verfehlt, 0 Zusammenstöße)
godot --headless --fixed-fps 120 --audio-driver Dummy -- --autotest
# Gegenprobe: Spieler tut nichts (erwartet: alles verfehlt)
godot --headless --fixed-fps 120 --audio-driver Dummy -- --autotest --idle
```

## Ideen für später

- Weitere Modi: Schild/Blocken, Klettern, Balance
- Workout-Generator, der Modi zu einem 10- bis 30-Minuten-Training verbindet
- Schwierigkeitsstufen und adaptive Geschwindigkeit
- Statistiken über mehrere Tage, Serien und Wochenziele
- Pulsgurt per Bluetooth

## Lizenz

[MIT](LICENSE). Code, generierte Musik und Sounds dürfen frei verwendet werden.
