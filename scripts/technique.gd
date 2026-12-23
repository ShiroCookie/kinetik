class_name Technique
extends RefCounted
## Watches how each of the six punches lands and how close to the beat, picks
## one tip for the results page and mixes the weakest punch into the next maps.

## A punch is "L_hook", "R_jab" and so on. Harder ones first: they win a tie.
const NAMES := {
	"L_hook": "linker Haken", "R_hook": "rechter Haken",
	"L_upper": "linker Aufwärtshaken", "R_upper": "rechter Aufwärtshaken",
	"L_jab": "linke Gerade", "R_jab": "rechte Gerade",
}
const ADVICE := {
	"jab": "Schlag gerade nach vorn durch.",
	"hook": "Hol weiter von der Seite aus.",
	"upper": "Hol von unten Schwung.",
	"hand_L": "Blaue Ziele gehören der linken Faust.",
	"hand_R": "Orange Ziele gehören der rechten Faust.",
	"missed": "Schlag mitten durch das Ziel.",
	"early": "Du schlägst eher früh.\nWarte auf den Takt.",
	"late": "Du schlägst eher spät.\nSchlag einen Tick früher los.",
}
## Fewer punches of a kind say nothing yet.
const ENOUGH := 8
## Below this share of clean punches a punch is worth practising.
const WEAK := 0.8
## So much better than before is worth telling.
const PROGRESS := 0.1

## The hit test reacts when the fist is about this far in front of the middle of
## the orb. A slow fist needs longer for that way, so a punch that lands exactly
## on the beat is noticed 0.07 s early at 2.5 m/s and 0.02 s at 7 m/s
## (see tools/timing_test.gd).
const REACH := 0.165
## A punch counts as on the beat within so many seconds of the player's own
## average. The average may only move a little, so "early" never becomes right.
const ON_BEAT := 0.045
const OWN_BEAT := 0.03
## Early or late on average by more than this, and by more than the player's own
## spread, is a habit. Needs this many clean punches.
const HABIT := 0.06
const HABIT_PUNCHES := 20
## "IM TAKT" after so many in a row, and then not again for some seconds.
const STREAK := 4
const PRAISE_PAUSE := 20.0

## Practised punches per map: a quarter more, but enough to notice.
const MORE := 0.25
const AT_LEAST := 2
## Only punches with so many seconds to everything else are swapped.
const ROOM := 0.35

## {"L_hook": {"clean": 5, "direction": 1, "hand": 0, "missed": 2}, …}
var counts := {}
## Of all clean punches: number, sum and sum of squares of the seconds off the beat.
var timed := 0
var off_sum := 0.0
var off_squares := 0.0
var _own := 0.0
var _streak := 0
var _next_praise := 0.0


func _init() -> void:
	for id: String in NAMES:
		counts[id] = {"clean": 0, "direction": 0, "hand": 0, "missed": 0}


## off: seconds between the beat and the moment the hit was noticed.
## Returns true if it was clean and right on the beat.
func hit(target_hand: String, kind: String, clean: bool, right_hand: bool, off: float, speed: float) -> bool:
	counts[target_hand + "_" + kind]["clean" if clean else ("direction" if right_hand else "hand")] += 1
	if not clean:
		_streak = 0
		return false
	off += REACH / maxf(speed, Strike.MIN_SPEED)
	timed += 1
	off_sum += off
	off_squares += off * off
	var on_beat := absf(off - _own) < ON_BEAT
	_own = clampf(lerpf(_own, off, 0.1), -OWN_BEAT, OWN_BEAT)
	_streak = _streak + 1 if on_beat else 0
	return on_beat


func miss(target_hand: String, kind: String) -> void:
	counts[target_hand + "_" + kind]["missed"] += 1
	_streak = 0


## Is it time for an "IM TAKT"?
func praise_now(time: float) -> bool:
	if _streak < STREAK or time < _next_praise:
		return false
	_next_praise = time + PRAISE_PAUSE
	return true


## Adds a finished block. Without a single clean punch nobody was playing.
func add(block: Technique) -> void:
	if block.timed == 0:
		return
	for id: String in counts:
		for what: String in counts[id]:
			counts[id][what] += block.counts[id][what]
	timed += block.timed
	off_sum += block.off_sum
	off_squares += block.off_squares


## All punches as [seen, clean], the short form the statistics keep.
func short() -> Dictionary:
	var out := {}
	for id: String in counts:
		out[id] = [counts[id].values().reduce(func(a, b): return a + b), counts[id]["clean"]]
	return out


