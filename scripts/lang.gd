class_name Lang
## The texts are written in German in the code and serve as keys. English is
## looked up here. Labels translate themselves; texts with inserted values go
## through tr() first.

const NAMES := {"de": "Deutsch", "en": "English"}

const EN := {
	# Main menu
	"Workout\n%d Min": "Workout\n%d min",
	"Freies\nSpiel": "Free\nplay",
	"Tages-\nChallenge": "Daily\nchallenge",
	"Aussehen": "Looks",
	"Einstel-\nlungen": "Settings",
	"Spiel\nbeenden": "Quit\ngame",
	"Sicher?\nNochmal wählen": "Sure?\nPress again",
	"Update\ninstallieren": "Install\nupdate",
	"Heutige Challenge: %s\n%s": "Today's challenge: %s\n%s",
	"Geschafft! Bestwert heute: %s": "Done! Today's best: %s",
	"STATISTIK": "STATISTICS",
	"Tag": "day",
	"Tage": "days",
	"%d %s in Folge": "%d %s in a row",
	"%d Trainings · %d kcal": "%d workouts · %d kcal",
	"\nHärtester Schlag: %d km/h": "\nHardest punch: %d km/h",
	"Diese Woche: %d / %d Min": "This week: %d / %d min",
	"Minuten pro Tag": "Minutes per day",
	"So": "Su", "Mo": "Mo", "Di": "Tu", "Mi": "We", "Do": "Th", "Fr": "Fr", "Sa": "Sa",
	"Plan\n%d von %d": "Plan\n%d of %d",
	"Trainingsplan": "Training plan",
	"Tages-Challenge": "Daily challenge",
	# Challenges
	"Haken-Tag": "Hook day",
	"Jeder gerade Schlag wird ein Haken": "Every straight punch becomes a hook",
	"Beine-Tag": "Leg day",
	"Statt Wänden kommen Balken zum Ducken": "Bars to duck under instead of walls",
	"Blitz": "Lightning",
	"Alles fliegt deutlich schneller auf dich zu": "Everything comes at you much faster",
	"Doppelschlag": "Double punch",
	"Gerade Schläge mit beiden Fäusten zugleich": "Straight punches with both fists at once",
	# Modes and levels
	"Aufwärmen": "Warm-up",
	"Rhythmus": "Rhythm",
	"Ausweichen": "Dodging",
	"Posen": "Poses",
	"Kombis": "Combos",
	"Leicht": "Easy",
	"Schwer": "Hard",
	"Extrem": "Extreme",
	# Free play
	"Voriger": "Previous",
	"Nächster": "Next",
	"Zurück": "Back",
	"Modus:\n%s": "Mode:\n%s",
	"Stufe:\n%s": "Level:\n%s",
	"Bestwert %s": "best %s",
	"noch nicht gespielt": "not played yet",
	# Settings
	"Körper": "Body",
	"Ton": "Sound",
	"Grafik": "Graphics",
	"Körpergröße": "Height",
	"Gewicht": "Weight",
	"Wochenziel": "Weekly goal",
	"%d Min": "%d min",
	"Das Gewicht zählt nur für die geschätzten Kalorien.\nAlles bleibt auf diesem Gerät.": "The weight only counts for the estimated calories.\nEverything stays on this device.",
	"Stufe": "Level",
	"Längen": "Lengths",
	"Inhalt": "Contents",
	"Kniebeugen": "Squats",
	"Deckung": "Guard",
	"Verlauf": "More",
	"Passt sich an": "Adapts",
	"Aus": "Off",
	"An": "On",
	"Musik": "Music",
	"Effekte": "Effects",
	"Stimme": "Voice",
	"Ansagen": "Coach",
	"Menü": "Menu",
	"Sprache": "Language",
	"Pixel": "Pixels",
	"Kanten": "Edges",
	"Bildrate": "Frame rate",
	"Mittel": "Medium",
	"Stark": "Strong",
	"Auf ein Feld zeigen und den Abzug drücken, Regler dabei ziehen": "Point and pull the trigger, hold it to drag a slider",
	"Größe\nmessen": "Measure\nheight",
	"Gerade stehen und geradeaus schauen …": "Stand straight and look ahead …",
	"GPU %.1f ms von %.1f": "GPU %.1f ms of %.1f",
	"%d Hz bietet das Headset hier nicht an": "The headset does not offer %d Hz here",
	"%d Hz ab dem nächsten Start von SteamVR": "%d Hz from the next start of SteamVR",
	"%d Hz bitte in SteamVR einstellen": "Please set %d Hz in SteamVR",
	"Foveated geht hier nicht": "Foveated is not available here",
	"Foveated folgt dem Blick": "Foveated follows your eyes",
	"Foveated mit fester Mitte": "Foveated with a fixed centre",
	# Looks
	"HANDSCHUHE": "GLOVES",
	"HINDERNISSE": "OBSTACLES",
	"Handschuhe": "Gloves",
	"Hindernisse": "Obstacles",
	"Winkel %d°": "Angle %d°",
	"Neon-Rüstung": "Neon armour",
	"Boxhandschuh": "Boxing glove",
	"MMA-Handschuh": "MMA glove",
	"Bandagen": "Hand wraps",
	"Energiekern": "Energy core",
	"Schlagpolster": "Punch pad",
	"Neon-Tor": "Neon gate",
	"Lasergitter": "Laser grid",
	"Posen-Wand": "Pose wall",
	# Pause and results
	"Weiter": "Resume",
	"Block\nüberspringen": "Skip\nblock",
	"Training\nbeenden": "End\nworkout",
	"Nochmal": "Again",
	"RANG": "RANK",
	"NEUER REKORD!": "NEW RECORD!",
	"Punkte": "points",
	"%d von %d getroffen": "%d of %d hit",
	"beste Combo": "best combo",
	"härtester Schlag": "hardest punch",
	"ausgewichen": "dodged",
	"saubere Kombis": "clean combos",
	"in %s (geschätzt)": "in %s (estimated)",
	"%d %s in Folge  ·  Woche: %d / %d Min": "%d %s in a row  ·  Week: %d / %d min",
	# In the game
	"PUNKTE": "SCORE",
	"%s\nAls Nächstes: %s": "%s\nNext up: %s",
	"LOS!": "GO!",
	"PERFEKT": "PERFECT",
	"GUT": "GOOD",
	"ANDERE HAND": "OTHER HAND",
	"GERADE!": "STRAIGHT!",
	"VON DER SEITE!": "FROM THE SIDE!",
	"VON UNTEN!": "FROM BELOW!",
	"STUFE HOCH": "LEVEL UP",
	"ETWAS RUHIGER": "EASING OFF",
	"%der COMBO!": "%d COMBO!",
	"KOMBI!": "CLEAN COMBO!",
	"AUTSCH": "OUCH",
	"AUSGEWICHEN": "DODGED",
	"GEBLOCKT": "BLOCKED",
	"FÄUSTE HOCH!": "FISTS UP!",
	"STARKE POSE!": "GREAT POSE!",
	"TIEFER!": "LOWER!",
	"WEITER NACH LINKS!": "FURTHER LEFT!",
	"WEITER NACH RECHTS!": "FURTHER RIGHT!",
	"LINKE HAND!": "LEFT HAND!",
	"RECHTE HAND!": "RIGHT HAND!",
	"DECKUNG": "GUARD",
	"DUCKEN": "DUCK",
	"NACH LINKS": "GO LEFT",
	"NACH RECHTS": "GO RIGHT",
	"SCHRÄG · NACH LINKS": "SLANTED · GO LEFT",
	"SCHRÄG · NACH RECHTS": "SLANTED · GO RIGHT",
	"Jab · Cross · Haken": "Jab · Cross · Hook",
	"Haken · Haken": "Hook · Hook",
	"Jab · Aufwärts · Haken": "Jab · Uppercut · Hook",
	"Jab · Cross · Haken · Cross": "Jab · Cross · Hook · Cross",
	"Aufwärts · Aufwärts · Haken": "Uppercut · Uppercut · Hook",
	"Jab · Cross · Haken · Aufwärts": "Jab · Cross · Hook · Uppercut",
	# System board and updates
	"Entwicklerversion": "Developer version",
	" · Update-Prüfung nicht möglich (%d)": " · Update check not possible (%d)",
	" · aktuell": " · up to date",
	" · Update auf Build %d verfügbar": " · Update to build %d available",
	"Lade Update …": "Downloading …",
	"Lade Update … %d %%": "Downloading … %d %%",
	"\n%s MB/s · noch %s": "\n%s MB/s · %s left",
	"%d:%02d Min": "%d:%02d min",
	"Update fehlgeschlagen (%d / %d)": "Update failed (%d / %d)",
	"Update geladen, aber %s ist nicht beschreibbar": "Update downloaded, but %s is not writable",
	"Update installiert, starte neu …": "Update installed, restarting …",
	"Ohne Controller: einen Ring %.1f s anschauen": "Without controllers: look at a ring for %.1f s",
	"Links": "Left",
	"Rechts": "Right",
	"kein Profil": "no profile",
	"getrackt": "tracked",
	"NICHT getrackt": "NOT tracked",
}


static func setup(language: String) -> void:
	if not TranslationServer.get_loaded_locales().has("en"):
		var t := Translation.new()
		t.locale = "en"
		for key: String in EN:
			t.add_message(key, EN[key])
		TranslationServer.add_translation(t)
	TranslationServer.set_locale(language)


static func english() -> bool:
	return TranslationServer.get_locale() == "en"


## Translates each part of a name like "Tiefgang · Mix · Schwer".
static func parts(text: String) -> String:
	var out := PackedStringArray()
	for p in text.split(" · "):
		out.append(TranslationServer.translate(p))
	return " · ".join(out)
