class_name MapGen
## Builds beat maps at runtime from a track's BPM and section energies,
## so every track can be played in every mode and at every intensity.
##
## Modes: "warmup", "rhythmus", "ausweichen", "mix", "posen", "kombi", "cooldown".
## Intensity: 1 (easy) .. 4 (extreme).
##
## The same seed gives the same bar structure at every intensity, so the game
## can switch between intensities at any bar line.

## Twists for the daily challenge.
const MODIFIERS := {
	"haken": ["Haken-Tag", "Jeder gerade Schlag wird ein Haken"],
	"kniebeugen": ["Beine-Tag", "Statt Wänden kommen Balken zum Ducken"],
	"blitz": ["Blitz", "Alles fliegt deutlich schneller auf dich zu"],
	"doppelt": ["Doppelschlag", "Gerade Schläge mit beiden Fäusten zugleich"],
}

const MODE_NAMES := {
	"warmup": "Aufwärmen",
	"rhythmus": "Rhythmus",
	"ausweichen": "Ausweichen",
	"mix": "Mix",
	"posen": "Posen",
	"kombi": "Kombis",
	"cooldown": "Cool-down",
}

# One bar of punches: [beat, hand, kind, y]. Kept short and readable.
const PATTERNS := [
	[[0, "L", "jab", 0.0], [1, "R", "jab", 0.0], [2, "L", "jab", 0.0], [3, "R", "jab", 0.0]],
	[[0, "L", "jab", 0.0], [1, "R", "jab", 0.0], [2, "L", "hook", 0.0], [3, "R", "hook", 0.0]],
	[[0, "L", "upper", -0.12], [1, "R", "upper", -0.12], [2, "L", "jab", 0.0], [2.5, "R", "jab", 0.0], [3, "L", "jab", 0.0]],
	[[0, "R", "jab", 0.0], [0.5, "L", "jab", 0.0], [1, "R", "hook", 0.0], [2, "L", "hook", 0.0], [3, "R", "upper", -0.12]],
	[[0, "L", "jab", 0.05], [0.5, "L", "jab", -0.05], [1, "R", "jab", 0.05], [1.5, "R", "jab", -0.05], [2, "L", "hook", 0.0], [3, "R", "hook", 0.0]],
	[[0, "R", "hook", 0.0], [1, "L", "hook", 0.0], [2, "R", "upper", -0.12], [2.5, "L", "upper", -0.12], [3, "R", "jab", 0.0]],
	[[0, "L", "jab", 0.0], [0, "R", "jab", 0.0], [1, "L", "hook", 0.0], [2, "L", "jab", 0.0], [2, "R", "jab", 0.0], [3, "R", "hook", 0.0]],
	# Only at intensity 4: eighth-note combinations.
	[[0, "L", "jab", 0.0], [0.5, "R", "jab", 0.0], [1, "L", "jab", 0.0], [1.5, "R", "hook", 0.0], [2, "L", "upper", -0.12], [2.5, "R", "jab", 0.0], [3, "L", "jab", 0.0], [3, "R", "jab", 0.0]],
	[[0, "L", "jab", 0.06], [0.5, "R", "jab", 0.06], [1, "L", "upper", -0.12], [1.5, "R", "upper", -0.12], [2, "L", "jab", 0.0], [2.5, "R", "jab", 0.0], [3, "L", "hook", 0.0], [3.5, "R", "hook", 0.0]],
]
## Boxing combinations for "kombi": [name, from which intensity on, punches].
const COMBOS := [
	["Jab · Cross", 1, [["L", "jab"], ["R", "jab"]]],
	["Jab · Jab · Cross", 1, [["L", "jab"], ["L", "jab"], ["R", "jab"]]],
	["Jab · Cross · Haken", 1, [["L", "jab"], ["R", "jab"], ["L", "hook"]]],
	["Haken · Haken", 1, [["L", "hook"], ["R", "hook"]]],
	["Jab · Aufwärts · Haken", 2, [["L", "jab"], ["R", "upper"], ["L", "hook"]]],
	["Jab · Cross · Haken · Cross", 2, [["L", "jab"], ["R", "jab"], ["L", "hook"], ["R", "jab"]]],
	["Aufwärts · Aufwärts · Haken", 2, [["L", "upper"], ["R", "upper"], ["L", "hook"]]],
	["Jab · Cross · Haken · Aufwärts", 2, [["L", "jab"], ["R", "jab"], ["L", "hook"], ["R", "upper"]]],
]
## One combination is practised for so many bars.
const COMBO_BARS := 4
## Shortest time in seconds between two punches, and between two punches of the
## same hand, per intensity. Fast songs would be too hectic otherwise.
const GAP := {1: 0.5, 2: 0.4, 3: 0.28, 4: 0.21}
const GAP_HAND := {1: 0.9, 2: 0.7, 3: 0.5, 4: 0.42}
## Most punches (a double counts once) within two seconds.
const CROWD := {1: 3, 2: 5, 3: 6, 4: 7}
const HARD_PATTERNS := 7
## Every GUARD_EVERY-th bar of a full section asks for a block instead.
const GUARD_EVERY := 8
## Every POSE_EVERY-th bar of the dodging parts is a pose, if poses are on.
const POSE_EVERY := 4


