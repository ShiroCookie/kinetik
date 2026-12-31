class_name Flow
extends Node3D
## A light that one hand follows, touches or rests in. It moves along a path of
## small beads, which light up when the fist comes by. Speed and direction do not
## matter. Used in the warm-up and the cool-down, see calm.gd and calm_map.gd.
##
## Places are metres from the spot where the player stands. calm.gd shows them
## larger and further away, where they are easy to see.

## The fist counts from this far away. Depth hardly counts, unless it is the
## exercise.
const REACH := 0.17
const DEPTH := 0.25
## Where the depth is the exercise it counts more, but short of it is fine.
const DEPTH_FORWARD := 0.6
## The furthest any path goes, as a share of the arm.
const FULL := 0.96
## Stretches go to the end of the arm, or beyond: there the body has to help.
const STRETCHES := {"over": 1.12, "forward": 1.0, "high": 1.0}
## So much of the depth is shown, unless it is the exercise: a fist that is on its
## light must look like that, also with the arm further out than needed.
const FLAT := 0.3
## A bead can be collected so many seconds before and after the light gets there.
const EARLY := 0.5
const LATE := 0.7
## Seconds from the first look to the start.
const PREVIEW := 1.3
const HOLD_RING := 0.14

static var _bead_mesh: SphereMesh
static var _ball_mesh: SphereMesh
static var _ring_mesh: TorusMesh
static var _star_mesh: ArrayMesh
static var _bead_mat: StandardMaterial3D
static var _mats := {}

var side := "L"
var path := "star"
var start := 0.0
## Seconds along the path, and seconds to stay at its end.
var length := 0.0
var hold := 0.0
## Seconds it can be seen before it starts.
var preview := PREVIEW
var color := Fx.LEFT
var collected := 0
## Where the fist should be for each bead, when, and whether it was there.
var _points := PackedVector3Array()
var _times := PackedFloat32Array()
var _got := PackedByteArray()
var _first := 0
## Number of steps between beads along the path, without the ones for holding.
var _moves := 0
var _beads: MultiMesh
var _light: Node3D
var _halo: ShaderMaterial
var _ring: MeshInstance3D
var _touch := 0.0


## e: a "flow" event from CalmMap. height, arm: of the player. step: seconds per bead.
func setup(e: Dictionary, height: float, arm: float, step: float) -> void:
	side = e["hand"]
	path = e["path"]
	start = e["t"]
	length = e.get("len", 0.0)
	hold = e.get("hold", 0.0)
	preview = e.get("preview", PREVIEW)
	color = Fx.LEFT if side == "L" else Fx.RIGHT
	var n := maxi(1, roundi(length / step) + 1) if length > 0.0 else 1
	_moves = n - 1
	for i in n:
		_points.append(point(e, float(i) / maxi(n - 1, 1), height, arm))
		_times.append(start + length * i / maxi(n - 1, 1))
	if hold > 0.0:
		var m := roundi(hold / step)
		for i in m:
			_points.append(_points[n - 1])
			_times.append(start + length + hold * (i + 1) / m)
	_got.resize(_points.size())


func _ready() -> void:
	_make_shared()
	_light = Node3D.new()
	add_child(_light)
	_light.add_child(Fx.mesh(_star_mesh if length <= 0.0 else _ball_mesh, _mats[side]))
	var glow := Fx.halo(color, 0.45, 0.4)
	_halo = glow.material_override
	_light.add_child(glow)
	# Closes in on the light: the moment it starts.
	_ring = Fx.mesh(_ring_mesh, _mats[side])
	_ring.rotation_degrees.x = 90
	_light.add_child(_ring)
	if _points.size() == 1:
		return
	_beads = MultiMesh.new()
	_beads.transform_format = MultiMesh.TRANSFORM_3D
	_beads.use_colors = true
	_beads.mesh = _bead_mesh
	_beads.instance_count = _points.size()
	_beads.visible_instance_count = 0
	for i in _points.size():
		_paint(i, 1.0, color.darkened(0.25))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _beads
	mi.material_override = _bead_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


