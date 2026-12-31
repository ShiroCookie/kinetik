extends SceneTree
## Simulates realistic fist movements with tracking noise against the hit test.
## Run: godot --headless --xr-mode off -s tools/punch_test.gd
##
## Checks that proper punches count, that the direction matters and that hands
## moving around in the guard do not destroy anything.

const RUNS := 300
## People are up to this many seconds early or late.
const OFF_BEAT := 0.12
const CHEST := 1.4
const SPEED := 15.45 / Game.APPROACH

## [target, movement, expected, smallest share in percent]
## Mixed-up directions may pass now and then: better generous than unfair.
const CASES := [
	["jab", "jab", "clean", 98], ["hook", "hook", "clean", 97], ["upper", "upper", "clean", 97],
	["hook", "loose_hook", "clean", 98],
	["hook", "jab", "not_clean", 94], ["upper", "jab", "not_clean", 97], ["jab", "hook", "not_clean", 85],
	["jab", "guard", "none", 95], ["hook", "guard", "none", 95], ["upper", "guard", "none", 95],
	["jab", "other_hand", "not_clean", 100], ["hook", "other_hand", "not_clean", 100],
]

## One fist at the big orb: [movement, middle and width of the swing seen from the
## surface in metres, swings per second (from, to), hits per swing, one hit more is fine].
const FINALE_CASES := [
	["jabs", 0.0, 0.18, 1.5, 3.0, 1.0],
	["short", -0.12, 0.11, 2.5, 3.5, 1.0],
	["shake", 0.05, 0.045, 5.0, 8.0, 0.0],
	["slow", 0.0, 0.15, 0.4, 0.9, 0.0],
	["guard", 0.2, 0.05, 1.0, 3.0, 0.0],
]

## Armoured target: [movement, speed from, speed to (added to the needed one),
## wanted result, smallest share in percent].
const POWER_CASES := [
	["jab", 0.4, 4.0, "burst", 97], ["hook", 0.4, 4.0, "burst", 97],
	["jab", -1.0, -0.4, "crack", 98], ["hook", -1.0, -0.4, "crack", 98],
	["other_hand", 0.4, 4.0, "crack", 97], ["guard", 0.0, 0.0, "none", 95],
]

## Weaving: [what the player does, seconds late, wanted result of every crossing,
## smallest share in percent].
const WEAVE_CASES := [
	["clean", 0.0, "under", 99], ["clean", 0.2, "under", 97], ["clean", -0.2, "under", 97],
	["upright", 0.0, "over", 99], ["still", 0.0, "none", 100], ["squat", 0.0, "none", 97],
]

var rng := RandomNumberGenerator.new()


func _init() -> void:
	run.call_deferred()


func run() -> void:
	rng.seed = 1
	var failed := false
	for hz: float in [72.0, 90.0]:
		for c: Array in CASES:
			var count := {"perfect": 0, "good": 0, "ok": 0, "none": 0}
			for i in RUNS:
				count[_punch(c[0], c[1], "L" if i % 2 == 0 else "R", 1.0 / hz)] += 1
			var right: int = {"clean": count["perfect"] + count["good"], "not_clean": count["ok"] + count["none"], "none": count["none"]}[c[2]]
			var share := 100.0 * right / RUNS
			var ok: bool = share >= c[3]
			failed = failed or not ok
			print("PUNCH %s %d Hz target=%-5s movement=%-10s want=%-9s %5.1f %%  %s" % ["ok  " if ok else "FAIL", hz, c[0], c[1], c[2], share, count])
	for hz: float in [72.0, 90.0]:
		for c: Array in FINALE_CASES:
			var share := 0.0
			for i in RUNS:
				share += 100.0 / RUNS if _hammer(c, 1.0 / hz) else 0.0
			var ok: bool = share >= 97.0
			failed = failed or not ok
			print("PUNCH %s %d Hz finale movement=%-6s %5.1f %%" % ["ok  " if ok else "FAIL", hz, c[0], share])
	for hz: float in [72.0, 90.0]:
		for level in [1, 2, 3, 4]:
			for c: Array in POWER_CASES:
				var count := {"burst": 0, "crack": 0, "none": 0}
				for i in RUNS / 2:
					var need: float = PowerTarget.NEED[level - 1]
					var speed := rng.randf_range(maxf(need + c[1], Strike.ASSIST_SPEED + 0.1), need + c[2])
					count[_power(c[0], speed, need, "L" if i % 2 == 0 else "R", 1.0 / hz)] += 1
				var share: float = 100.0 * count[c[3]] / (RUNS / 2)
				var ok: bool = share >= c[4]
				failed = failed or not ok
				print("PUNCH %s %d Hz power level=%d movement=%-10s want=%-5s %5.1f %%  %s" % ["ok  " if ok else "FAIL", hz, level, c[0], c[3], share, count])
	for height: float in [1.40, 1.75, 2.05]:
		for bpm: float in [110.0, 140.0]:
			for slow: bool in [true, false]:
				for c: Array in WEAVE_CASES:
					var share := 0.0
					for i in RUNS / 3:
						share += 100.0 / (RUNS / 3) * _weave(c[0], c[1], c[2], height, 60.0 / bpm, slow)
					var ok: bool = share >= c[3] - 0.01
					failed = failed or not ok
					print("WEAVE %s %.2f m %d BPM %s player=%-7s %+.1f s want=%-5s %5.1f %%" % ["ok  " if ok else "FAIL", height, bpm, "slow" if slow else "fast", c[0], c[1], c[2], share])
	failed = not _maps() or failed
	# A broken point hides the arrow of the weaving, or its head.
	var arrow: PackedVector3Array = Weave._build_arrow().surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	for p in arrow:
		if not p.is_finite():
			print("FAIL weave: broken point in the arrow")
			failed = true
	print("PUNCHTEST ", "FAILED" if failed else "OK")
	quit(1 if failed else 0)


