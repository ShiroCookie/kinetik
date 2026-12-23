class_name Extras
## Two rare things that break up the usual punches: the power punch
## (power_target.gd) and weaving under a rope (weave.gd). Decides in which bars
## they come and what these bars look like.
##
## The bars depend only on the song, the mode and the seed, never on the
## intensity, so the game can still switch between intensities at bar lines.

## Bars between two power punches: this many or POWER_MORE more. The hands take
## turns, so one hand has at least 27 seconds to rest.
const POWER_EVERY := 8
const POWER_MORE := 4
const POWER_MODES := ["rhythmus", "ausweichen", "mix", "kombi"]
## Weaving takes two bars, at most once in WEAVE_EVERY bars, in the mix half as often.
const WEAVE_EVERY := 8
const WEAVE_MODES := ["ausweichen", "mix"]
## Shortest time in seconds between two crossings on the normal level.
const CALM_CROSSING := 0.95


## {bar: what comes instead of the usual content}. Bars count from 1.
static func plan(track: Dictionary, mode: String, seed: int, without: Array) -> Dictionary:
	var energy: Array[int] = [0]
	for section in track["sections"]:
		for i in int(section["bars"]):
			energy.append(int(section["energy"]))
	# The last bars belong to the big orb.
	var last := energy.size() - 1 - Finale.BARS
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, "extras"])
	var turn := rng.randi() % 2
	var out := {}
	if mode in WEAVE_MODES and not ["dodging", "squats", "weave"].any(func(x): return x in without):
		var count := turn
		# First bar of every second phrase. In the mix these are dodging bars.
		for bar in range(5, last, WEAVE_EVERY):
			if energy[bar] < 1 or energy[bar + 1] < 1 or mode == "mix" and (bar / WEAVE_EVERY + turn) % 2 == 1:
				continue
			out[bar] = {"type": "weave", "side": "LR"[count % 2]}
			out[bar + 1] = {"type": "more"}
			count += 1
	if mode in POWER_MODES and not "power" in without:
		var count := 0
		var next := POWER_EVERY
		# Always the last bar of a phrase, only where the song is full.
		for bar in range(4, last + 1, 4):
			if bar < next or energy[bar] < 2:
				continue
			# The first one is always straight, that is easier to understand.
			var kind := "hook" if count > 0 and rng.randf() < 0.45 else "jab"
			out[bar] = {"type": "power", "side": "LR"[(count + turn) % 2], "kind": kind}
			next = bar + POWER_EVERY + POWER_MORE * (rng.randi() % 2)
			count += 1
	return out


## Fills one bar of the plan.
static func add_bar(events: Array, what: Dictionary, t0: float, beat: float, intensity: int) -> void:
	match what["type"]:
		"power":
			var other := "R" if what["side"] == "L" else "L"
			if intensity >= 3:
				var lead := MapGen._punch(t0, other, "jab", 0.0)
				# An extra entry: Technique leaves this one alone.
				lead["lead"] = true
				events.append(lead)
			# Two beats to wind up, two beats to recover.
			var e := MapGen._punch(t0 + 2.0 * beat, what["side"], what["kind"], 0.0)
			e["power"] = true
			e["fixed"] = true
			events.append(e)
		"weave":
			var slow := intensity == 1 or intensity == 2 and 2.0 * beat < CALM_CROSSING
			events.append({"t": t0, "type": "weave", "side": what["side"], "beat": beat, "slow": slow})
			var side: String = what["side"]
			for b: float in [0.0, 4.0] if slow else [1.0, 3.0, 5.0, 7.0]:
				var s := -1.0 if side == "L" else 1.0
				# From the outside, where the head is at that moment.
				var e := MapGen._punch(t0 + b * beat, side, "hook" if intensity >= 3 else "jab", 0.0, s * 0.2)
				e["fixed"] = true
				events.append(e)
				side = "R" if side == "L" else "L"


## Does this punch come too close to one of the fixed ones, which stay as they are?
static func in_the_way(punch: Dictionary, fixed: Array, gap: float, gap_hand: float) -> bool:
	if punch.has("fixed"):
		return false
	for e: Dictionary in fixed:
		if absf(e["t"] - punch["t"]) < (gap_hand if e["hand"] == punch["hand"] else gap) - 0.01:
			return true
	return false


## True if the player is under the rope at this bar line: no change of level then.
static func weaving_at(events: Array, t: float, bar: float) -> bool:
	return events.any(func(e): return e["type"] == "weave" and e["t"] < t - 0.01 and e["t"] + 2.0 * bar > t + 0.01)


## Says what to do when something comes for the first time in a block.
static func explain(game: Game, title: String, text: String, color: Color, seconds: float) -> void:
	# Above the texts of the hits, where the name of a combination would be.
	var name := game.combo_label
	name.visible = false
	for line: Array in [[title, 100, color.lightened(0.3), 0.0], [text, 72, Fx.TEXT, -0.24]]:
		var l := Fx.label(line[0], line[1], line[2], 0.0024)
		l.position = name.position + Vector3(0, line[3], 0)
		l.outline_size = 22
		game.add_child(l)
		var tw := l.create_tween()
		tw.tween_method(func(a: float): Fx.fade(l, a), 1.0, 0.0, 0.25).set_delay(seconds)
		tw.tween_callback(func():
			name.visible = true
			l.queue_free())