static func _make_shared() -> void:
	if _bead_mesh:
		return
	_bead_mesh = SphereMesh.new()
	_bead_mesh.radius = 0.009
	_bead_mesh.height = 0.018
	_bead_mesh.radial_segments = 14
	_bead_mesh.rings = 6
	_ball_mesh = SphereMesh.new()
	_ball_mesh.radius = 0.055
	_ball_mesh.height = 0.11
	_ball_mesh.radial_segments = 20
	_ball_mesh.rings = 10
	_star_mesh = _make_star(0.095, 0.045, 0.035)
	_ring_mesh = TorusMesh.new()
	_ring_mesh.inner_radius = 0.092
	_ring_mesh.outer_radius = 0.1
	_ring_mesh.rings = 32
	_ring_mesh.ring_segments = 6
	_bead_mat = Fx.flat_mat(Color.WHITE)
	_bead_mat.vertex_color_use_as_albedo = true
	_bead_mat.vertex_color_is_srgb = true
	_mats = {"L": Fx.orb_mat(Fx.LEFT, 0.7, 1.6), "R": Fx.orb_mat(Fx.RIGHT, 0.7, 1.6)}


## A five-pointed star, thickest in the middle.
static func _make_star(outer: float, inner: float, thick: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)
	for i in 10:
		var a := Vector3(sin(i * TAU / 10), cos(i * TAU / 10), 0) * (outer if i % 2 == 0 else inner)
		var b := Vector3(sin((i + 1) * TAU / 10), cos((i + 1) * TAU / 10), 0) * (inner if i % 2 == 0 else outer)
		for v: Vector3 in [Vector3(0, 0, thick), a, b, Vector3(0, 0, -thick), b, a]:
			st.add_vertex(v)
	st.generate_normals()
	return st.commit()


## Where the fist belongs at p (0..1), in metres from the spot where the player
## stands. Everything follows the length of the arm.
static func point(e: Dictionary, p: float, height: float, arm: float) -> Vector3:
	var v := _shape(e, p)
	if v.z == 0.0:
		# A bit in front of the body, less the further out the fist is.
		v.z = -0.35 * sqrt(maxf(0.0, 1.0 - v.x * v.x - v.y * v.y)) - 0.05
	var side := -1.0 if e["hand"] == "L" else 1.0
	return Vector3((Reach.SHOULDER.x * height + v.x * arm) * side, Reach.SHOULDER.y * height + v.y * arm, v.z * arm)


## The paths, seen from the shoulder: x outwards, y up, z back. 1 is the whole
## arm. Nothing goes beyond FULL, so nobody has to lock the elbow, except for
## the STRETCHES.
static func _shape(e: Dictionary, p: float) -> Vector3:
	var turns: float = e.get("turns", 1.0)
	var dir: float = e.get("dir", 1.0)
	var a := p * TAU * turns * dir
	var soft := smoothstep(0.0, 1.0, p)
	match String(e["path"]):
		"circle":
			# Grows from round to round.
			var r := lerpf(0.3, 0.45, p)
			return Vector3(0.35 + r * sin(a), r * cos(a), 0)
		"eight":
			return Vector3(-0.05 + 0.6 * sin(a), 0.3 * sin(2.0 * a), 0)
		"wings":
			# From the middle wide open and back.
			var w := 0.5 - 0.5 * cos(a)
			return Vector3(lerpf(-0.1, 0.86, w), lerpf(-0.2, 0.06, w) + 0.12 * sin(a), 0)
		"arc":
			# Along the side of the body all the way up and back down.
			var u := 0.5 - 0.5 * cos(p * TAU * turns)
			return Vector3(0.08 + 0.72 * sin(u * PI), lerpf(-0.62, 0.85, u), 0)
		"loop":
			# Up in front of the body, down at the sides. up: share of the way up.
			var up: float = e.get("up", 0.5)
			if p < up:
				return Vector3(-0.08, lerpf(-0.65, 0.84, smoothstep(0.0, 1.0, p / up)), 0)
			var d := smoothstep(0.0, 1.0, (p - up) / (1.0 - up))
			return Vector3(-0.08 + 0.85 * sin(d * PI), lerpf(0.84, -0.65, d), 0)
		"over":
			# Stretches the side: up and over the head.
			return Vector3(lerpf(0.45, -0.62, soft) + 0.3 * sin(soft * PI), -0.55 + 1.45 * sin(soft * PI / 2.0), 0)
		"across":
			return Vector3(lerpf(0.3, -0.82, soft), lerpf(-0.12, 0.0, soft), 0)
		"pull":
			# The other hand pulls the elbow of "across" to the body.
			return Vector3(lerpf(0.15, -0.38, soft), lerpf(-0.6, 0.0, soft), 0)
		"twist":
			# Both hands swing to the same side, so the body turns.
			return Vector3((-0.62 if e["hand"] == "L" else 0.62) * sin(a), -0.2 - 0.08 * cos(2.0 * a), 0)
		"wide":
			return Vector3(lerpf(-0.1, 0.94, soft), lerpf(-0.2, 0.05, soft), 0)
		"forward":
			return Vector3(lerpf(0.25, -0.15, soft), lerpf(-0.4, -0.1, soft), lerpf(-0.35, -0.97, soft))
		"high":
			return Vector3(0.05 + 0.35 * sin(soft * PI), lerpf(-0.4, 0.98, soft), 0)
	return Vector3(e["x"], e["y"], 0)