## One attempt. Returns the rating or "none".
func _punch(kind: String, movement: String, side: String, dt: float) -> String:
	var target := Target.new()
	target.setup(side, kind, 0.0)
	target.base = Target.hit_point(side, kind) + Vector3(0, CHEST - (0.12 if kind == "upper" else 0.0), 0)
	root.add_child(target)
	var hand := Hand.new()
	hand.setup(side if movement != "other_hand" else ("R" if side == "L" else "L"), null)
	hand.manual = true
	root.add_child(hand)
	var p := {
		"side": -1.0 if side == "L" else 1.0, "speed": rng.randf_range(2.5, 7.5), "offset": rng.randf_range(-OFF_BEAT, OFF_BEAT),
		"radius": rng.randf_range(0.36, 0.48), "aim": target.base + Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05), rng.randf_range(-0.03, 0.03)),
		"rise": rng.randf_range(-0.15, 0.15), "phase": rng.randf_range(0, TAU), "bob": rng.randf_range(0.03, 0.07)}
	if movement == "loose_hook":
		p.merge({"speed": rng.randf_range(1.8, 6.5), "radius": rng.randf_range(0.28, 0.6), "turn": rng.randf_range(-0.5, 0.5), "stop": rng.randf_range(-0.05, 0.5),
			"rise": rng.randf_range(-0.2, 0.2), "offset": rng.randf_range(-0.18, 0.18), "aim": target.base + Vector3(0, rng.randf_range(-0.1, 0.2), rng.randf_range(-0.14, 0.14))}, true)
	var result := "none"
	var t := -0.7
	while t < 0.3 and result == "none":
		t += dt
		target.move_to(-t, SPEED)
		hand.position = _path(movement, t - p["offset"], p) + Vector3(rng.randfn(0, 0.0015), rng.randfn(0, 0.0015), rng.randfn(0, 0.0015))
		hand.track(dt)
		result = Strike.judge(target, hand).get("rating", "none")
	target.free()
	hand.free()
	return result


## One attempt at an armoured target. Returns "burst", "crack" or "none".
func _power(movement: String, speed: float, need: float, side: String, dt: float) -> String:
	var kind := movement if movement == "hook" else "jab"
	var target := PowerTarget.new()
	target.setup(side, kind, 0.0)
	target.need = need
	target.base = Target.hit_point(side, kind) + Vector3(0, CHEST, 0)
	root.add_child(target)
	var hand := Hand.new()
	hand.setup(side if movement != "other_hand" else ("R" if side == "L" else "L"), null)
	hand.manual = true
	root.add_child(hand)
	var p := {
		"side": -1.0 if side == "L" else 1.0, "speed": speed, "radius": rng.randf_range(0.36, 0.48), "rise": rng.randf_range(-0.15, 0.15),
		"aim": target.base + Vector3(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.07, 0.07), rng.randf_range(-0.03, 0.03)),
		"phase": rng.randf_range(0, TAU), "bob": rng.randf_range(0.03, 0.07)}
	var late := rng.randf_range(-OFF_BEAT, OFF_BEAT)
	var result := ""
	var t := -0.7
	while t < 0.3 and result == "":
		t += dt
		target.move_to(-t, SPEED)
		hand.position = _path(movement, t - late, p) + Vector3(rng.randfn(0, 0.0015), rng.randfn(0, 0.0015), rng.randfn(0, 0.0015))
		hand.track(dt)
		result = target.watch(hand)
	target.free()
	hand.free()
	return result if result != "" else "none"


