class_name Weave
extends Node3D
## A glowing rope runs along the lane through the middle, a bit below the eyes.
## The player slips under it from side to side: low in the middle, up outside.
## Green arrows on the rope show the way and arrive on the beat of the crossing.
##
## Only the head counts, and only two things: did it get to the other side, and
## were the eyes below the rope on the way. One rope is built per block and used
## again. It takes two draw calls.

## Height of the rope as a share of the body height. Eyes are at about 0.93, so
## bending the knees by a tenth of the body height is enough.
const HEIGHT := 0.84
## The head is on a side when it is this far away from the rope.
const SIDE := 0.06
## Where the arrows end and where the autopilot stands.
const STEP := 0.28
const POINTS := 150
## Beats the rope is there, and the beats of the crossings.
const FROM := 0.5
const TO := 7.5
const CROSSINGS := [2.0, 4.0, 6.0]
const SLOW_CROSSINGS := [2.0, 6.0]

var active := false
var _game: Game
var _watch := Watch.new()
var _start := 0.0
var _beat := 0.5
var _side := -1.0
var _mood := 0.0
var _rope: ShaderMaterial
var _arrows: MultiMesh
var _arrow_mat: ShaderMaterial

static var _rope_mesh: ArrayMesh
static var _arrow_mesh: ArrayMesh


## Follows the head and decides about the crossings, one after the other.
class Watch:
	## Beats of the crossings, and which one comes next.
	var times: Array = []
	var next := 0
	## Beats a crossing may be early or late: up to the middle between two.
	var window := 1.0
	var _side := 0.0
	var _low := 9.0
	var _last := Vector3.ZERO

	func _init(slow := false) -> void:
		times = SLOW_CROSSINGS if slow else CROSSINGS
		window = 2.0 if slow else 1.0

	## Call once per frame. t: beats since the start, rope: its height. Returns ""
	## or what became of a crossing: "under", "over" (touched the rope) or "none".
	func look(t: float, head: Vector3, rope: float) -> String:
		var seen := _change(head, rope)
		if next >= times.size() or t <= float(times[next]) - window:
			return ""
		if seen == "" and t <= float(times[next]) + window:
			return ""
		next += 1
		return seen if seen != "" else "none"

	## Did the head change sides in this frame?
	func _change(head: Vector3, rope: float) -> String:
		if absf(head.x) <= SIDE:
			_low = minf(_low, head.y)
			_last = head
			return ""
		var now := signf(head.x)
		var result := ""
		if _side != 0.0 and now != _side:
			# In one frame from side to side? Then the way between counts.
			result = "under" if minf(_low, (_last.y + head.y) / 2.0) < rope else "over"
		_side = now
		_low = 9.0
		_last = head
		return result


func setup(game: Game) -> void:
	_game = game
	build(game.main.player_height)
	visible = false


func build(h: float) -> void:
	if _rope_mesh == null:
		_rope_mesh = _build_rope()
		_arrow_mesh = _build_arrow()
	_rope = ShaderMaterial.new()
	_rope.shader = preload("res://shaders/rope.gdshader")
	_rope.set_shader_parameter("color", Fx.WARN)
	var rope := Fx.mesh(_rope_mesh, _rope, Vector3(0, h * HEIGHT, 0))
	rope.custom_aabb = AABB(Vector3(-1, -1, -20), Vector3(2, 2, 20))
	add_child(rope)
	_arrows = MultiMesh.new()
	_arrows.transform_format = MultiMesh.TRANSFORM_3D
	_arrows.mesh = _arrow_mesh
	_arrows.instance_count = CROSSINGS.size()
	_arrow_mat = ShaderMaterial.new()
	_arrow_mat.shader = preload("res://shaders/rope_arrow.gdshader")
	_arrow_mat.set_shader_parameter("color", Fx.GOOD)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _arrows
	mi.material_override = _arrow_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1, 0, -60), Vector3(2, 3, 60))
	mi.scale.y = h
	add_child(mi)


## Starts with an event of the beat map, see Extras.add_bar().
func begin(e: Dictionary) -> void:
	active = true
	visible = true
	_start = e["t"]
	_beat = e["beat"]
	_side = -1.0 if e["side"] == "L" else 1.0
	_mood = 0.0
	_watch = Watch.new(e["slow"])
	var times := _watch.times
	var s := _game.stats
	if s["weaves"] == 0:
		Extras.explain(_game, "PENDELN", "Unter dem Seil von Seite zu Seite", Fx.GOOD, _game.approach + 2.0 * _beat)
	s["weaves"] += times.size()
	s["obstacles"] += times.size()
	var side := _side
	for i in times.size():
		_arrows.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(-side, 1, 1)), Vector3(0, 0, -(times[i] * _beat) * _game._speed())))
		side = -side
	_arrows.visible_instance_count = times.size()