## All beads are collected and the light has arrived.
func complete(now: float) -> bool:
	return collected == _points.size() and (now >= end() or length <= 0.0)


## Is the player leaning into a stretch? Then the goal must not follow the head.
## Only then: whoever has taken a step must find the lights in place again.
func leaning(now: float) -> bool:
	return hold > 0.0 and now > start + length * 0.5 and now < end()


func end() -> float:
	return start + length + hold


## Share of the beads that were collected.
func share() -> float:
	return float(collected) / _points.size()


## Place of the light at this moment, in the coordinates of the player.
func at(now: float) -> Vector3:
	if length <= 0.0:
		return _points[0]
	var f := clampf((now - start) / length, 0.0, 1.0) * _moves
	var i := mini(int(f), _moves - 1)
	return _points[i].lerp(_points[i + 1], f - i)


## Where a place is drawn.
func shown(p: Vector3) -> Vector3:
	return p if path == "forward" else p * Vector3(1, 1, FLAT)


## Collects what the fist reaches. fist: metres from where the player stands.
## Returns the number of new beads.
func touch(fist: Vector3, now: float) -> int:
	var fresh := 0
	while _first < _times.size() and now - _times[_first] > LATE:
		if _got[_first] == 0 and _beads:
			_paint(_first, 0.7, Fx.MUTED.darkened(0.6))
		_first += 1
	for i in range(_first, _times.size()):
		if _times[i] - now > EARLY:
			break
		if _got[i] == 1:
			continue
		var d := fist - _points[i]
		d.z *= DEPTH_FORWARD if path == "forward" else DEPTH
		if d.length() < REACH:
			_got[i] = 1
			fresh += 1
			if _beads:
				_paint(i, 1.35, color.lightened(0.6))
	collected += fresh
	if fresh > 0:
		_touch = 1.0
	return fresh


func _paint(i: int, size: float, c: Color) -> void:
	var p := shown(_points[i])
	if _times[i] > start + length + 0.001:
		# The beads for holding stand in a circle around the light.
		var a := (_times[i] - start - length) / hold * TAU
		p += Vector3(sin(a), cos(a), 0) * HOLD_RING
	_beads.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * size), p))
	_beads.set_instance_color(i, c)


## Shows the state at this moment. The game calls it, so a pause stops it too.
func show_at(now: float, delta: float) -> void:
	var before := start - now
	visible = before < preview
	if not visible:
		return
	var come := clampf(1.0 - before / preview, 0.0, 1.0)
	_light.position = shown(at(now))
	_light.scale = Vector3.ONE * smoothstep(0.0, 0.35, come)
	if length <= 0.0:
		_light.rotation.z = before * 0.6
	_ring.visible = before > 0.0
	_ring.scale = Vector3.ONE * lerpf(0.7, 2.6, clampf(before / preview, 0.0, 1.0))
	_touch = maxf(0.0, _touch - delta * 2.0)
	_halo.set_shader_parameter("strength", 0.35 + 0.65 * _touch)
	if _beads:
		# The path draws itself.
		_beads.visible_instance_count = ceili(_points.size() * smoothstep(0.1, 0.9, come))


## Goes away: the light flares up, the beads disappear one by one.
func finish(good: bool) -> void:
	_ring.visible = false
	var tw := create_tween().set_parallel(true)
	if _beads:
		tw.tween_property(_beads, "visible_instance_count", 0, 0.35)
	if good:
		_halo.set_shader_parameter("strength", 1.0)
		tw.tween_property(_light, "scale", Vector3.ONE * 2.2, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		(_light.get_child(0) as Node3D).visible = false
	else:
		tw.tween_property(_light, "scale", Vector3.ONE * 0.01, 0.35)
	tw.tween_property(_halo, "shader_parameter/strength", 0.0, 0.35)
	tw.chain().tween_callback(queue_free)
