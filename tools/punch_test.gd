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
		"upper":
			var y := clampf(t * p["speed"], -0.35, 0.25)
			return aim + Vector3(side * -0.1 * y, y, -y * 0.35)
	# "guard": both fists up, bobbing with the music.
	var b: float = p["bob"]
	return guard + Vector3(b * sin(t * 13.0 + p["phase"]), b * sin(t * 17.0), b * cos(t * 15.0 + p["phase"]))
