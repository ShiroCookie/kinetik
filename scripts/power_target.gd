class_name PowerTarget
extends Target
## A heavy target in armour that wants one really hard punch. Hard enough: it
## bursts. Too weak: the armour cracks, and that still counts as a hit.
##
## Its surface is closer to the player than that of a normal target, so the arm
## is still bent when the fist arrives. Hitting harder than needed gives nothing.

const SIZE := 0.18
## Speed in m/s it takes to burst it, by intensity.
const NEED := [3.0, 3.5, 4.0, 4.5]
const POINTS := 1000
const CRACK_POINTS := 100
## Fists are fastest right at the hit, so their speed is watched this long.
const SETTLE := 0.07
const FLY_SECONDS := 0.8

var need := 3.5
var _fist: Hand
var _clean := false
var _hint := ""
var _best := 0.0
var _since := 0.0
var _flying := -1.0
var _aimed: Node3D
var _halo: MeshInstance3D

static var _mesh: ArrayMesh
static var _shader: Shader = preload("res://shaders/armor.gdshader")
static var _materials := {}


func _init() -> void:
	swing = 0.08


func _ready() -> void:
	if _mesh == null:
		_mesh = _build_mesh()
	if not _materials.has(hand):
		var m := ShaderMaterial.new()
		m.shader = _shader
		m.set_shader_parameter("color", color)
		_materials[hand] = m
	_materials[hand].set_shader_parameter("burst", -1.0)
	_halo = Fx.halo(color, SIZE * 5.0, 0.55)
	add_child(_halo)
	_aimed = Node3D.new()
	var dir := strike_dir() if is_directional() else Vector3.BACK
	_aimed.basis = Basis.looking_at(-dir)
	add_child(_aimed)
	var shell := Fx.mesh(_mesh, _materials[hand])
	shell.scale = Vector3.ONE * SIZE
	shell.custom_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	_aimed.add_child(shell)
	# Straight ones have a trail as well: this is where the force has to go.
	for i in TRAIL_COUNT:
		var g := Node3D.new()
		g.add_child(Skins.guide(color))
		_aimed.add_child(g)
		_trail.append(g)
	_process(0.0)


func _process(delta: float) -> void:
	if _flying >= 0.0:
		_flying += delta
		_materials[hand].set_shader_parameter("burst", _flying)
		if _flying > FLY_SECONDS:
			queue_free()
		return
	_phase = fmod(_phase + delta * 1.6, 1.0)
	for i in _trail.size():
		var p := fmod(_phase + float(i) / _trail.size(), 1.0)
		_trail[i].position.z = SIZE + 0.04 + 0.42 * (1.0 - p)
		_trail[i].scale = Vector3.ONE * lerpf(0.4, 1.9, p)


## Watches one hand. Returns "" (nothing yet), "burst" or "crack".
func watch(fist: Hand) -> String:
	if fist.since_hit >= Strike.REST:
		var hit := Strike.judge(self, fist)
		var clean: bool = not hit.is_empty() and hit["rating"] != "ok"
		if not hit.is_empty() and (_fist == null or clean and not _clean):
			if _fist == null:
				_since = remaining
			_fist = fist
			_clean = clean
			_hint = hit["hint"]
			_best = 0.0
	if _fist != fist:
		return ""
	_best = maxf(_best, fist.speed())
	if _clean and _best >= need:
		return "burst"
	return "crack" if _since - remaining > SETTLE or remaining < -0.28 else ""


## Checks one hand and does everything that follows from a hit.
func try_hit(game: Game, fist: Hand) -> bool:
	var result := ""
	if game.main.desktop:
		# A mouse click is always hard enough.
		if fist.global_position.distance_to(global_position) <= Strike.ASSIST:
			result = "burst" if fist.side == hand else "crack"
			_hint = "ANDERE HAND"
			_best = need
	else:
		result = watch(fist)
	if result == "":
		return false
	fist.since_hit = 0.0
	var burst := result == "burst"
	game._add_combo()
	game._seen += 1
	game._hit += 1
	var s := game.stats
	s["perfect" if burst else "ok"] += 1
	s["score"] += (POINTS if burst else CRACK_POINTS) * game._multiplier()
	s["top_speed"] = maxf(s["top_speed"], _best)
	# Too weak is not a mistake in the technique. The time does not count: a hard
	# swing is noticed later than a quick jab.
	game.technique.counts[hand + "_" + kind]["clean" if burst or _clean else ("direction" if fist.side == hand else "hand")] += 1
	if burst:
		s["powers_ok"] += 1
		Fx.popup(game, global_position, tr("WUMMS!") + "\n%d km/h" % roundi(_best * 3.6), color.lightened(0.3), 100)
	else:
		# Too weak: friendly, and says how much was missing.
		var text := tr(_hint) if _hint != "" else tr("MEHR SCHWUNG!") + "\n%d / %d km/h" % [floori(_best * 3.6), ceili(need * 3.6)]
		Fx.popup(game, global_position, text, Fx.WARN)
	Fx.shatter(game, global_position, color, fist.velocity, 1.0 if burst else 0.2)
	fist.rumble(1.0 if burst else 0.5, 0.22 if burst else 0.08)
	if burst:
		game.main.hands["R" if fist.side == "L" else "L"].rumble(0.4, 0.15)
		_flash(game)
	game.sounds.power(burst, fist.side)
	_break(burst)
	return true