## Called by the running block every frame.
func update(delta: float) -> void:
	if not active:
		return
	var head: Vector3 = _game.main.head.global_position
	var speed := _game._speed()
	var t := _game.song_time - _start
	position.z = head.z
	_rope.set_shader_parameter("travel", t * speed)
	_rope.set_shader_parameter("from", (FROM * _beat - t) * speed)
	_rope.set_shader_parameter("to", (TO * _beat - t) * speed)
	(get_child(1) as Node3D).position.z = t * speed
	_mood = move_toward(_mood, 0.0, delta * 2.5)
	_rope.set_shader_parameter("mood", _mood)
	var how := _watch.look(t / _beat, head, _game.main.player_height * HEIGHT)
	if how != "":
		_decide(how, head)
	if t > (TO + 0.5) * _beat:
		active = false
		visible = false


func _decide(how: String, head: Vector3) -> void:
	var s := _game.stats
	if how == "under":
		s["dodges"] += 1
		s["weaves_ok"] += 1
		s["score"] += POINTS * _game._multiplier()
		# Lifting the body by about 20 cm.
		s["kcal"] += 0.15 * _game._weight_factor()
		_mood = 1.0
		_game.sounds.swish()
		Fx.popup(_game, head + Vector3(0, 0.25, -1.0), "SCHÖN!", Fx.GOOD)
		return
	s["bumps"] += 1
	s["combo"] = 0
	_mood = -1.0
	_game.sounds.bump()
	for hand: Hand in _game.main.hands.values():
		hand.rumble(0.6, 0.15)
	Fx.popup(_game, head + Vector3(0, 0.1, -0.8), "TIEFER!" if how == "over" else "UNTER DEM SEIL DURCH!", Fx.WARN)


## Where the autopilot puts its head.
func safe_head(standing: Vector3) -> Vector3:
	var t := (_game.song_time - _start) / _beat
	# Before and after it the obstacles of the other bars count.
	if not active or t < -1.0 or t > float(_watch.times[-1]) + 0.8:
		return standing
	return path(standing, t, _side, _watch.times, _game.main.player_height * (HEIGHT - 0.05))


## A smooth way for the head. t: beats since the start, low: height in the middle.
static func path(standing: Vector3, t: float, first: float, times: Array, low: float) -> Vector3:
	var x := first * smoothstep(-1.0, 0.0, t)
	var y := standing.y
	for c: float in times:
		var u := clampf((t - c) / 1.5 + 0.5, 0.0, 1.0)
		x = lerpf(x, -x, smoothstep(0.0, 1.0, u)) if u < 1.0 else -x
		y = minf(y, lerpf(standing.y, low, pow(sin(PI * u), 0.7)) if u > 0.0 and u < 1.0 else y)
	return Vector3(x * STEP, y, standing.z)


## A ribbon that rope.gdshader turns towards the camera, up to 18 m long.
static func _build_rope() -> ArrayMesh:
	const N := 36
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in N + 1:
		var d := 0.3 + 17.7 * pow(float(i) / N, 2.0)
		for s: float in [-1.0, 1.0]:
			st.set_uv(Vector2(s, d))
			st.add_vertex(Vector3(0, 0, -d))
	return st.commit()


## The way of the head from left to right with an arrowhead at the end. x in
## metres, y as a share of the body height. UV: along the way 0..1, across -1..1.
static func _build_arrow() -> ArrayMesh:
	const N := 24
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	var at := func(s: float) -> Vector2: return Vector2(lerpf(-STEP, STEP, s), 0.925 - 0.165 * pow(maxf(0.0, sin(PI * s)), 1.2))
	# x and y have different scales, 1.75 makes the ribbon equally wide.
	var add := func(s: float, wide: float) -> void:
		var p: Vector2 = at.call(s)
		var way: Vector2 = (at.call(s + 0.01) - at.call(s - 0.01)) * Vector2(1, 1.75)
		var across := way.normalized().orthogonal() * wide / Vector2(1, 1.75)
		for e: float in [-1.0, 1.0]:
			st.set_uv(Vector2(s, e))
			st.add_vertex(Vector3(p.x + across.x * e, p.y + across.y * e, 0))
	for i in N + 1:
		add.call(0.86 * i / N, 0.034)
	add.call(0.86, 0.085)
	add.call(1.0, 0.0)
	return st.commit()
