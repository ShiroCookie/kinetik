# Kinetik

Ein Open-Source-VR-Fitnessspiel für PC-VR und die Steam Frame, gebaut mit
[Godot 4.8](https://godotengine.org) und OpenXR.

Du schlägst im Takt der Musik auf Ziele, duckst dich unter Balken durch und
weichst Wänden und schrägen Barrieren aus. Musik, Beat-Maps und Soundeffekte erzeugt ein Skript im
Projekt selbst, es gibt also keine Lizenzprobleme.

![Menü mit Statistik (Beispieldaten)](docs/menu.png)
![Rhythmus-Modus](docs/rhythmus.png)
![Ausweich-Modus](docs/ausweichen.png)
![Zielarten](docs/ziele.png)
![Posen-Wand](docs/posen.png)
![Auswahl von Handschuhen, Orbs und Hindernissen](docs/aussehen.png)
![Mix-Modus](docs/mix.png)
![Kombinationen](docs/kombis.png)
![Finale am Rundenende](docs/finale.png)
![Cool-down](docs/cooldown.png)
![Arena Stadt](docs/stadt.png)
![Arena Weltall](docs/weltall.png)
![Songauswahl](docs/songauswahl.png)
![Auswertung mit Rang](docs/ergebnis.png)

*Die Screenshots stammen aus dem Desktop-Modus ohne Headset.*

## Stand: Prototyp

- **Workout-Generator** für 10, 20 oder 30 Minuten, in den Einstellungen auch kürzer (ab 5) oder länger (bis 45). Er verbindet die Modi zu einem Training:
  1. Eine Minute Aufwärmen, die von Mal zu Mal wechselt: Arme lockern, Oberkörper drehen, lockere Schläge oder Sterne greifen, Seitschritte oder leichte Kniebeugen, Boxen und Ausweichen und eine erste langsame Kombi
  2. Blöcke mit Rhythmus, Ausweichen, Kombis, Mix und Posen, die Intensität steigt erst und sinkt dann wieder
  3. Cool-down ohne Schläge: langsame Bögen, drei Dehnungen, die du lange hältst, und tiefes Atmen mit einem Ring, der wächst und schrumpft. Bis 10 Minuten fällt es kürzer aus. Das 5-Minuten-Workout hat zwei Songs in wechselnden Modi, der zweite ist fordernder. Aufwärmen und Cool-down lassen sich in den Einstellungen unter **Training** auch ganz abschalten, die Zeit geht dann an die Songs
  4. Zwischen den Blöcken eine kurze Verschnaufpause
- **Lichter zum Folgen:** Beim Aufwärmen und im Cool-down führt ein Licht jede Hand über eine Spur aus kleinen Perlen. Tempo und Genauigkeit sind egal, es reicht, ungefähr mitzugehen. Die Übung steht groß vor dir, zusammen mit einer Lichtfigur, die sich bewegt wie du, so bleibt auch bei ausgestreckten Armen alles im Blick. Die Wege richten sich nach deiner Armlänge: Das Spiel misst sie vor dem ersten Aufwärmen oder, wenn das abgeschaltet ist, vor dem Cool-down (Arme kurz zur Seite strecken), in den Einstellungen gibt es dafür auch einen Regler.
- **Mehrere Spieler:** Passt die Augenhöhe vor einem Training nicht zum letzten Mal, fragt das Spiel, ob jemand anderes spielt. Größe, Armlänge und Gewicht merkt es sich je Person (bis zu sieben) und holt sie zurück, wenn sie wieder da ist. Neue Arme werden im Countdown gemessen. Bei fast gleich großen Personen hilft „Körper messen“ in den Einstellungen.
- **Kombis:** Boxkombinationen wie „Jab · Cross · Haken“ werden angesagt und vier Takte lang geübt. Saubere Kombinationen geben Extrapunkte.
- **Trainingsplan:** 12 Trainings über vier Wochen, im Wechsel Arme, Beine und alles. Sie werden länger und am Ende schwerer. Der Plan rückt nur weiter, wenn du das Training zu Ende machst.
- **Ansagen:** Eine Stimme nennt Blöcke, Kombinationen und Meilensteine, auf Englisch oder Deutsch, abschaltbar.
- **Sprache:** Menüs und Texte auf Deutsch oder Englisch.
- **Inhalt wählbar:** Ausweichen, Kniebeugen, Pendeln, Posen, Deckung, Kraftschlag und Kombis lassen sich einzeln abschalten. Ohne Kniebeugen kommen statt der Balken Wände und kein Pendeln, ohne Ausweichen und Posen arbeiten nur die Arme.
- **Kalorien** werden aus Körpergewicht, Handbewegung und Kniebeugen geschätzt.
- **Freies Spiel:** Song, Modus und Stufe frei wählbar, mit Hörprobe und eigenem Rekord je Kombination.
- **Tages-Challenge:** Jeden Tag ein anderer Song mit einer Besonderheit (Haken-Tag, Beine-Tag, Blitz, Doppelschlag). Sie ist den ganzen Tag gleich, damit du deinen Bestwert schlagen kannst.
- **Stufe passt sich an:** Triffst du im Workout fast alles, wird es alle vier Takte schwerer, sonst leichter. In den Einstellungen abschaltbar.
- **12 selbst erzeugte Tracks** (90–140 BPM), von Synthwave über Disco und Breakbeat bis Trance und Industrial. Die Beat-Maps entstehen im Spiel, sodass jeder Track in jedem Modus und auf jeder Stufe spielbar ist.
- **Statistik über Tage:**
  - Serie (Tage in Folge)
  - Wochenziel (Standard 60 Min)
  - Minuten pro Tag der letzten 7 Tage
  - Rekorde je Trainingsart
  - Alles wird lokal gespeichert.
- **Treffer-Bewertung** nach Hand, Richtung und Tempo. Stimmt die Richtung nicht, sagt das Spiel, was gefehlt hat, zum Beispiel „VON DER SEITE!“. Dazu gibt es Haptik, Funken, Combo und Multiplikator.
- **Ziele mit Trefferseite:** Zeigt die Öffnung (Energiekern) oder die Zielscheibe (Schlagpolster) zu dir, ist es ein gerader Schlag. Zeigt sie zur Seite, ist es ein Haken, nach unten ein Aufwärtshaken. Die Trefferseite ist zu dir geneigt, und diese Ziele werden kurz vor dem Treffer langsamer. Ringe oder Pfeile zeigen den Weg der Faust, und das Ziel schwingt aus dieser Richtung ein.
- **Posen:** Eine Wand mit ausgeschnittener Figur kommt auf dich zu, und du nimmst dieselbe Haltung ein. Geprüft werden der Kopf und beide Controller. Die Ringe an den Händen der Figur werden grün, sobald deine Faust passt. Klappt es nicht, sagt das Spiel, woran es lag. Es gibt 17 Posen als eigenen Modus und zwischendurch beim Ausweichen und im Mix (abschaltbar).
- **Aussehen wählbar:** vier Handschuhe (Neon-Rüstung, Boxhandschuh, MMA-Handschuh, Bandagen), zwei Orbs (Energiekern, Schlagpolster) und drei Arten von Hindernissen (Neon-Tor, Lasergitter, Posen-Wand), frei kombinierbar.
- **Musik wächst mit der Combo:** Jeder Track hat eine zweite Spur mit Melodie und Percussion, die mit dem Multiplikator lauter wird.
- **Trefferklang:** Ein trockener Schlag, dazu bei sauberen Treffern leise ein Ton aus dem laufenden Akkord, genau auf dem Takt.
- **Ausweichen:** Kniebeugen unter Balken, seitlich an Wänden vorbei, unter schrägen Barrieren zur hohen Seite ducken. Hier zählt nur der Kopf, auch im Look „Posen-Wand“.
- **Deckung:** Bei einer grünen Druckwelle beide Fäuste vors Gesicht halten.
- **Kraftschlag:** Alle 8 bis 12 Takte kommt in vollen Songteilen ein einzelnes, gepanzertes Ziel mit zwei Schlägen Pause davor und danach. Holst du aus und triffst hart genug (je nach Stufe 11 bis 16 km/h), platzt es. War es zu schwach, bekommt die Panzerung Risse und zählt trotzdem als Treffer. Noch härter zu schlagen bringt nichts, das schont die Ellenbogen. Die Hände wechseln sich ab.
- **Pendeln:** Beim Ausweichen und im Mix läuft manchmal zwei Takte lang ein leuchtendes Seil durch die Mitte. Du tauchst im Takt darunter durch von Seite zu Seite und schlägst außen einmal locker. Geprüft wird nur der Kopf: Es reicht, die Augen in der Mitte unter das Seil zu bringen, etwa ein Zehntel der Körpergröße tiefer.
- **Finale:** Am Ende jeder Runde landet ein großer Orb vor dir. Du hämmerst mit beiden Fäusten darauf ein, er bekommt mit jedem Treffer mehr Risse und platzt mit dem letzten Schlag oder dem letzten Takt. Verlieren kannst du dabei nichts, Treffer geben Extrapunkte. Nach der letzten Runde fällt es größer aus. Aufwärmen und Cool-down enden ruhig.
- **Technik:** Das Spiel merkt sich je Hand, wie sauber Geraden, Haken und Aufwärtshaken sitzen und wie nah sie am Takt sind. Nach dem Training gibt es genau einen Tipp, zum Beispiel „Linker Haken: 60 % sauber. Hol weiter von der Seite aus.“ Dein schwächster Schlag kommt in den nächsten Runden etwas öfter vor, das steht dann als „Fokus“ im Countdown (abschaltbar, nie in der Tages-Challenge). Schläge genau im Takt geben ein paar Extrapunkte und einen leisen Zusatzton.
- **Auswertung:** Rang von S bis D, härtester Schlag in km/h und Rekorde.
- **Arena:** Retro-Sonne, Berge und Balken, die dem Frequenzspektrum der Musik folgen. Statt der Berge gibt es auch eine Stadt und das Weltall mit Planet und Asteroiden. Voreingestellt wechselt die Umgebung mit dem Modus, in den Einstellungen kannst du eine fest wählen. Jeder Modus hat eine eigene Farbwelt, die Lichtstreifen auf der Bahn kommen genau im Takt an.
- **Pause:** Menü-Taste oder B/Y am Controller. Zur Wahl stehen Weiter, Block überspringen und Training beenden. Setzt du das Headset ab, pausiert das Training nach einer Sekunde von selbst, sofern Headset und SteamVR das melden. Weiter geht es erst, wenn du „Weiter“ wählst.
- **Beenden:** Im Menü gibt es „Spiel beenden“. Zur Sicherheit musst du es zweimal wählen.
- **Bedienung:** Runde Menü-Buttons kannst du schlagen. Alle Buttons, auch die flachen auf den Tafeln, wählst du mit dem Strahl aus dem Controller und dem Abzug. Die Körpergröße misst das Spiel beim ersten Start eines Trainings. In den Einstellungen kannst du sie neu messen oder per Regler zentimetergenau einstellen.
- **Performance:**
  - Das Spiel fordert mindestens 72 Hz an, bevorzugt 90 Hz. Die Bildrate ist wählbar, auf der Steam Frame bestimmt sie SteamVR (siehe unten).
  - Es nutzt den Mobile-Renderer.
  - **Foveated Rendering** lässt sich in drei Stufen einschalten: Abseits der Blickrichtung wird gröber gerechnet. Die Blickdaten dienen nur dem Rendern und werden weder gespeichert noch gesendet. Auf der Frame ist das noch nicht getestet.
  - Auf ARM-Hardware ist Glow abgeschaltet.
  - Sinkt die Bildrate drei Sekunden lang unter das Ziel, schaltet die Arena schrittweise Dekoration ab.
  - Im Menü und im HUD steht eine FPS-Anzeige.

### Wo liegen meine Daten?
Statistik und Einstellungen liegen als `kinetik_stats.json` und `kinetik_settings.json` im
Godot-Benutzerordner. Unter Linux ist das `~/.local/share/godot/app_userdata/Kinetik/`.
Updates ändern daran nichts.

## Builds herunterladen

Bei jedem Push auf `main` testet und exportiert GitHub Actions das Spiel
automatisch. Die fertigen Dateien liegen unter **Actions → Builds → neuester
Lauf → Artifacts**:

| Artifact | Für |
|---|---|
| `kinetik-pc-linux` | PC-VR unter Linux |
| `kinetik-steamframe-arm64` | nativ auf der Steam Frame |

Jeder erfolgreiche Build auf `main` erscheint außerdem unter **Releases**. Zum
Installieren ist das Zip gedacht (`kinetik-steamframe-arm64.zip` für die Frame). Die
Dateien ohne Zip lädt das Spiel selbst, wenn es sich aktualisiert.

### Automatisches Update
Das Spiel fragt beim Start GitHub nach dem neuesten Release. Gibt es einen neueren
Build, erscheint im Menü ein Update-Button. Er lädt die Datei, ersetzt das Programm
und startet es neu. Dafür muss das Repository öffentlich sein und der Ordner des
Spiels beschreibbar. Gesendet wird nur die Anfrage selbst, keine Spieldaten.

## Starten

### Mit Headset am PC (SteamVR)
1. Starte SteamVR und setze es als OpenXR-Runtime.
2. Öffne das Projekt in Godot 4.8 und drücke F5, oder starte einen exportierten Build.

### Ohne Headset (Desktop-Modus zum Ausprobieren)
| Eingabe | Aktion |
|---|---|
| Maus | zielen |
| Linke / rechte Maustaste | Schlag links / rechts, im Menü auswählen |
| C | ducken |
| A / D | nach links / rechts lehnen |
| Leertaste | Deckung |
| Esc oder P | Pause |

### Steam Frame nativ
Exportiere das Preset **„Steam Frame (Linux arm64)“** (Projekt → Exportieren) und
kopiere die Datei aufs Gerät. Da der native Betrieb auf der Frame noch nicht
getestet ist, bitte Erfahrungen als Issue melden.

### Handschuh sitzt schief?
Stehen die Handschuhe schief, wähle unter **Aussehen** „Fäuste ausrichten“ und strecke
beide Fäuste kurz gerade nach vorn. Das passt für jeden Controller. Danach lässt sich der Winkel des Handschuhs in 5°-Schritten an deinen
Controller anpassen.

### Schärfer oder flüssiger auf der Steam Frame
SteamVR rechnet Spiele auf der Frame standardmäßig mit 1728×1728 Pixeln je Auge und
72 Hz. In den Einstellungen unter **Akku** gibt es drei fertige Mischungen:

| Auswahl | Pixel | Kanten | Foveated | Bildrate |
|---|---|---|---|---|
| Schön | 100 % | 4× | aus | 90 Hz |
| Ausgewogen | 100 % | 2× | aus | 72 Hz |
| Sparsam | 80 % | 2× | mittel | 72 Hz |

Auf der Steam Frame misst **Treiber → Testen**, ob der Grafiktreiber in Kacheln schneller zeichnet,
und merkt sich die bessere Art. Das Spiel startet dafür ein- oder zweimal neu.

**Messlauf → Starten** zeigt eine Minute lang immer dieselben Szenen (Berge, Stadt, Weltall, Finale),
die sich selbst spielen. Danach steht je Szene da, wie lange Grafikchip, Prozessor und Skripte
brauchen und wie oft es ruckelt, dazu der Vergleich mit dem letzten Lauf. Die letzten zehn Läufe
liegen als `messlauf.txt` im Benutzerordner. Vergleiche nur Läufe mit gleichem Leistungsprofil in
SteamVR: Taktet der Chip niedriger, dauert dasselbe Bild länger.

Auf dem PC lassen „Schön“ und „Ausgewogen“ die Auflösung bei SteamVR. „Sparsam“ bittet
das Headset zusätzlich um niedrigere Taktraten, falls es das unterstützt. Den Verbrauch in
Watt zeigt SteamVR an: im Schnellzugriff unter **Leistung** → VR-Einstellungen →
**Show Perf Overlay In VR**.

Unter **Grafik** gibt es die Schalter einzeln:

| Schalter | Wirkung | Rechenaufwand |
|---|---|---|
| Foveated | rechnet abseits der Blickrichtung gröber | sinkt |
| Pixel: 80 % | 1728×1728, wie der Standard von SteamVR. SteamVR rechnet das Bild auf die Displays hoch | – |
| Pixel: 100 % | 2160×2160, volle Auflösung der Displays, sofort aktiv | etwa 1,6-fach |
| Pixel: 120 % / 140 % | Supersampling: mehr Pixel als die Displays haben, glättet das ganze Bild | etwa 2,3-fach / 3,1-fach |
| Kanten: 4× | glattere Kanten an Modellen (MSAA), voreingestellt ist 2× | auf der Frame gemessen: 5,5 bis 5,9 ms statt 3 bis 4 ms |
| 90 Hz | flüssiger, auf der Frame erst nach einem Neustart von SteamVR | etwa 1,25-fach |

Darunter steht die GPU-Zeit je Bild. Sie sollte deutlich unter dem Wert dahinter
bleiben (13,9 ms bei 72 Hz, 11,1 ms bei 90 Hz). Den Wunsch nach 90 Hz schreibt das Spiel
als `vrpreferences.json` in seinen Ordner, dort liest ihn SteamVR. Hast du die Bildrate in
SteamVR selbst eingestellt, gilt deine Einstellung.

## Stimmen
Die Ansagen in `voice/` hat `tools/make_voice.py` mit Piper-Stimmen erzeugt: Thorsten
(Deutsch) und Joe (Englisch). Beide Sprachaufnahmen sind laut Modellkarte CC0. Trainiert
wurden die Stimmen auf Grundlage der englischen Stimme „lessac“, für die eigene
Bedingungen gelten können.

## Projektaufbau

```
scenes/main.tscn        Einstiegsszene (alles Weitere wird im Code gebaut)
scripts/main.gd         VR-Setup, Ablauf der Trainings, Desktop-Steuerung, Updates
scripts/menus.gd        Alle Menüseiten: Hauptmenü, freies Spiel, Einstellungen, Aussehen, Pause, Auswertung
scripts/settings.gd     Einstellungen und Lautstärke
scripts/arena.gd        Himmel, Berge, Bahn, Spektrum-Balken, Farbwelten
scripts/hud.gd          Anzeigetafeln links und rechts der Bahn
scripts/game.gd         Ein laufender Block: Spawning, Treffer, Ausweichen, HUD
scripts/finale.gd       Großer Orb am Ende einer Runde
scripts/map_gen.gd      Erzeugt Beat-Maps je Modus und Intensität
scripts/technique.gd    Technik: sauber oder nicht, Takt, Tipp und Fokus-Schlag
scripts/stats_store.gd  Statistik: Sitzungen, Serie, Wochenziel, 7-Tage-Verlauf
scripts/skins.gd        Auswahl an Handschuhen, Orbs und Hindernissen samt Materialien
scripts/target.gd       Ziel mit Trefferseite
scripts/extras.gd       Wann Kraftschlag und Pendeln kommen
scripts/power_target.gd Gepanzertes Ziel für den Kraftschlag
scripts/weave.gd        Seil zum Pendeln
scripts/pose_wall.gd    Posen-Wand: Liste der Posen und Prüfung von Kopf und Fäusten
scripts/obstacle.gd     Balken, schräge Barrieren und Wände
scripts/strike.gd       Trefferprüfung: Kontakt, Richtung und Tempo der Faust
scripts/game_sounds.gd  Treffer- und Combo-Klänge im Takt
scripts/guard.gd        Druckwelle zum Blocken
scripts/hand.gd         Handschuh mit Geschwindigkeit und Haptik
scripts/punch_button.gd Menü-Button zum Draufschlagen
scripts/panel_button.gd Flacher Button auf einer Tafel, nur per Strahl
scripts/lang.gd         Englische Texte
scripts/coach.gd        Ansagen
scripts/benchmark.gd    Messlauf: feste Szenen, Messwerte, Ergebnisseite (Start auch mit `-- --messlauf`)
scripts/panel_slider.gd Schieberegler auf einer Tafel
scripts/pointer.gd      Strahl vom Controller zum Menü
shaders/                Materialien, Barrieren und Bodenraster
models/                 3D-Modelle der Handschuhe und Orbs
tools/make_models.py    Erzeugt die 3D-Modelle
tools/make_music.py     Erzeugt Musik (OGG) und Soundeffekte
music/tracks.json       Track-Liste mit BPM und Energie je Abschnitt
```

## Eigene Looks und Posen ergänzen

- **Handschuh oder Orb:** Modell als `models/glove_<id>.obj` oder `models/orb_<id>.obj` ablegen und in `scripts/skins.gd` eine Zeile ergänzen. Ausrichtung und Materialnamen stehen oben in `tools/make_models.py`.
- **Hindernis:** Eintrag in `scripts/skins.gd` und eine Funktion `_build_…` in `scripts/obstacle.gd`.
- **Pose:** eine Zeile in `POSES` in `scripts/pose_wall.gd`. Eine Pose mit der Endung `_l` gibt es automatisch auch gespiegelt.

Die mitgelieferten Modelle entstehen mit:

```bash
pip install numpy scipy scikit-image fast-simplification
python3 tools/make_models.py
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

### Schlagtest
`godot --headless --xr-mode off -s tools/punch_test.gd` simuliert Geraden, Haken,
Aufwärtshaken und Bewegungen in der Deckung mit Tracking-Rauschen und prüft, ob die
Treffererkennung richtig entscheidet. Dazu kommen der Kraftschlag (hart, zu schwach, falsche
Hand), das Pendeln für kleine und große Menschen und die Abstände in allen Beat-Maps.

### Takt-Test
`godot --headless --xr-mode off -s tools/timing_test.gd` simuliert pünktliche, zu frühe und
zu späte Schläge und prüft, welcher Tipp dabei herauskommt.

### Aufwärm- und Cool-down-Test
`godot --headless --xr-mode off -s tools/calm_test.gd` erzeugt viele Aufwärm- und
Cool-down-Blöcke und prüft, ob alles für kleine und große Menschen erreichbar,
links und rechts ausgeglichen und nicht zu hektisch ist.

### Messtest
`godot --headless --xr-mode off --fixed-fps 72 --audio-driver Dummy -s tools/measure_test.gd`
misst Körpergröße und Armlänge im echten Spiel mit geführten Händen, über die Einstellungen
und im Countdown des ersten Aufwärmens: schnelle und langsame Arme, gar keine, und ein
Training, das mitten in der Messung beginnt. Dazu kommt die Pause beim Absetzen des Headsets.

### Abhängigkeiten
`tools/check_deps.sh` vergleicht Godot und die GitHub-Actions mit den neuesten stabilen
Versionen. Der automatische Build führt es bei jedem Push aus und warnt nur.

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

- Weitere Modi: Klettern, Balance
- Pulsgurt per Bluetooth

## Lizenz

[MIT](LICENSE). Code, generierte Musik und Sounds dürfen frei verwendet werden.