## The plates fly off, everything else is gone at once.
func _break(burst: bool) -> void:
	resolved = true
	_flying = 0.0
	_halo.visible = false
	for g in _trail:
		g.visible = false
	_materials[hand].set_shader_parameter("force", 1.0 if burst else 0.35)


func _flash(game: Game) -> void:
	var flash := Fx.halo(color.lightened(0.4), 1.7, 0.9)
	game.add_child(flash)
	flash.global_position = global_position + Vector3(0, 0, -0.3)
	var tw := flash.create_tween()
	tw.tween_property(flash.material_override, "shader_parameter/strength", 0.0, 0.3)
	tw.tween_callback(flash.queue_free)


## A glowing core in eleven thick five-sided plates. The twelfth is missing: that
## is the hit side, +Z. UV.x: 0 = flat top of a plate, 1 = its edge, 2 = its side.
## CUSTOM0 = middle of the plate and a random number, below 0 = the core.
static func _build_mesh() -> ArrayMesh:
	var g := (1.0 + sqrt(5.0)) / 2.0
	var mids: Array[Vector3] = []
	for s: float in [-1.0, 1.0]:
		for r: float in [-1.0, 1.0]:
			mids.append_array([Vector3(s, r * g, 0), Vector3(0, s, r * g), Vector3(r * g, 0, s)])
	var turn := Basis(Quaternion(mids[0].normalized(), Vector3.BACK))
	for i in mids.size():
		mids[i] = turn * mids[i].normalized()
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for n in mids:
		if n.z > 0.99:
			continue
		var near := mids.filter(func(m: Vector3): return m.dot(n) > 0.4 and m.dot(n) < 0.6)
		var x := (near[0] - n * n.dot(near[0]) as Vector3).normalized()
		var y := n.cross(x)
		near.sort_custom(func(a: Vector3, b: Vector3): return atan2(a.dot(y), a.dot(x)) < atan2(b.dot(y), b.dot(x)))
		var data := Color(n.x, n.y, n.z, rng.randf())
		for i in 5:
			var a: Vector3 = (n + near[i] + near[(i + 1) % 5]).normalized()
			var b: Vector3 = (n + near[(i + 1) % 5] + near[(i + 2) % 5]).normalized()
			var ring := func(c: Vector3, share: float, r: float) -> Vector3: return n.lerp(c, share).normalized() * r
			var a1: Vector3 = ring.call(a, 0.66, 1.03)
			var b1: Vector3 = ring.call(b, 0.66, 1.03)
			var a2: Vector3 = ring.call(a, 0.9, 0.95)
			var b2: Vector3 = ring.call(b, 0.9, 0.95)
			var a3: Vector3 = ring.call(a, 0.9, 0.78)
			var b3: Vector3 = ring.call(b, 0.9, 0.78)
			_triangle(st, data, [n * n.dot(a1), a1, b1], [0, 0, 0])
			_triangle(st, data, [a1, a2, b1], [0, 1, 0])
			_triangle(st, data, [b1, a2, b2], [0, 1, 1])
			_triangle(st, data, [a2, a3, b2], [2, 2, 2])
			_triangle(st, data, [b2, a3, b3], [2, 2, 2])
	const U := 20
	const V := 12
	var ball := func(u: int, v: int) -> Vector3:
		return Vector3(sin(PI * v / V) * cos(TAU * u / U), sin(PI * v / V) * sin(TAU * u / U), cos(PI * v / V)) * 0.84
	for u in U:
		for v in V:
			for p: Vector2i in [Vector2i(u, v), Vector2i(u, v + 1), Vector2i(u + 1, v), Vector2i(u + 1, v), Vector2i(u, v + 1), Vector2i(u + 1, v + 1)]:
				var at: Vector3 = ball.call(p.x, p.y)
				st.set_normal(at.normalized())
				st.set_uv(Vector2(3, 0))
				st.set_custom(0, Color(0, 0, 0, -1))
				st.add_vertex(at)
	return st.commit()


## Flat, with its front facing outwards. edge: UV.x of the corners.
static func _triangle(st: SurfaceTool, data: Color, corners: Array, edge: Array) -> void:
	var normal := ((corners[2] - corners[0]) as Vector3).cross(corners[1] - corners[0]).normalized()
	# Outwards from the middle of the plate, seen from the axis through it.
	var n := Vector3(data.r, data.g, data.b)
	var middle: Vector3 = (corners[0] + corners[1] + corners[2]) / 3.0
	var out := middle - n * 0.7
	var order := [0, 1, 2]
	if normal.dot(out) < 0.0:
		normal = -normal
		order = [0, 2, 1]
	for i: int in order:
		st.set_normal(normal)
		st.set_uv(Vector2(edge[i], 0))
		st.set_custom(0, data)
		st.add_vertex(corners[i])
