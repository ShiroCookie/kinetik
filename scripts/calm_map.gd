class_name CalmMap
## Builds the warm-up and the cool-down: short exercises that change with the
## seed. Everything counts in steps of one bar (two bars in fast songs, so a step
## always takes 2 to 3.5 seconds). q is a quarter of a step.
##
## Events besides those of MapGen, see calm.gd:
##  exercise – name and hint of what comes now
##  flow     – a light to follow with one hand, paths see Flow._shape()
##  breath   – the breathing ring

## Exercises and their share of the time. "arms" and "legs" stand for one of
## the exercises below. All shares are even: left and right take turns.
const WARMUP := [["loosen", 4], ["twist", 2], ["middle", 4], ["middle", 4], ["middle", 4], ["combo", 6], ["ready", 2]]
const COOLDOWN := [["flow", 6], ["one side", 8], ["both", 4], ["both", 4], ["breathe", 8]]
## After short workouts, see shorter().
const COOLDOWN_SHORT := [["one side", 8], ["both", 4], ["breathe", 4]]
const SHORT_BARS := 18

## [name, hint]
const TEXTS := {
	"circle": ["ARME KREISEN", "Folge dem Licht mit der Faust"],
	"wings": ["FLÜGEL", "Arme weit auf und wieder zu"],
	"eight": ["LIEGENDE ACHT", "Male die Acht nach"],
	"twist": ["OBERKÖRPER DREHEN", "Arme mitschwingen, Hüfte locker"],
	"jabs": ["LOCKERE SCHLÄGE", "Ganz leicht, den Arm lang machen"],
	"stars": ["STERNE GREIFEN", "Berühren reicht"],
	"steps": ["SEITSCHRITTE", "Zur Seite, dann den Stern greifen"],
	"squats": ["TIEF UND HOCH", "Leicht in die Knie, dann strecken"],
	"box": ["BOXEN UND AUSWEICHEN", "Eins, zwei, ausweichen, Doppelschlag"],
	"combo": ["ERSTE KOMBI", ""],
	"ready": ["DURCHATMEN", "Gleich geht es los"],
	"flow": ["LANGSAM FLIESSEN", "Folge dem Licht, ganz ruhig"],
	"over": ["SEITE DEHNEN", "Über den Kopf und zur Seite neigen"],
	"across": ["SCHULTER DEHNEN", "Die andere Hand zieht den Arm heran"],
	"wide": ["BRUST ÖFFNEN", "Arme weit auf, Brust raus, halten"],
	"forward": ["RÜCKEN RUND", "Hände weit nach vorn schieben, halten"],
	"high": ["GANZ GROSS", "Ganz hoch, Schultern mit, halten"],
	"breathe": ["TIEF ATMEN", "Atme mit dem Ring"],
	"rest": ["NUR NOCH ATMEN", "Lass die Arme hängen"],
	"bye": ["GUT GEMACHT!", "Bis zum nächsten Mal"],
}
## A light is seen at most so many seconds before it starts.
const SEEN := 2.6
## Places of the stars: outwards and up from the shoulder, 1 = the whole arm.
const STARS := [[0.3, 0.75], [0.8, 0.15], [0.3, -0.6], [0.6, 0.55], [-0.45, 0.5], [0.65, -0.4]]


## The first part of a song, it fades out at the end. For short workouts.
static func shorter(track: Dictionary) -> Dictionary:
	var out := track.duplicate(true)
	out["cut"] = true
	out["sections"] = []
	var left := SHORT_BARS
	for s: Dictionary in track["sections"]:
		var bars := mini(left, int(s["bars"]))
		if bars > 0:
			out["sections"].append({"bars": bars, "energy": s["energy"]})
		left -= bars
	out["length"] = SHORT_BARS * 240.0 / float(track["bpm"])
	return out


static func generate(track: Dictionary, mode: String, seed: int, without: Array = []) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, mode])
	var bar := 240.0 / float(track["bpm"])
	var bars := 0
	for s in track["sections"]:
		bars += int(s["bars"])
	var per_step := 1 if bar >= 2.0 else 2
	var step := bar * per_step
	# The first two bars are empty to get ready.
	var steps := (bars - 2) / per_step
	var parts := WARMUP if mode == "warmup" else COOLDOWN_SHORT if track.has("cut") else COOLDOWN
	var names := _choose(mode, without, rng)
	if track.has("cut"):
		names = [names[1], names[2], names[4]]
	var total := 0
	for p in parts:
		total += int(p[1])
	var events: Array = []
	var done := 0
	for i in parts.size():
		var from := int(done * steps / float(total) / 2.0) * 2
		done += int(parts[i][1])
		var n := int(done * steps / float(total) / 2.0) * 2 - from
		if n > 0:
			_add(events, names[i], bar * 2.0 + from * step, step, n, rng, without)
	events.sort_custom(func(a, b): return a["t"] < b["t"])
	_early(events)
	return events


