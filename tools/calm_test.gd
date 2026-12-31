extends SceneTree
## Checks the generated warm-ups and cool-downs over many seeds.
## Run: godot --headless --xr-mode off -s tools/calm_test.gd
##
## Everything must be reachable for small and tall people, left and right must be
## balanced, nothing may get hectic, and what is switched off must not appear.

const SEEDS := 300
const HEIGHTS := [1.4, 1.75, 2.05]
const WITHOUTS := [[], ["squats"], ["dodging"], ["squats", "dodging", "guards", "poses"]]
## Arm length as a share of the body height: short, usual, long.
const ARMS := [0.29, 0.35, 0.4]
## Degrees from straight ahead to each side, up (below the name of the exercise)
## and down, where the lights are shown.
const VIEW := Vector3(33.0, 18.0, 26.0)
## Actions per second over the whole block, and in any 5 seconds.
const PER_SECOND := 1.0
const PER_5_SECONDS := 7
## Metres per second of the lights.
const FASTEST := {"warmup": 2.0, "cooldown": 1.2}

var problems := {}


func _init() -> void:
	var tracks: Array = JSON.parse_string(FileAccess.get_file_as_string("res://music/tracks.json"))
	var kinds := {}
	var most := {"warmup": 0.0, "cooldown": 0.0}
	var known := {}
	var widest := 0.0
	var highest := 0.0
	var farthest := 0.0
	var fastest := {"warmup": 0.0, "cooldown": 0.0}
	for own: Dictionary in _songs(tracks):
		var mode: String = own["role"]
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
					# The same path again and again: once is enough.
					var same := e.duplicate()
					same.erase("t")
					same.erase("preview")
					if known.has([mode, same]):
						continue
					known[[mode, same]] = true
					for body in HEIGHTS.size() * ARMS.size():
						var h: float = HEIGHTS[body % HEIGHTS.size()]
						var arm: float = ARMS[body / HEIGHTS.size()] * h
						var side := -1.0 if e["hand"] == "L" else 1.0
						var last := Vector3.INF
						for i in 41:
							var p := Flow.point(e, i / 40.0, h, arm)
							var reach := p.distance_to(Vector3(side * Reach.SHOULDER.x * h, Reach.SHOULDER.y * h, 0)) / arm
							farthest = maxf(farthest, reach)
							_check(reach <= Flow.STRETCHES.get(e["path"], Flow.FULL), "%s %s: too far away (%.2f at p=%.2f, %.2f m)" % [mode, e["path"], reach, i / 40.0, h])
							_check(p.y > 0.5 * h, "%s %s: too low" % [mode, e["path"]])
							# Where it is shown, seen from the eyes.
							var seen := p * Calm.LARGER + Vector3(0, h * (Calm.SHOULDERS - Calm.LARGER * Reach.SHOULDER.y - 0.93), -Calm.AWAY)
							var to_side := absf(rad_to_deg(atan2(seen.x, -seen.z)))
							var up := rad_to_deg(atan2(seen.y, -seen.z))
							widest = maxf(widest, to_side)
							highest = maxf(highest, up)
							_check(to_side <= VIEW.x and up <= VIEW.y and up >= -VIEW.z, "%s %s: out of view (%.0f, %.0f)" % [mode, e["path"], to_side, up])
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
	print("CALM actions per second: ", most, "  at most %.0f degrees to the side, %.0f up  farthest: %.2f of the arm  fastest light: " % [widest, highest, farthest], fastest)
	_follow(tracks)
	_catch_up(tracks)
	_elbows()
	_measure()
	for p: String in problems:
		print("CALM FAIL %s (%d times)" % [p, problems[p]])
	print("CALMTEST ", "OK" if problems.is_empty() else "FAILED")
	quit(0 if problems.is_empty() else 1)


## The songs for it, the cool-down also in short.
static func _songs(tracks: Array) -> Array:
	var out := tracks.filter(func(t): return t["role"] in ["warmup", "cooldown"])
	return out + out.filter(func(t): return t["role"] == "cooldown").map(CalmMap.shorter)


