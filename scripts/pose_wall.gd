class_name PoseWall
extends Node3D
## A wall with a cut-out figure: take the same pose when it arrives. The head
## and both fists (the controllers) are checked.

const DANGER := Color("ff3355")
## The pose counts if it fits at any moment from EARLY seconds before the wall
## arrives until LATE seconds after.
const EARLY := 0.3
const LATE := 0.12
const FIST_TOLERANCE := 0.26
const HEAD_TOLERANCE := 0.24
## All numbers below are metres for this body height and get scaled.
const BODY := 1.75
const EYES := BODY * 0.93
const SIZE := Vector2(3.4, 2.6)

## head: shift to the side and how far to go down. L, R: the fists, x to the
## right, y above the floor. level: from which intensity on it appears.
## Ids ending in _l also exist mirrored, ending in _r.
const POSES := {
	"t": {"level": 1, "head": Vector2(0, 0), "L": Vector2(-0.74, 1.40), "R": Vector2(0.74, 1.40)},
	"v": {"level": 1, "head": Vector2(0, 0), "L": Vector2(-0.40, 1.90), "R": Vector2(0.40, 1.90)},
	"kaktus": {"level": 1, "head": Vector2(0, 0), "L": Vector2(-0.48, 1.70), "R": Vector2(0.48, 1.70)},
	"zeiger_l": {"level": 1, "head": Vector2(0, 0), "L": Vector2(-0.38, 1.92), "R": Vector2(0.32, 1.02)},
	"diagonale_l": {"level": 1, "head": Vector2(0, 0), "L": Vector2(-0.54, 1.80), "R": Vector2(0.58, 1.00)},
	"bogen_l": {"level": 2, "head": Vector2(0, 0), "L": Vector2(-0.74, 1.42), "R": Vector2(0.20, 1.42)},
	"seite_l": {"level": 2, "head": Vector2(-0.34, 0.10), "L": Vector2(-0.98, 1.28), "R": Vector2(0.24, 1.28)},
	"hocke_t": {"level": 2, "head": Vector2(0, 0.36), "L": Vector2(-0.72, 1.06), "R": Vector2(0.72, 1.06)},
	"hocke_v": {"level": 2, "head": Vector2(0, 0.34), "L": Vector2(-0.40, 1.58), "R": Vector2(0.40, 1.58)},
	"hocke_zeiger_l": {"level": 3, "head": Vector2(0, 0.34), "L": Vector2(-0.38, 1.58), "R": Vector2(0.58, 0.80)},
	"hocke_seite_l": {"level": 3, "head": Vector2(-0.30, 0.30), "L": Vector2(-0.92, 1.10), "R": Vector2(0.10, 1.62)},
}

static var _shader: Shader = preload("res://shaders/pose.gdshader")

var hit_time := 0.0
var resolved := false
## The pose fitted at some moment in the time window.
var matched := false
var _pose := {}
var _scale := 1.0
var _wall: MeshInstance3D
var _rings := {}


## All ids up to a level, mirrored ones included.
static func ids(level: int, squats := true) -> Array[String]:
	var out: Array[String] = []
	for id: String in POSES:
		if POSES[id]["level"] <= level and (squats or POSES[id]["head"].y < 0.2):
			out.append(id)
			if id.ends_with("_l"):
				out.append(id.trim_suffix("_l") + "_r")
	return out


static func pose(id: String) -> Dictionary:
	if POSES.has(id):
		return POSES[id]
	var p: Dictionary = POSES[id.trim_suffix("_r") + "_l"]
	var flip := Vector2(-1, 1)
	return {"head": p["head"] * flip, "L": p["R"] * flip, "R": p["L"] * flip}


func setup(id: String, p_time: float, body_height: float) -> void:
	_pose = pose(id)
	hit_time = p_time
	_scale = body_height / BODY


func _ready() -> void:
	_wall = make_wall(_pose, _scale)
	add_child(_wall)
	for sx: float in [-1.0, 1.0]:
		var x := sx * (SIZE.x / 2.0 + 0.02)
		add_child(Skins.box(Vector3(0.05, SIZE.y * _scale, 0.08), "glow", Vector3(x, SIZE.y * _scale / 2.0, 0), DANGER))
	# Rings in the colours of the hands show where the fists belong.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.1
	ring.outer_radius = 0.125
	ring.rings = 28
	ring.ring_segments = 6
	for side: String in ["L", "R"]:
		var at: Vector2 = _pose[side] * _scale
		var mi := Fx.mesh(ring, Skins.finish("glow", Fx.LEFT if side == "L" else Fx.RIGHT), Vector3(at.x, at.y, 0.05))
		mi.rotation_degrees.x = 90
		add_child(mi)
		_rings[side] = mi


