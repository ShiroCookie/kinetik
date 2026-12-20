# Kinetik

Ein Open-Source-VR-Fitnessspiel für PC-VR und die Steam Frame, gebaut mit
[Godot 4.6](https://godotengine.org) und OpenXR.

Du schlägst im Takt der Musik auf Ziele, duckst dich unter Balken durch und
weichst Wänden aus. Musik, Beat-Maps und Soundeffekte erzeugt ein Skript im
Projekt selbst, es gibt also keine Lizenzprobleme.

![Menü mit Statistik (Beispieldaten)](docs/menu.png)
![Rhythmus-Modus](docs/rhythmus.png)
![Ausweich-Modus](docs/ausweichen.png)

*Die Screenshots stammen aus dem Desktop-Modus ohne Headset.*

## Stand: Prototyp

- **Workout-Generator** für 10, 20 oder 30 Minuten. Er verbindet die Modi zu einem Training:
  1. Aufwärmen
  2. Blöcke mit Rhythmus, Ausweichen und Mix, die Intensität steigt erst und sinkt dann wieder
  3. Cool-down mit Streck-Zielen
  4. Zwischen den Blöcken eine kurze Verschnaufpause
- **Freies Spiel:** Rhythmus oder Ausweichen auf einem zufälligen Track.
- **8 selbst erzeugte Tracks** (90–140 BPM). Die Beat-Maps entstehen im Spiel, sodass jeder Track in jedem Modus und auf jeder Stufe spielbar ist.
- **Statistik über Tage:**
  - Serie (Tage in Folge)
  - Wochenziel (Standard 60 Min)
  - Minuten pro Tag der letzten 7 Tage
  - Rekorde je Trainingsart
  - Alles wird lokal gespeichert.
- **Treffer-Bewertung** nach Hand, Richtung und Tempo (PERFEKT, GUT, OK). Dazu gibt es Haptik, Funken, Combo und Multiplikator.
- **Ausweichen:** Kniebeugen unter Balken, seitlich an Wänden vorbei.
- **Bedienung:** Menü-Buttons werden per Schlag ausgelöst. Die Höhe lässt sich auf die Körpergröße kalibrieren.
- **Performance:**
  - Das Spiel fordert mindestens 72 Hz an, bevorzugt 90 Hz.
  - Es nutzt den Mobile-Renderer und Foveated Rendering.
  - Auf ARM-Hardware ist Glow abgeschaltet.
  - Im Menü und im HUD steht eine FPS-Anzeige.

### Wochenziel ändern
Die Statistik liegt in `kinetik_stats.json` im Godot-Benutzerordner. Unter Linux ist das
`~/.local/share/godot/app_userdata/Kinetik/`.
Dort `weekly_goal_min` anpassen.

## Builds herunterladen

Bei jedem Push auf `main` testet und exportiert GitHub Actions das Spiel
automatisch. Die fertigen Dateien liegen unter **Actions → Builds → neuester
Lauf → Artifacts**:

| Artifact | Für |
|---|---|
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
scripts/game.gd         Ein laufender Block: Spawning, Treffer, Ausweichen, HUD
scripts/map_gen.gd      Erzeugt Beat-Maps je Modus und Intensität
scripts/stats_store.gd  Statistik: Sitzungen, Serie, Wochenziel, 7-Tage-Verlauf
scripts/target.gd       Schlagziel (Punkt = gerade, Pfeil = Haken/Aufwärtshaken)
scripts/obstacle.gd     Balken und Wände
scripts/hand.gd         Handschuh mit Geschwindigkeit und Haptik
scripts/punch_button.gd Menü-Button zum Draufschlagen
tools/make_music.py     Erzeugt Musik (OGG) und Soundeffekte
music/tracks.json       Track-Liste mit BPM und Energie je Abschnitt
```

## Musik neu erzeugen

```bash
pip install numpy   # ffmpeg wird für OGG benötigt, sonst entstehen WAV-Dateien
python3 tools/make_music.py
```

## Tests ohne Headset

```bash
# Autopilot spielt ein komplettes 10-Minuten-Workout (erwartet: 0 verfehlt, 0 Zusammenstöße)
godot --headless --xr-mode off --fixed-fps 120 --audio-driver Dummy -- --autotest
# Gegenprobe: Spieler tut nichts (erwartet: alles verfehlt)
godot --headless --xr-mode off --fixed-fps 120 --audio-driver Dummy -- --autotest --idle
```

### VR-Test ohne Headset
`tools/xr_smoke_test.sh` startet das Spiel gegen [Monado](https://monado.freedesktop.org)
mit simulierten Controllern und prüft, ob beide Controller erkannt und getrackt werden.
Der automatische Build führt diesen Test bei jedem Push aus.

## Controller werden nicht erkannt?
Im Menü steht unten eine Diagnosezeile mit Runtime, Controller-Profil und Tracking-Status
je Hand. Bitte bei Problemen ein Foto davon in ein Issue packen. Ohne Controller lässt
sich ein Ring auch auswählen, indem man ihn 1,5 Sekunden anschaut. Mit Controller geht
außer Draufschlagen auch Zeigen + Abzug.

## Ideen für später

- Weitere Modi: Schild/Blocken, Klettern, Balance
- Schwierigkeitsstufen im Menü und adaptive Geschwindigkeit
- Wochenziel im Spiel einstellbar
- Pulsgurt per Bluetooth

## Lizenz

[MIT](LICENSE). Code, generierte Musik und Sounds dürfen frei verwendet werden.