## One rope with one player. Returns the share of crossings with this result.
func _weave(player: String, late: float, want: String, height: float, beat: float, slow: bool) -> float:
	var watch := Weave.Watch.new(slow)
	# Bodies differ, and so do the depth and the width of the movement.
	var eyes := height * rng.randf_range(0.915, 0.945)
	var low := height * (Weave.HEIGHT - rng.randf_range(0.015, 0.10))
	var width := rng.randf_range(0.5, 1.2)
	var middle := rng.randf_range(-0.05, 0.05)
	var phase := rng.randf_range(0.0, TAU)
	var first := -1.0 if rng.randf() < 0.5 else 1.0
	var right := 0
	var t := -2.0
	while t < 9.0:
		t += 1.0 / 72.0 / beat
		var head := Weave.path(Vector3(0, eyes, 0), t - late / beat, first, watch.times, low)
		head.x = head.x * width + middle
		match player:
			"upright":
				head.y = eyes
			"still":
				head = Vector3(middle, eyes, 0)
			"squat":
				head.x = middle
		head += Vector3(sin(t * 5.0 + phase) * 0.004, cos(t * 4.0 + phase) * 0.004, 0)
		if watch.look(t, head, height * Weave.HEIGHT) == want:
			right += 1
	return float(right) / watch.times.size()


## The bars with power punches and ropes, in every song, mode and level.
func _maps() -> bool:
	var tracks: Array = JSON.parse_string(FileAccess.get_file_as_string("res://music/tracks.json"))
	var problems: Array[String] = []
	var powers := 0
	var ropes := 0
	var songs := {"power": 0, "weave": 0}
	for track: Dictionary in tracks:
		var beat := 60.0 / float(track["bpm"])
		var end: float = track["length"] - Finale.BARS * 4.0 * beat
		for mode: String in MapGen.MODE_NAMES:
			for seed in 3:
				for modifier: String in ["", "haken", "doppelt"]:
					var bars := {}
					for level in [1, 2, 3, 4]:
						var name := "%s %s seed=%d %s level=%d" % [track["title"], mode, seed, modifier, level]
						var events := MapGen.generate(track, mode, level, seed, modifier)
						var special := events.filter(func(e): return e.has("power") or e["type"] == "weave")
						bars[level] = special.map(func(e): return [e["type"], roundi(e["t"] / beat), e.get("hand", ""), e["side"] if e.has("side") else ""])
						if track["role"] != "main" or mode in ["warmup", "cooldown"]:
							if mode in ["warmup", "cooldown"] and not special.is_empty():
								problems.append(name + ": in a calm block")
							continue
						var last := {"L": -99.0, "R": -99.0}
						for e: Dictionary in special:
							if e["type"] == "weave":
								ropes += 1
								if e["t"] + 8.0 * beat > end + 0.01:
									problems.append(name + ": rope in the finale")
								if events.any(func(o): return o["type"] in ["bar", "slant", "wall", "pose", "guard"] and o["t"] > e["t"] - beat and o["t"] < e["t"] + 7.9 * beat):
									problems.append(name + ": obstacle under the rope")
								continue
							powers += 1
							if e["t"] - last[e["hand"]] < 20.0:
								problems.append(name + ": same hand after %.1f s" % (e["t"] - last[e["hand"]]))
							last[e["hand"]] = e["t"]
							if e["t"] > end - beat:
								problems.append(name + ": power punch in the finale")
							if events.any(func(o): return o != e and o["type"] != "call" and absf(o["t"] - e["t"]) < beat * 0.99):
								problems.append(name + ": power punch not alone")
						_check_gaps(events, level, name, problems)
						if modifier == "" and seed == 0:
							for id: String in songs:
								if mode == {"power": "rhythmus", "weave": "ausweichen"}[id] and level == 2:
									var n := special.filter(func(e): return e.has("power") if id == "power" else e["type"] == "weave").size()
									songs[id] += n
									if n < 2:
										problems.append(name + ": only %d times %s" % [n, id])
					if bars.values().any(func(b): return b != bars[1]):
						problems.append("%s %s %s: levels do not agree" % [track["title"], mode, modifier])
			for part: Array in [["power"], ["weave"], ["squats"], ["dodging"]]:
				for e in MapGen.generate(track, mode, 2, 1, "", part):
					if part == ["power"] and e.has("power") or part != ["power"] and e["type"] == "weave":
						problems.append("%s %s: not left out: %s" % [track["title"], mode, part])
	for p in problems.slice(0, 12):
		print("  ", p)
	print("MAPS %s power=%d weave=%d per song: power %.1f weave %.1f problems=%d" % ["ok  " if problems.is_empty() else "FAIL", powers, ropes,
		songs["power"] / 10.0, songs["weave"] / 10.0, problems.size()])
	return problems.is_empty()


