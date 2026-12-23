extends "res://tools/punch_test.gd"
## Which moment does the hit test report for a punch that is exactly on the beat,
## early or late? And does the player get the right tip from it?
## Run: godot --headless --xr-mode off -s tools/timing_test.gd

const PUNCHES := 300
## [usual offset, spread, expected habit], in seconds
const PLAYERS := [
	[0.0, 0.03, ""], [-0.04, 0.03, ""], [0.04, 0.03, ""], [0.05, 0.08, ""],
	[-0.09, 0.03, "early"], [-0.12, 0.04, "early"], [0.1, 0.04, "late"], [0.14, 0.05, "late"],
]


func run() -> void:
	rng.seed = 1
	var failed := false
	for kind: String in ["jab", "hook", "upper"]:
		for speed: float in [2.5, 3.5, 5.0, 7.0]:
			var raw := 0.0
			var t := Technique.new()
			for i in PUNCHES:
				var got := _timed(kind, speed, 0.0)
				if not got.is_empty():
					raw += got[0]
					t.hit("L", kind, true, true, got[0], got[1])
			var mean := t.off_sum / t.timed
			# A very fast straight needs a moment until its speed is measured.
			var ok := absf(mean) < 0.025 and t.timed == PUNCHES
			failed = failed or not ok
			print("TIMING %s %-5s %.1f m/s on the beat: noticed %+.3f s, corrected %+.3f s" % ["ok  " if ok else "FAIL", kind, speed, raw / t.timed, mean])
	for p: Array in PLAYERS:
		var t := Technique.new()
		var on_beat := 0
		var praise := 0
		for i in PUNCHES:
			var got := _timed(["jab", "hook", "upper"][i % 3], rng.randf_range(2.5, 7.5), rng.randfn(p[0], p[1]))
			if got.is_empty():
				t.miss("L", "jab")
				continue
			on_beat += 1 if t.hit("L", ["jab", "hook", "upper"][i % 3], true, true, got[0], got[1]) else 0
			# One punch per second.
			praise += 1 if t.praise_now(i) else 0
		var ok: bool = t.habit() == p[2]
		failed = failed or not ok
		print("TIMING %s player %+.2f s, spread %.2f s: habit=%-5s average %+.3f s, on the beat %d %%, praised every %d s" % ["ok  " if ok else "FAIL", p[0], p[1], t.habit(), t.off_sum / t.timed, 100 * on_beat / PUNCHES, PUNCHES / maxi(1, praise)])
	print("TIMINGTEST ", "FAILED" if failed else "OK")
	quit(1 if failed else 0)


## One punch that is so many seconds off the beat. Returns [moment it was noticed, speed].
func _timed(kind: String, speed: float, off: float) -> Array:
	var target := Target.new()
	target.setup("L", kind, 0.0)
	target.base = Target.hit_point("L", kind) + Vector3(0, CHEST - (0.12 if kind == "upper" else 0.0), 0)
	root.add_child(target)
	var hand := Hand.new()
	hand.setup("L", null)
	hand.manual = true
	root.add_child(hand)
	var p := {"side": -1.0, "speed": speed, "radius": rng.randf_range(0.36, 0.48), "rise": rng.randf_range(-0.15, 0.15),
		"aim": target.base + Vector3(rng.randf_range(-0.05, 0.05), rng.randf_range(-0.05, 0.05), rng.randf_range(-0.03, 0.03))}
	var out := []
	var dt := 1.0 / 72.0
	var t := -0.7 + rng.randf() * dt
	while t < 0.3 and out.is_empty():
		t += dt
		target.move_to(-t, SPEED)
		hand.position = _path(kind, t - off, p) + Vector3(rng.randfn(0, 0.0015), rng.randfn(0, 0.0015), rng.randfn(0, 0.0015))
		hand.track(dt)
		if Strike.judge(target, hand).get("rating", "") in ["perfect", "good"]:
			out = [t, hand.speed()]
	target.free()
	hand.free()
	return out