## The wall with the figure cut out (also used by obstacles in this style).
static func make_wall(p: Dictionary, body_scale: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(SIZE.x, SIZE.y * body_scale)
	quad.center_offset.y = quad.size.y / 2.0
	var m := ShaderMaterial.new()
	m.shader = _shader
	var points := joints(p)
	m.set_shader_parameter("joints", points)
	var box := Rect2(points[0], Vector2.ZERO)
	for at in points:
		box = box.expand(at)
	box = box.grow(0.48)
	var mid := box.get_center()
	m.set_shader_parameter("bounds", Vector4(mid.x, mid.y, box.size.x / 2.0, box.size.y / 2.0))
	m.set_shader_parameter("body_scale", body_scale)
	m.set_shader_parameter("half_size", quad.size / 2.0)
	m.set_shader_parameter("color", DANGER)
	m.set_shader_parameter("fade", 1.0)  # dissolve() animates it
	return Fx.mesh(quad, m)


## The figure's joints, in the order the shader expects. Elbows and knees follow
## from the length of arms and legs.
static func joints(p: Dictionary) -> PackedVector2Array:
	var shift: float = p["head"].x
	var drop: float = p["head"].y
	var head := Vector2(shift, EYES - drop)
	var chest := Vector2(shift * 0.9, head.y - 0.26)
	var hip := Vector2(shift * 0.65, 0.93 - drop * 1.05)
	var out := PackedVector2Array([head, chest, hip])
	for sx: float in [-1.0, 1.0]:
		var fist: Vector2 = p["L" if sx < 0.0 else "R"]
		var foot := Vector2(shift * 0.5 + sx * (0.18 + drop * 0.45 + absf(shift) * 0.3), 0.05)
		out.append_array([_bend(chest + Vector2(sx * 0.17, 0), fist, 0.30, sx), fist, _bend(hip + Vector2(sx * 0.08, 0), foot, 0.44, sx), foot])
	return out


## The joint between two equally long bones, bent to the outside.
static func _bend(a: Vector2, b: Vector2, bone: float, sx: float) -> Vector2:
	var half := (b - a) / 2.0
	var side := half.orthogonal().normalized()
	if side.x * sx < 0.0:
		side = -side
	return a + half + side * sqrt(maxf(0.0, bone * bone - half.length_squared()))


## What does not fit yet, as a hint for the player. "" = everything fits.
func problem(head: Vector3, hands: Dictionary) -> String:
	var want := _eyes()
	if head.y > want.y + 0.13:
		return "TIEFER!"
	if absf(head.x - want.x) > HEAD_TOLERANCE:
		return "WEITER NACH LINKS!" if head.x > want.x else "WEITER NACH RECHTS!"
	for side: String in hands:
		if not fist_fits(side, head, hands[side].global_position):
			return "LINKE HAND!" if side == "L" else "RECHTE HAND!"
	return ""


## Fists are compared relative to the head, so it does not matter if the player
## stands a bit off the middle.
func fist_fits(side: String, head: Vector3, fist: Vector3) -> bool:
	var want: Vector2 = _pose[side] * _scale - _eyes()
	return Vector2(fist.x - head.x, fist.y - head.y).distance_to(want) < FIST_TOLERANCE


func _eyes() -> Vector2:
	return Vector2(_pose["head"].x, EYES - _pose["head"].y) * _scale


## Lights up the ring of each fist that is in the right place.
func show_fit(head: Vector3, hands: Dictionary) -> void:
	for side: String in _rings:
		var fits := fist_fits(side, head, hands[side].global_position)
		var team := Fx.LEFT if side == "L" else Fx.RIGHT
		_rings[side].material_override = Skins.finish("glow", Fx.GOOD if fits else team)
		_rings[side].scale = Vector3.ONE * (1.25 if fits else 1.0)


## Passed: the wall turns green and dissolves.
func dissolve() -> void:
	for r: Node3D in _rings.values():
		r.visible = false
	var m := _wall.material_override as ShaderMaterial
	m.set_shader_parameter("color", Fx.GOOD)
	create_tween().tween_property(m, "shader_parameter/fade", 0.0, 0.25)


## Where the autopilot puts head and fists.
func safe_head(z: float) -> Vector3:
	var e := _eyes()
	return Vector3(e.x, e.y, z)


func safe_fist(side: String, z: float) -> Vector3:
	var f: Vector2 = _pose[side] * _scale
	return Vector3(f.x, f.y, z)