## A hand that is late, inexact and keeps the wrong distance still gets the full
## rating. One that just rests in front of the body does not.
func _follow(tracks: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	var worst := 1.0
	var resting := 0.0
	for own: Dictionary in _songs(tracks):
		var mode: String = own["role"]
		for seed in 20:
			for e in MapGen.generate(own, mode, 1, seed):
				if e["type"] != "flow":
					continue
				for lazy: bool in [false, true]:
					var f := _flow(e, own)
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


## The light of an event for a player of usual size.
static func _flow(e: Dictionary, own: Dictionary) -> Flow:
	var f := Flow.new()
	f.setup(e, 1.75, Reach.usual(1.75), 15.0 / float(own["bpm"]))
	return f


## Whoever takes a step to the side finds the exercises in place again soon. While
## leaning into a stretch they stay where they are.
func _catch_up(tracks: Array) -> void:
	for own: Dictionary in _songs(tracks):
		var mode: String = own["role"]
		for seed in 20:
			var flows: Array[Flow] = []
			for e in MapGen.generate(own, mode, 1, seed):
				if e["type"] == "flow":
					flows.append(_flow(e, own))
			for step_at in range(4, int(own["length"]) - 13, 3):
				var stand := Vector3(0.3, 0, 0)
				var now := float(step_at)
				while now < step_at + 13.0:
					stand = Calm.follow(stand, Vector3.ZERO, flows, now, 1.0 / 20.0)
					now += 1.0 / 20.0
				_check(stand.length() < 0.1, "%s: exercises stay behind (%.2f m)" % [mode, stand.length()])
			for f in flows:
				f.free()


## The figure bends its arm like the player: straight when the player's is, also
## to the front, and otherwise both halves keep their length.
func _elbows() -> void:
	for h: float in HEIGHTS:
		var arm := Reach.usual(h)
		var eyes := Vector3(0, h * (Reach.SHOULDER.y + Reach.BELOW), -Reach.BEHIND * h)
		var shoulder := Figure.neck_of(eyes, h) + Vector3(Reach.SHOULDER.x * h, 0, 0)
		# The body stands at 0, like in Flow.point().
		for way: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.UP]:
			for share: float in [0.4, 0.7, 1.0]:
				var fist := Vector3(Reach.SHOULDER.x * h, Reach.SHOULDER.y * h, 0) + way * arm * share
				var elbow := Figure.bend(shoulder, fist, arm, 1.0)
				_check(absf(elbow.distance_to(shoulder) - arm / 2.0) < 0.005 and absf(elbow.distance_to(fist) - arm / 2.0) < 0.005,
					"figure: arm has the wrong length")
				if share == 1.0:
					_check(elbow.distance_to((shoulder + fist) / 2.0) < 0.01, "figure: straight arm is drawn bent")


## Measuring the arms: right for all bodies and directions, and only with both
## arms really out.
func _measure() -> void:
	for h: float in HEIGHTS:
		for share: float in ARMS:
			for turn: float in [0.0, 0.7]:
				var way := Vector3.RIGHT.rotated(Vector3.UP, turn)
				# The eyes are ahead of the shoulders, open arms a bit behind them.
				var back := way.cross(Vector3.UP)
				var body := Vector3(0.1, h * 0.93, 0.2)
				var head := body - back * 0.1
				var fist := func(side: float, length: float, drop: float) -> Vector3:
					return body + back * 0.1 + way * side * (Reach.SHOULDER.x * h + length * h) + Vector3(0, -Reach.BELOW * h - drop, 0)
				var r := Reach.new(h)
				# Arms come up slowly and get straight, stay out, one glitch. The game
				# takes what is there when look() says so.
				var known := false
				for i in 500:
					var out := lerpf(0.5, 1.0, clampf(i / 150.0, 0.0, 1.0)) * share + (0.3 if i == 220 else 0.0)
					if r.look(head, fist.call(-1.0, out, 0.03), fist.call(1.0, out, 0.0), 1.0 / 72.0):
						known = true
						break
				_check(known, "arms never measured")
				_check(absf(r.arm - share * h) < 0.02, "arms measured wrong: %.2f instead of %.2f" % [r.arm, share * h])
				for wrong: Array in [[share, 0.5, share, 0.5], [0.12, 0.0, 0.12, 0.0], [share, 0.0, 0.05, 0.0]]:
					r = Reach.new(h)
					for i in 200:
						r.look(head, fist.call(-1.0, wrong[0], wrong[1]), fist.call(1.0, wrong[2], wrong[3]), 1.0 / 72.0)
					_check(r.arm == 0.0, "arms measured although not held out")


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
