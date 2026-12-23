extends SceneTree
## Checks the generated warm-ups and cool-downs over many seeds.
## Run: godot --headless --xr-mode off -s tools/calm_test.gd
##
## Everything must be reachable for small and tall people, left and right must be
## balanced, nothing may get hectic, and what is switched off must not appear.

const SEEDS := 300
const HEIGHTS := [1.4, 1.75, 2.05]
const WITHOUTS := [[], ["squats"], ["dodging"], ["squats", "dodging", "guards", "poses"]]
## Shoulders and arm (to the fist), as a share of the body height.
const SHOULDER := Vector2(0.1, 0.82)
const ARM := 0.36
## Metres to each side.
const WIDEST := 0.56
## Actions per second over the whole block, and in any 5 seconds.
const PER_SECOND := 1.0
const PER_5_SECONDS := 7
## Metres per second of the lights.
const FASTEST := {"warmup": 1.3, "cooldown": 0.7}

var problems := {}


func _init() -> void:
	var tracks: Array = JSON.parse_string(FileAccess.get_file_as_string("res://music/tracks.json"))
	var kinds := {}
	var most := {"warmup": 0.0, "cooldown": 0.0}
	var widest := 0.0
	var farthest := 0.0
	var fastest := {"warmup": 0.0, "cooldown": 0.0}
	for mode: String in ["warmup", "cooldown"]:
		var own: Dictionary = tracks.filter(func(t): return t["role"] == mode)[0]
		for seed in SEEDS:
			for without: Array in WITHOUTS:
				var events := MapGen.generate(own, mode, 1, seed, "", without)
				var titles := events.filter(func(e): return e["type"] == "exercise").map(func(e): return e["text"])
				kinds[mode + " " + " > ".join(titles)] = true
				_check(titles.size() >= 4, mode + ": too few exercises")
				_check(events == MapGen.generate(own, mode, 1, seed, "", without), mode + ": seed not repeatable")
				var hands := {"L": 0, "R": 0}
				var times := {}
				for e: Dictionary in events:
					var type: String = e["type"]
					_check(not (type in ["bar", "wall"] and "dodging" in without), mode + ": dodging although switched off")
					_check(not (type == "bar" and "squats" in without), mode + ": squat although switched off")
					if type in ["exercise", "breath", "call"]:
						continue
					times[snappedf(e["t"], 0.01)] = true
					_check(e["t"] + e.get("len", 0.0) + e.get("hold", 0.0) <= float(own["length"]) + 0.01, mode + ": after the end")
					if e.has("hand"):
						hands[e["hand"]] += 1
					if type != "flow":
						continue
					for h: float in HEIGHTS:
						var side := -1.0 if e["hand"] == "L" else 1.0
						var last := Vector3.INF
						for i in 41:
							var p := Flow.point(e, i / 40.0, h)
							widest = maxf(widest, absf(p.x))
							var reach := p.distance_to(Vector3(side * SHOULDER.x * h, SHOULDER.y * h, 0)) / h
							farthest = maxf(farthest, reach)
							_check(reach <= ARM, "%s %s: too far away (%.2f at p=%.2f, %.2f m)" % [mode, e["path"], reach, i / 40.0, h])
							_check(absf(p.x) <= WIDEST, "%s %s: too wide" % [mode, e["path"]])
							_check(p.y > 0.55 * h, "%s %s: too low" % [mode, e["path"]])
							_check(p.z < -0.2, "%s %s: too close to the face" % [mode, e["path"]])
							if i > 0 and e["len"] > 0.0:
								var v: float = p.distance_to(last) / (e["len"] / 40.0)
								fastest[mode] = maxf(fastest[mode], v)
								_check(v <= FASTEST[mode], "%s %s: light too fast (%.2f)" % [mode, e["path"], v])
							last = p
				_check(absi(hands["L"] - hands["R"]) <= 1, "%s: not balanced %s" % [mode, hands])
				# Both hands at once are one action.
				var ts := times.keys()
				ts.sort()
				most[mode] = maxf(most[mode], ts.size() / float(own["length"]))
				for i in ts.size():
					var k := i
					while k < ts.size() and ts[k] < ts[i] + 5.0:
						k += 1
					_check(k - i <= PER_5_SECONDS, "%s: %d actions in 5 seconds" % [mode, k - i])
				_check(ts.size() / float(own["length"]) <= PER_SECOND, mode + ": too many actions")
				_check_overlap(events, mode)
	print("CALM different warm-ups and cool-downs: ", kinds.size())
	print("CALM actions per second: ", most, "  widest: %.2f m  farthest: %.2f of the height  fastest light: " % [widest, farthest], fastest)
	_follow(tracks)
	for p: String in problems:
		print("CALM FAIL %s (%d times)" % [p, problems[p]])
	print("CALMTEST ", "OK" if problems.is_empty() else "FAILED")
	quit(0 if problems.is_empty() else 1)


## A hand that is late, inexact and keeps the wrong distance still gets the full
## rating. One that just rests in front of the body does not.
func _follow(tracks: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var worst := 1.0
	var resting := 0.0
	for mode: String in ["warmup", "cooldown"]:
		var own: Dictionary = tracks.filter(func(t): return t["role"] == mode)[0]
		for seed in 20:
			for e in MapGen.generate(own, mode, 1, seed):
				if e["type"] != "flow":
					continue
				for lazy: bool in [false, true]:
					var f := Flow.new()
					f.setup(e, 1.75, 15.0 / float(own["bpm"]))
					var side := -1.0 if e["hand"] == "L" else 1.0
					var off := Vector3(rng.randf_range(-0.07, 0.07), rng.randf_range(-0.07, 0.07), rng.randf_range(-0.15, 0.15))
					var now: float = e["t"] - 0.5
					while now < f.end() + Flow.LATE:
						f.touch(Vector3(side * 0.2, 1.3, -0.25) if lazy else f.at(now - 0.25) + off, now)
						now += 1.0 / 72.0
					if lazy:
						resting = maxf(resting, f.share())
						_check(f.share() < Calm.PERFECT, "%s %s: done by just resting" % [mode, e["path"]])
					else:
						worst = minf(worst, f.share())
						_check(f.share() >= Calm.PERFECT, "%s %s: too strict (%.2f)" % [mode, e["path"], f.share()])
					f.free()
	print("CALM late and inexact hand: at least %.2f of the beads, resting hand: at most %.2f" % [worst, resting])


## No hand has two things to do at once.
func _check_overlap(events: Array, mode: String) -> void:
	var busy := {"L": -1.0, "R": -1.0}
	for e: Dictionary in events:
		if not e.has("hand"):
			continue
		_check(e["t"] > busy[e["hand"]] + 0.3, "%s: two things for one hand" % mode)
		busy[e["hand"]] = e["t"] + e.get("len", 0.0) + e.get("hold", 0.0)


func _check(ok: bool, what: String) -> void:
	if not ok:
		problems[what] = problems.get(what, 0) + 1