## without: parts to leave out: "dodging", "squats", "guards", "poses", "power", "weave".
static func generate(track: Dictionary, mode: String, intensity: int, seed: int, modifier := "", without: Array = []) -> Array:
	if mode in ["warmup", "cooldown"]:
		return CalmMap.generate(track, mode, seed, without)
	var rng := RandomNumberGenerator.new()
	var beat := 60.0 / float(track["bpm"])
	var bar_len := beat * 4.0
	var events: Array = []
	var bar := 0
	var wall_side := "L"
	var poses := not "poses" in without
	var squats := not "squats" in without
	var extras := Extras.plan(track, mode, seed, without)
	for section in track["sections"]:
		var energy := int(section["energy"])
		for i in int(section["bars"]):
			var t0 := bar * bar_len
			bar += 1
			# Seeded per bar: the choices do not depend on earlier bars.
			rng.seed = hash([seed, bar])
			# Leave the first two bars empty to get ready.
			if bar <= 2:
				continue
			if extras.has(bar):
				Extras.add_bar(events, extras[bar], t0, beat, intensity)
				continue
			var phrase_dodge := not "dodging" in without and (mode == "ausweichen" or (mode == "mix" and (bar / 4) % 2 == 1))
			match mode:
				"kombi":
					_combo_bar(events, t0, beat, energy, intensity, bar, seed)
				"posen":
					_pose_bar(events, t0, beat, energy, intensity, bar, rng, squats)
				_:
					if poses and phrase_dodge and energy >= 1 and bar % POSE_EVERY == 3:
						_pose_bar(events, t0, beat, energy, maxi(intensity, 2), bar, rng, squats)
					elif phrase_dodge and energy >= 1:
						wall_side = _dodge_bar(events, t0, beat, energy, intensity, wall_side, i, rng)
					else:
						if intensity >= 2 and energy >= 2 and not "guards" in without and bar % GUARD_EVERY == 5:
							_guard_bar(events, t0, beat)
						else:
							_punch_bar(events, t0, beat, energy, intensity, i, rng)
	if modifier != "":
		_modify(events, modifier)
	if not squats:
		_no_squats(events)
	events.sort_custom(func(a, b): return a["t"] < b["t"])
	return _thin_out(events, intensity)


