class_name FirstLook
extends Node3D
## Draws one of everything a block can show, tiny and far away, while the
## countdown runs. The graphics chip prepares shaders and letters when they are
## drawn for the first time; in the middle of a song that would be a hitch.

const FRAMES := 8
const PLACE := Vector3(0, 1.2, -70)

var _left := FRAMES


func setup(mode: String, h: float) -> void:
	position = PLACE
	scale = Vector3.ONE * 0.02
	var parts: Array[Node3D] = []
	for hand: String in ["L", "R"]:
		var t := Target.new()
		t.setup(hand, "hook", 0.0)
		parts.append(t)
	if mode != "cooldown":
		for type: String in ["bar", "slant", "wall"]:
			var o := Obstacle.new()
			o.setup(type, "L", 0.0, h * 0.8)
			parts.append(o)
	if not mode in ["warmup", "cooldown"]:
		var g := Guard.new()
		g.setup(0.0, h)
		parts.append(g)
		for hand: String in ["L", "R"]:
			var t := PowerTarget.new()
			t.setup(hand, "hook", 0.0)
			parts.append(t)
		var w := Weave.new()
		w.build(h)
		parts.append(w)
	for p in parts:
		add_child(p)
	if parts[0] is Target:
		(parts[0] as Target).link_to(Vector3(0.44, 0, 0))
	# These place themselves in the world, so they are not scaled.
	Fx.shatter(self, PLACE, Fx.LEFT, Vector3.FORWARD, 0.2)
	var words := ""
	for w: String in ["PERFEKT", "GUT", "ANDERE HAND", "GERADE!", "VON DER SEITE!", "VON UNTEN!", "IM TAKT", "WUMMS!", "MEHR SCHWUNG!", "TIEFER!",
			"UNTER DEM SEIL DURCH!", "KRAFTSCHLAG", "PENDELN", "Ausholen und einmal richtig fest", "Unter dem Seil von Seite zu Seite"]:
		words += tr(w)
	for size: int in [72, 100, 150]:
		var l := Fx.label(words + "×+0123456789 km/h", size, Fx.TEXT, 0.001)
		add_child(l)
	var names := ""
	for c: Array in MapGen.COMBOS:
		names += tr(c[0])
	add_child(Fx.label(names, 90, Fx.WARN, 0.001))


func _process(_delta: float) -> void:
	_left -= 1
	if _left <= 0:
		queue_free()