## Punches next to the special ones keep the shortest times of their level.
func _check_gaps(events: Array, level: int, name: String, problems: Array[String]) -> void:
	var punches := events.filter(func(e): return e["type"] == "punch")
	for i in range(1, punches.size()):
		for j in range(maxi(0, i - 3), i):
			var a: Dictionary = punches[j]
			var b: Dictionary = punches[i]
			var gap: float = b["t"] - a["t"]
			if not (a.has("fixed") or b.has("fixed")):
				continue
			if gap < (MapGen.GAP_HAND if a["hand"] == b["hand"] else MapGen.GAP)[level] - 0.05:
				problems.append(name + ": gap %.2f s %s" % [gap, b])
	for e: Dictionary in punches:
		var crowd := {}
		for o: Dictionary in punches:
			if o["t"] <= e["t"] and o["t"] > e["t"] - 2.0:
				crowd[snappedf(o["t"], 0.01)] = true
		# Combinations pick a tempo of their own.
		if not e.has("group") and not punches.any(func(o): return o.has("group")) and (e.has("fixed") or punches.any(func(o): return o.has("fixed") and o["t"] < e["t"] and o["t"] > e["t"] - 2.0)) and crowd.size() > MapGen.CROWD[level]:
			problems.append(name + ": %d punches in two seconds" % crowd.size())


## Four seconds of swinging at the big orb. True if the right number of hits counts.
func _hammer(c: Array, dt: float) -> bool:
	var hand := Hand.new()
	hand.setup("L", null)
	hand.manual = true
	root.add_child(hand)
	var fist := Finale.Fist.new()
	var orb := Vector3(0, CHEST, -0.8)
	var way := Vector3(rng.randf_range(-0.6, 0.6), rng.randf_range(-0.6, 0.3), 1.0).normalized()
	var pace := rng.randf_range(c[3], c[4])
	var hits := 0
	var t := 0.0
	while t < 4.0:
		t += dt
		hand.position = orb + way * (Finale.RADIUS + c[1] + c[2] * cos(t * TAU * pace)) + Vector3(rng.randfn(0, 0.0015), rng.randfn(0, 0.0015), rng.randfn(0, 0.0015))
		hand.track(dt)
		if fist.punch(hand.global_position, hand.velocity, orb, Finale.RADIUS):
			hits += 1
	hand.free()
	var want: float = 4.0 * pace * c[5]
	return hits >= int(want) and hits <= int(want) + 1


## Position of the fist, t = 0 when it reaches the aim.
func _path(movement: String, t: float, p: Dictionary) -> Vector3:
	var side: float = p["side"]
	var aim: Vector3 = p["aim"]
	var guard := Vector3(side * 0.18, CHEST + 0.06, -0.24)
	match movement:
		"jab", "other_hand":
			# Straight from the guard to the target and a bit further.
			var way := aim - guard
			return guard + way * clampf(1.0 + t * p["speed"] / way.length(), 0.0, 1.35)
		"hook":
			# An arc around the body, a bit rising or falling.
			var r: float = p["radius"]
			var phi := clampf(PI / 2.0 + t * p["speed"] / r, 0.35, 2.4)
			return aim + Vector3(side * r * cos(phi), p["rise"] * (phi - PI / 2.0), r - r * sin(phi))
		"loose_hook":
			# Like people who are tired or new to it: too high or low, too near or far,
			# off the beat, pushed forward or pulled back, sometimes stopped early.
			var r: float = p["radius"]
			var phi := clampf(t * p["speed"] / r, -1.3, p["stop"] / r)
			return aim + Vector3(-side * sin(phi) * r, p["rise"] * phi, r - r * cos(phi)).rotated(Vector3.UP, p["turn"] * side)
		"upper":
			var y := clampf(t * p["speed"], -0.35, 0.25)
			return aim + Vector3(side * -0.1 * y, y, -y * 0.35)
	# "guard": both fists up, bobbing with the music.
	var b: float = p["bob"]
	return guard + Vector3(b * sin(t * 13.0 + p["phase"]), b * sin(t * 17.0), b * cos(t * 15.0 + p["phase"]))