## Leaves out punches that follow too quickly. Combinations keep all of theirs,
## _combo_bar picks a tempo that fits.
static func _thin_out(events: Array, intensity: int) -> Array:
	var out: Array = []
	var last := {"L": -9.0, "R": -9.0}
	var times: Array[float] = []
	var fixed := events.filter(func(e): return e.has("fixed"))
	for e in events:
		if e["type"] == "punch" and not e.has("group"):
			var t: float = e["t"]
			var double := not times.is_empty() and t - times[-1] < 0.01
			if intensity == 1 and not double and not e.has("fixed"):
				# Easy keeps few punches, so the hands take turns. Otherwise only
				# every second beat would be left, always for the same hand.
				e["hand"] = "R" if float(last["L"]) > float(last["R"]) else "L"
			if Extras.in_the_way(e, fixed, GAP[intensity], GAP_HAND[intensity]):
				continue
			if t - float(last[e["hand"]]) < GAP_HAND[intensity] - 0.01:
				continue
			if not double:
				if not times.is_empty() and t - times[-1] < GAP[intensity] - 0.01:
					continue
				if times.filter(func(x): return x > t - 2.0).size() >= CROWD[intensity]:
					continue
				times.append(t)
			last[e["hand"]] = t
		out.append(e)
	return out


## Everything to duck under becomes a wall to step around.
static func _no_squats(events: Array) -> void:
	var side := "L"
	for e in events:
		if e["type"] in ["bar", "slant"]:
			e["type"] = "wall"
			e["side"] = side
		if e["type"] == "wall":
			side = "R" if e["side"] == "L" else "L"


static func _modify(events: Array, modifier: String) -> void:
	var extra: Array = []
	for e in events:
		if e["type"] == "punch" and e["kind"] == "jab":
			if modifier == "haken":
				e["kind"] = "hook"
			elif modifier == "doppelt" and not e.has("fixed"):
				extra.append(_punch(e["t"], "R" if e["hand"] == "L" else "L", "jab", e["y"]))
		elif e["type"] == "wall" and modifier == "kniebeugen":
			e["type"] = "bar"
	for x in extra:
		# Never two targets for the same hand at (almost) the same time.
		if not events.any(func(e): return e["type"] == "punch" and e["hand"] == x["hand"] and absf(e["t"] - x["t"]) < 0.25):
			events.append(x)


## The same combination for some bars. The "call" announces it. From intensity
## 3 on the punches come twice as fast.
static func _combo_bar(events: Array, t0: float, beat: float, energy: int, intensity: int, bar: int, seed: int) -> void:
	var phrase := (bar - 1) / COMBO_BARS
	# Neighbouring phrases never get the same one.
	var known := range(COMBOS.size()).filter(func(i): return COMBOS[i][1] <= intensity)
	var start: int = hash([seed, "combo"]) % known.size()
	var id: int = known[(start + phrase * 3) % known.size()]
	if energy == 0 and bar % 2 == 0:
		return
	events.append({"t": t0, "type": "call", "combo": id})
	var punches: Array = COMBOS[id][2]
	var same_hand := range(1, punches.size()).any(func(i): return punches[i][0] == punches[i - 1][0])
	var quick: bool = intensity >= 3 and beat * 0.5 > (GAP_HAND if same_hand else GAP)[intensity] - 0.01
	var gap := 0.5 if quick else 1.0
	# Twice per bar only where a breath is left in between.
	var twice := quick and punches.size() <= 3 and energy >= (3 if intensity == 3 else 1)
	for q: int in [0, 2] if twice else [0]:
		for i in punches.size():
			var p: Array = punches[i]
			var e := _punch(t0 + (q + i * gap) * beat, p[0], p[1], -0.12 if p[1] == "upper" else 0.0)
			e["group"] = bar * 2 + q / 2
			e["of"] = punches.size()
			events.append(e)


## Two jabs, then hold the guard for the wave on beat 3.
static func _guard_bar(events: Array, t0: float, beat: float) -> void:
	events.append(_punch(t0, "L", "jab", 0.0))
	events.append(_punch(t0 + beat, "R", "jab", 0.0))
	events.append({"t": t0 + 2.5 * beat, "type": "guard"})