## Every light shows up as early as possible, but not much before the hand is
## free: two paths for one hand at once are confusing.
static func _early(events: Array) -> void:
	var free := {"L": 0.0, "R": 0.0}
	for e in events:
		if e["type"] == "flow":
			e["preview"] = clampf(float(e["t"]) - free[e["hand"]] + 0.5, Flow.PREVIEW, SEEN)
			free[e["hand"]] = float(e["t"]) + e["len"] + e.get("hold", 0.0)


## The exercises of today, in order.
static func _choose(mode: String, without: Array, rng: RandomNumberGenerator) -> Array:
	if mode == "cooldown":
		var both := ["wide", "forward", "high"]
		_shuffle(both, rng)
		return ["flow", ["over", "across"][rng.randi() % 2], both[0], both[1], "breathe"]
	# First the arms, then the legs, then both together.
	var middle := [["jabs", "stars"][rng.randi() % 2], "steps", "box"]
	var loose := ["circle", "wings", "eight"]
	if "dodging" in without:
		middle = ["jabs", "stars", "eight"]
		_shuffle(middle, rng)
		loose.pop_back()
	elif not "squats" in without and rng.randf() < 0.5:
		middle[1] = "squats"
	return [loose[rng.randi() % loose.size()], "twist"] + middle + ["combo", "ready"]


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var k := rng.randi_range(0, i)
		var x: Variant = a[i]
		a[i] = a[k]
		a[k] = x


static func _add(events: Array, id: String, t0: float, step: float, n: int, rng: RandomNumberGenerator, without: Array) -> void:
	_say(events, t0, id)
	var first := "L" if rng.randf() < 0.5 else "R"
	match id:
		"circle", "wings", "eight":
			_flows(events, id, t0, step, n, first, rng, 1.5 if id == "eight" else 2.0)
		"twist":
			for i in n / 2:
				_both(events, t0 + i * 2 * step, "twist", 1.75 * step, {"turns": 1.5, "dir": 1.0 if i % 2 == 0 else -1.0})
		"jabs":
			_jabs(events, t0, step, n, first, rng)
		"stars":
			_stars(events, t0, step, n, first, rng)
		"steps":
			_steps(events, t0, step, n, first)
		"squats":
			_squats(events, t0, step, n)
		"box":
			_box(events, t0, step, n, first, not "squats" in without)
		"combo":
			_combo(events, t0, step, n, rng)
		"ready":
			_ready_up(events, t0, step, n)
		"flow":
			_flows(events, ["circle", "wings", "eight", "arc"][rng.randi() % 4], t0, step, n, first, rng, 1.0)
		"breathe":
			_breathe(events, t0, step, n)
		_:
			_stretch(events, id, t0, step, n, first)


## When an exercise begins, or -1.
static func start_of(events: Array, text: String) -> float:
	for e in events:
		if e["type"] == "exercise" and e["text"] == text:
			return e["t"]
	return -1.0


static func _say(events: Array, t: float, id: String) -> void:
	events.append({"t": t, "type": "exercise", "text": TEXTS[id][0], "hint": TEXTS[id][1]})


static func _other(hand: String) -> String:
	return "R" if hand == "L" else "L"


static func _flow(events: Array, t: float, hand: String, path: String, length: float, more := {}) -> void:
	var e := {"t": t, "type": "flow", "hand": hand, "path": path, "len": length}
	e.merge(more)
	events.append(e)


static func _both(events: Array, t: float, path: String, length: float, more := {}) -> void:
	for hand: String in ["L", "R"]:
		_flow(events, t, hand, path, length, more)


static func _star(events: Array, t: float, hand: String, at: Array) -> void:
	_flow(events, t, hand, "star", 0.0, {"x": at[0], "y": at[1]})


## One hand, the other one, then both. Two steps each. If there is little time,
## both at once.
static func _flows(events: Array, path: String, t0: float, step: float, n: int, first: String, rng: RandomNumberGenerator, turns: float) -> void:
	var dir := 1.0 if rng.randf() < 0.5 else -1.0
	for i in n / 2:
		var t := t0 + i * 2 * step
		var more := {"turns": turns, "dir": dir if i % 2 == 0 else -dir}
		if i >= 2 or path == "wings" and turns == 1.0 or n < 6 and path != "eight":
			# Two eights at once would get in each other's way.
			_both(events, t, "circle" if path == "eight" else path, 1.75 * step, more)
		else:
			# Single hands go the same way, so both sides do the same.
			more["dir"] = dir
			_flow(events, t, first if i == 0 else _other(first), path, 1.75 * step, more)


## Two light punches per step. They wander up, down or outwards.
static func _jabs(events: Array, t0: float, step: float, n: int, first: String, rng: RandomNumberGenerator) -> void:
	var way := rng.randi() % 3
	for i in n:
		var f := float(i) / maxi(n - 1, 1)
		var y: float = [lerpf(-0.14, 0.16, f), lerpf(0.16, -0.14, f), 0.1 * sin(f * TAU)][way]
		var x: float = 0.0 if way < 2 else 0.12 * (i % 2)
		for k in 2:
			var hand := first if k == 0 else _other(first)
			var t := t0 + (i + 0.5 * k) * step
			events.append(MapGen._punch(t, hand, "jab", y, x * (-1.0 if hand == "L" else 1.0)))
			# Both fists together at the end.
			if i == n - 1:
				events.append(MapGen._punch(t, _other(hand), "jab", y, x * (1.0 if hand == "L" else -1.0)))


