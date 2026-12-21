class_name MapGen
## Builds beat maps at runtime from a track's BPM and section energies,
## so every track can be played in every mode and at every intensity.
##
## Modes: "warmup", "rhythmus", "ausweichen", "mix", "cooldown".
## Intensity: 1 (easy) .. 3 (hard).

const MODE_NAMES := {
	"warmup": "Aufwärmen",
	"rhythmus": "Rhythmus",
	"ausweichen": "Ausweichen",
	"mix": "Mix",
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
]


static func generate(track: Dictionary, mode: String, intensity: int, seed: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var beat := 60.0 / float(track["bpm"])
	var bar_len := beat * 4.0
	var events: Array = []
	var bar := 0
	var wall_side := "L"
	for section in track["sections"]:
		var energy := int(section["energy"])
		for i in int(section["bars"]):
			var t0 := bar * bar_len
			bar += 1
			# Leave the first two bars empty to get ready.
			if bar <= 2:
				continue
			var phrase_dodge := mode == "ausweichen" or (mode == "mix" and (bar / 4) % 2 == 1)
			match mode:
				"warmup", "cooldown":
					_calm_bar(events, t0, beat, energy, mode, rng)
				_:
					if phrase_dodge and energy >= 1:
						wall_side = _dodge_bar(events, t0, beat, energy, intensity, wall_side, i, rng)
					else:
						_punch_bar(events, t0, beat, energy, intensity, i, rng)
	events.sort_custom(func(a, b): return a["t"] < b["t"])
	return events


static func _punch(t: float, hand: String, kind: String, y: float, x := 0.0) -> Dictionary:
	return {"t": t, "type": "punch", "hand": hand, "kind": kind, "y": y, "x": x}


static func _calm_bar(events: Array, t0: float, beat: float, energy: int, mode: String, rng: RandomNumberGenerator) -> void:
	# Gentle jabs every two beats; cool-down reaches higher and wider to stretch.
	var reach := 0.22 if mode == "cooldown" else 0.08
	for q in [0, 2]:
		var hand := "L" if q == 0 else "R"
		var y := rng.randf_range(-0.05, reach)
		var x := rng.randf_range(0.0, reach) * (-1.0 if hand == "L" else 1.0)
		if energy == 0 and q == 2:
			continue
		events.append(_punch(t0 + q * beat, hand, "jab", y, x))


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
	var max_pattern := {1: 2, 2: 4, 3: PATTERNS.size()}[intensity] as int
	if energy == 2:
		max_pattern = mini(max_pattern, 4)
	var pattern: Array = PATTERNS[rng.randi_range(0, max_pattern - 1)]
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
	if intensity == 3 and energy == 3 and not use_wall and rng.randf() < 0.35:
		events.append({"t": t0 + 2 * beat, "type": "bar"})
		return wall_side
	var kind := "hook" if energy >= 2 and rng.randf() < 0.5 else "jab"
	events.append(_punch(t0 + 2 * beat, "L", kind, 0.0))
	events.append(_punch(t0 + 3 * beat, "R", kind, 0.0))
	return wall_side