## The punch with the smallest share of clean ones, "" if all are fine.
static func weakest(all: Dictionary) -> String:
	var worst := ""
	var low := WEAK
	for id: String in NAMES:
		if all.has(id) and all[id][0] >= ENOUGH and share(all[id]) < low:
			low = share(all[id])
			worst = id
	return worst


static func share(seen_clean: Array) -> float:
	return float(seen_clean[1]) / maxf(1.0, seen_clean[0])


## "early", "late" or "": where the player's punches usually are.
func habit() -> String:
	if timed < HABIT_PUNCHES:
		return ""
	var mean := off_sum / timed
	var spread := sqrt(maxf(0.0, off_squares / timed - mean * mean))
	if absf(mean) < maxf(HABIT, spread):
		return ""
	return "early" if mean < 0.0 else "late"


## One or two short lines for the results page, "" if there was too little to see.
## before: what the statistics knew when the session began.
func tip(before := {}) -> String:
	if timed < ENOUGH:
		return ""
	var now := short()
	var focus := weakest(before)
	if focus != "" and now[focus][0] >= ENOUGH and share(now[focus]) >= share(before[focus]) + PROGRESS:
		return TranslationServer.translate("%s: %d %% sauber statt %d %%.\nWeiter so!") % [title(focus), percent(now[focus]), percent(before[focus])]
	var weak := weakest(now)
	var why := ""
	if weak != "":
		for what: String in ["direction", "hand", "missed"]:
			if why == "" or counts[weak][what] > counts[weak][why]:
				why = what
	# Whoever is always early or late misses because of that.
	if habit() != "" and why in ["", "missed"]:
		return TranslationServer.translate(ADVICE[habit()])
	if weak != "":
		var advice := TranslationServer.translate(ADVICE[{"direction": weak.substr(2), "hand": "hand_" + weak[0], "missed": "missed"}[why]])
		# A small number would only discourage.
		if percent(now[weak]) < 50:
			return "%s:\n%s" % [title(weak), advice]
		return TranslationServer.translate("%s: %d %% sauber.\n%s") % [title(weak), percent(now[weak]), advice]
	var best := ""
	for id: String in NAMES:
		if now[id][0] >= ENOUGH and (best == "" or share(now[id]) > share(now[best])):
			best = id
	return "" if best == "" else TranslationServer.translate("Dein stärkster Schlag:\n%s, %d %% sauber") % [TranslationServer.translate(NAMES[best]), percent(now[best])]


static func percent(seen_clean: Array) -> int:
	return roundi(100.0 * share(seen_clean))


## The name with a capital letter, for the start of a sentence.
static func title(id: String) -> String:
	var text := String(TranslationServer.translate(NAMES[id]))
	return text[0].to_upper() + text.substr(1)


## Swaps some other punches of the same hand for the one to practise. Times and
## hands stay, so all gaps and the balance of the hands stay as well.
static func practise(events: Array, id: String) -> Array:
	var hand := id[0]
	var kind := id.substr(2)
	var spots: Array[int] = []
	var normal := 0
	for i in events.size():
		var e: Dictionary = events[i]
		# Only plain punches. Combinations and special targets carry extra entries.
		if e["type"] != "punch" or e["hand"] != hand or not e.has_all(["t", "kind", "x", "y"]) or e.size() != 6:
			continue
		if e["kind"] == kind:
			normal += 1
		elif _has_room(events, i):
			spots.append(i)
	# Half of the places at most, or the other punches would disappear.
	var extra := mini(maxi(AT_LEAST, ceili(normal * MORE)), ceili(spots.size() / 2.0))
	var out := events.duplicate()
	for k in extra:
		# Evenly spread over the song.
		var i := spots[int((k + 0.5) * spots.size() / extra)]
		var e: Dictionary = events[i].duplicate()
		e["y"] += (-0.12 if kind == "upper" else 0.0) - (-0.12 if e["kind"] == "upper" else 0.0)
		e["kind"] = kind
		out[i] = e
	return out


static func _has_room(events: Array, i: int) -> bool:
	var t: float = events[i]["t"]
	for step: int in [-1, 1]:
		var k := i + step
		while k >= 0 and k < events.size() and absf(events[k]["t"] - t) < ROOM:
			if events[k]["type"] != "call":
				return false
			k += step
	return true