## A pose on the first beat, then time to get back and two punches.
static func _pose_bar(events: Array, t0: float, beat: float, energy: int, intensity: int, bar: int, rng: RandomNumberGenerator, squats := true) -> void:
	var ids := PoseWall.ids(intensity, squats)
	var id := ids[rng.randi() % ids.size()]
	var kind := "hook" if intensity >= 3 and rng.randf() < 0.5 else "jab"
	# The easy level alternates between poses and punches.
	if intensity > 1 or bar % 2 == 1:
		events.append({"t": t0, "type": "pose", "pose": id})
	elif energy >= 1:
		events.append(_punch(t0, "L", "jab", 0.0))
	if energy >= 2 or intensity == 1 and energy == 1:
		events.append(_punch(t0 + 2 * beat, "L", kind, 0.0))
		if intensity > 1:
			events.append(_punch(t0 + 3 * beat, "R", kind, 0.0))


static func _punch(t: float, hand: String, kind: String, y: float, x := 0.0) -> Dictionary:
	return {"t": t, "type": "punch", "hand": hand, "kind": kind, "y": y, "x": x}


static func _punch_bar(events: Array, t0: float, beat: float, energy: int, intensity: int, i: int, rng: RandomNumberGenerator) -> void:
	if energy == 0:
		if i % 2 == 0:
			events.append(_punch(t0, "L", "upper", -0.12))
			events.append(_punch(t0 + 2 * beat, "R", "upper", -0.12))
		return
	if energy == 1 or intensity == 1 and i % 2 == 1:
		for q in 4:
			if intensity == 1 and q % 2 == 1:
				continue
			events.append(_punch(t0 + q * beat, "L" if q % 2 == 0 else "R", "jab", rng.randf_range(-0.06, 0.06)))
		return
	var max_pattern := {1: 2, 2: 4, 3: HARD_PATTERNS, 4: PATTERNS.size()}[intensity] as int
	if energy == 2:
		max_pattern = mini(max_pattern, 4)
	# At intensity 4 the easy patterns are left out.
	var min_pattern := 3 if intensity == 4 and energy == 3 else 0
	var pattern: Array = PATTERNS[rng.randi_range(min_pattern, max_pattern - 1)]
	for p in pattern:
		events.append(_punch(t0 + float(p[0]) * beat, p[1], p[2], float(p[3]) + rng.randf_range(-0.04, 0.04)))


static func _dodge_bar(events: Array, t0: float, beat: float, energy: int, intensity: int, wall_side: String, i: int, rng: RandomNumberGenerator) -> String:
	# Every bar starts with an obstacle; the rest of the bar has punches.
	var roll := rng.randf()
	var use_wall := roll < 0.35
	if use_wall:
		events.append({"t": t0, "type": "wall", "side": wall_side})
		wall_side = "R" if wall_side == "L" else "L"
	elif intensity >= 2 and roll < 0.65:
		# Tilted barrier: squat and move to the high side.
		events.append({"t": t0, "type": "slant", "side": "L" if rng.randf() < 0.5 else "R"})
	else:
		events.append({"t": t0, "type": "bar"})
	if intensity == 1 and i % 2 == 1:
		return wall_side
	if intensity >= 3 and energy == 3 and not use_wall and rng.randf() < 0.35:
		events.append({"t": t0 + 2 * beat, "type": "bar"})
		return wall_side
	var kind := "hook" if energy >= 2 and rng.randf() < 0.5 else "jab"
	events.append(_punch(t0 + 2 * beat, "L", kind, 0.0))
	if intensity == 4:
		events.append(_punch(t0 + 2.5 * beat, "R", "jab", 0.0))
		events.append(_punch(t0 + 3 * beat, "L", "upper", -0.12))
		events.append(_punch(t0 + 3.5 * beat, "R", kind, 0.0))
		return wall_side
	events.append(_punch(t0 + 3 * beat, "R", kind, 0.0))
	return wall_side