## One star per step: the same place left and right, then two times both.
static func _stars(events: Array, t0: float, step: float, n: int, first: String, rng: RandomNumberGenerator) -> void:
	var places := STARS.duplicate()
	_shuffle(places, rng)
	for i in n:
		var t := t0 + i * step
		if i >= n - 2:
			for hand: String in ["L", "R"]:
				_star(events, t, hand, STARS[n - 1 - i])
		else:
			_star(events, t, first if i % 2 == 0 else _other(first), places[(i / 2) % places.size()])


## Around a wall to one side, and a star out there.
static func _steps(events: Array, t0: float, step: float, n: int, first: String) -> void:
	for i in n:
		var free := first if i % 2 == 0 else _other(first)
		events.append({"t": t0 + i * step, "type": "wall", "side": _other(free)})
		_star(events, t0 + (i + 0.5) * step, free, [0.75, 0.1 if i % 4 < 2 else 0.4])


## Under a bar, a bit lower each time, and every other time up to the stars.
static func _squats(events: Array, t0: float, step: float, n: int) -> void:
	for i in n:
		events.append({"t": t0 + i * step, "type": "bar", "y": lerpf(0.16, 0.04, float(i) / maxi(n - 1, 1))})
		if i % 2 == 1:
			for hand: String in ["L", "R"]:
				_star(events, t0 + (i + 0.5) * step, hand, STARS[0])


## Two punches, around or under something, and up again with both fists.
static func _box(events: Array, t0: float, step: float, n: int, first: String, squats: bool) -> void:
	for i in n:
		var t := t0 + i * step
		if i % 2 == 0:
			events.append(MapGen._punch(t, first, "jab", 0.0))
			events.append(MapGen._punch(t + 0.5 * step, _other(first), "jab", 0.0))
			continue
		if squats and i % 4 == 1:
			events.append({"t": t, "type": "bar", "y": 0.1})
		else:
			events.append({"t": t, "type": "wall", "side": first if i % 4 == 1 else _other(first)})
		for hand: String in ["L", "R"]:
			events.append(MapGen._punch(t + 0.5 * step, hand, "jab", 0.0))


## Slow combinations of the easy ones, two steps each: the same one twice with the
## hands swapped, then a longer one.
static func _combo(events: Array, t0: float, step: float, n: int, rng: RandomNumberGenerator) -> void:
	var pairs := [0, 3]
	var triples := [1, 2]
	for i in n / 2:
		var id: int = pairs[rng.randi() % 2] if i == 0 else triples[rng.randi() % 2] if i == 2 else -1
		if id >= 0:
			events.append({"t": t0 + 2 * i * step, "type": "call", "combo": id})
			pairs = [id, id]
		var punches: Array = MapGen.COMBOS[pairs[0]][2]
		for k in punches.size():
			var hand: String = punches[k][0]
			var e := MapGen._punch(t0 + (2 * i + k * 0.5) * step, hand if i % 2 == 0 else _other(hand), punches[k][1], 0.0)
			e["group"] = i
			e["of"] = punches.size()
			events.append(e)


## One deep breath with both arms, then two double punches: ready.
static func _ready_up(events: Array, t0: float, step: float, n: int) -> void:
	_both(events, t0, "loop", 1.75 * step)
	if n < 3:
		return
	for k in 2:
		for hand: String in ["L", "R"]:
			events.append(MapGen._punch(t0 + (2 + 0.5 * k) * step, hand, "jab", 0.0))


## Four steps each: move there and hold, long enough to feel it. One side after the
## other, or both.
static func _stretch(events: Array, path: String, t0: float, step: float, n: int, first: String) -> void:
	for i in n / 4:
		var t := t0 + i * 4 * step
		var more := {"hold": 2.5 * step}
		if path in ["over", "across"]:
			var hand := first if i % 2 == 0 else _other(first)
			_flow(events, t, hand, path, step, more)
			if path == "across":
				_flow(events, t, _other(hand), "pull", step, more)
		else:
			_both(events, t, path, step, more)


## 1.5 steps in and 2.25 out: 4 and 6 seconds at 90 BPM. The hands go along,
## the last breath is without them.
static func _breathe(events: Array, t0: float, step: float, n: int) -> void:
	var rounds := n / 4
	for i in rounds:
		var t := t0 + i * 4 * step
		events.append({"t": t, "type": "breath", "in": 1.5 * step, "out": 2.25 * step})
		if i < rounds - 1 or rounds == 1:
			_both(events, t, "loop", 3.75 * step, {"up": 0.4})
		else:
			_say(events, t, "rest")
		if i == rounds - 1:
			_say(events, t + 3.25 * step, "bye")
