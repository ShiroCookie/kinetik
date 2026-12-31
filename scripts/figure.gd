class_name Figure
extends Node3D
## The player as a simple figure of light, seen from behind. In the warm-up and
## the cool-down it stands in front of the player together with the lights to
## follow. So everything is in view, also with the arms far out or overhead.
##
## Its parent is the board of calm.gd: places are metres in the room, seen from
## the spot where the player stands.

## The body stands behind the lights, so it never covers them.
const BACK := -0.7
const BODY := Color("8f7fd6")
## Which limb goes where: upper arms, forearms, shoulders, spine.
const LIMBS := 6

var _limbs: MultiMesh
var _head: MeshInstance3D
var _gloves := {}
var _shown := 0.0


func _ready() -> void:
	var stick := CapsuleMesh.new()
	stick.radius = 0.022
	stick.height = 1.0
	stick.radial_segments = 10
	stick.rings = 2
	_limbs = MultiMesh.new()
	_limbs.transform_format = MultiMesh.TRANSFORM_3D
	_limbs.use_colors = true
	_limbs.mesh = stick
	_limbs.instance_count = LIMBS
	for i in LIMBS:
		_limbs.set_instance_color(i, [Fx.LEFT, Fx.LEFT, Fx.RIGHT, Fx.RIGHT, BODY, BODY][i].darkened(0.25))
	var mat := Fx.flat_mat(Color.WHITE)
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _limbs
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-2, -1, -3), Vector3(4, 5, 5))
	add_child(mi)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.085
	ring.outer_radius = 0.105
	ring.rings = 28
	ring.ring_segments = 6
	_head = Fx.mesh(ring, Fx.flat_mat(BODY))
	_head.rotation_degrees.x = 90
	add_child(_head)
	for side: String in ["L", "R"]:
		var glove := Node3D.new()
		var model := Skins.model("glove_" + Skins.glove, Fx.LEFT if side == "L" else Fx.RIGHT)
		model.position = Vector3(0, 0.008, 0.035)
		model.scale.x = 1.0 if side == "L" else -1.0
		glove.add_child(model)
		add_child(glove)
		_gloves[side] = glove
	visible = false


## hands: {"L": Hand, "R": Hand}. stand: the spot where the player stands. depth:
## share of the depth of the fists that is shown, the same as for the lights.
func update(on: bool, stand: Vector3, head: Vector3, depth: float, hands: Dictionary, height: float, arm: float, delta: float) -> void:
	_shown = move_toward(_shown, 1.0 if on else 0.0, delta * 4.0)
	visible = _shown > 0.0
	if not visible:
		return
	# It grows out of its middle.
	var grow := smoothstep(0.0, 1.0, _shown)
	scale = Vector3.ONE * maxf(grow, 0.001)
	position = Vector3(0, height * 0.75, 0) * (1.0 - grow)
	var at := head - stand
	var neck := neck_of(at, height)
	_head.position = Vector3(at.x, at.y, BACK)
	var i := 0
	for side: String in ["L", "R"]:
		var s := -1.0 if side == "L" else 1.0
		var shoulder := neck + Vector3(s * Reach.SHOULDER.x * height, 0, 0)
		var fist: Vector3 = hands[side].global_position - stand
		var elbow := bend(shoulder, fist, arm, s)
		fist.z *= depth
		var glove: Node3D = _gloves[side]
		glove.position = fist
		glove.basis = hands[side].global_basis
		# Flat behind the lights, only the fists keep their real depth.
		shoulder.z = BACK
		elbow.z = lerpf(BACK, fist.z, 0.5)
		_limb(i, shoulder, elbow)
		_limb(i + 1, elbow, fist)
		i += 2
	neck.z = BACK
	var half := Vector3(Reach.SHOULDER.x * height, 0, 0)
	_limb(4, neck - half, neck + half)
	_limb(5, neck, Vector3(neck.x * 0.5, neck.y - 0.3 * height, BACK))


## The middle between the shoulders: below and a bit behind the eyes.
static func neck_of(eyes: Vector3, height: float) -> Vector3:
	return eyes + Vector3(0, -Reach.BELOW, Reach.BEHIND) * height


## Where the elbow is. Both halves of the arm are equally long, it hangs down
## and a bit outwards.
static func bend(shoulder: Vector3, fist: Vector3, arm: float, side: float) -> Vector3:
	var way := fist - shoulder
	var out := sqrt(maxf(0.0, arm * arm - way.length_squared())) / 2.0
	var hang := Vector3(side * 0.6, -1.0, 0.0)
	var dir := way.normalized()
	hang -= dir * hang.dot(dir)
	return shoulder + way / 2.0 + hang.normalized() * out


func _limb(i: int, from: Vector3, to: Vector3) -> void:
	var way := to - from
	var length := maxf(way.length(), 0.01)
	var y := way / length
	var x := y.cross(Vector3.BACK if absf(y.z) < 0.9 else Vector3.UP).normalized()
	_limbs.set_instance_transform(i, Transform3D(Basis(x, y * length, x.cross(y)), (from + to) / 2.0))
