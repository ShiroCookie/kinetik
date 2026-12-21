class_name Hand
extends Node3D
## One boxing glove. In VR it sits under an XRController3D; on desktop main.gd
## moves it. Fast punches leave a short light trail.

const TRAIL_POINTS := 10
const TRAIL_MIN_SPEED := 1.5

var side := "L"
var color := Fx.LEFT
var controller: XRController3D
## Smoothed velocity in m/s, world space.
var velocity := Vector3.ZERO
## Set by the autotest to fake a punch without real motion.
var forced_velocity := Vector3.ZERO

var _last_pos := Vector3.ZERO
var _has_last := false
var _mat: ShaderMaterial
var _trail_mesh := ImmediateMesh.new()
var _trail: Array[Vector3] = []
var _trail_alpha := 0.0


func setup(p_side: String, p_controller: XRController3D) -> void:
	side = p_side
	color = Fx.LEFT if side == "L" else Fx.RIGHT
	controller = p_controller


func _ready() -> void:
	_mat = Fx.glove_mat(color)
	var inner := 1.0 if side == "L" else -1.0  # thumbs point inwards
	# Fist, padded knuckles, thumb, cuff.
	_part(_ball(0.055), Vector3(0, 0, 0.0), Vector3(1.0, 0.86, 1.1))
	var knuckles := CapsuleMesh.new()
	knuckles.radius = 0.036
	knuckles.height = 0.112
	knuckles.radial_segments = 20
	knuckles.rings = 6
	_part(knuckles, Vector3(0, 0.012, -0.036), Vector3.ONE, Vector3(0, 0, 90))
	var thumb := CapsuleMesh.new()
	thumb.radius = 0.02
	thumb.height = 0.075
	thumb.radial_segments = 14
	thumb.rings = 5
	_part(thumb, Vector3(inner * 0.05, 0.012, -0.004), Vector3.ONE, Vector3(80, inner * 14.0, 0))
	var cuff := CylinderMesh.new()
	cuff.top_radius = 0.036
	cuff.bottom_radius = 0.046
	cuff.height = 0.07
	cuff.radial_segments = 24
	var dark := Fx.glove_mat(color.darkened(0.72))
	add_child(_rotated(Fx.mesh(cuff, dark, Vector3(0, 0, 0.082)), Vector3(90, 0, 0)))
	for z: float in [0.05, 0.116]:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.036 if z < 0.1 else 0.043
		ring.outer_radius = ring.inner_radius + 0.007
		ring.rings = 28
		ring.ring_segments = 8
		add_child(_rotated(Fx.mesh(ring, Fx.glow_mat(color, 2.2), Vector3(0, 0, z)), Vector3(90, 0, 0)))

	var trail := Fx.mesh(_trail_mesh, Fx.trail_mat())
	trail.top_level = true
	trail.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 5, 8))
	add_child(trail)


func _ball(r: float) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = 28
	m.rings = 14
	return m


func _part(m: Mesh, pos: Vector3, scl: Vector3, rot := Vector3.ZERO) -> void:
	var mi := _rotated(Fx.mesh(m, _mat, pos), rot)
	mi.scale = scl
	add_child(mi)


func _rotated(mi: MeshInstance3D, rot: Vector3) -> MeshInstance3D:
	mi.rotation_degrees = rot
	return mi


## 0..1: the glove glows more the higher the combo multiplier is.
func set_charge(c: float) -> void:
	_mat.set_shader_parameter("charge", c)


func _process(delta: float) -> void:
	if delta <= 0.0:
		return
	var p := global_position
	if _has_last:
		var v := (p - _last_pos) / delta
		velocity = velocity.lerp(v, 0.6)
	_last_pos = p
	_has_last = true
	if forced_velocity != Vector3.ZERO:
		velocity = forced_velocity
	_update_trail(p, delta)


func _update_trail(p: Vector3, delta: float) -> void:
	# A jump is a tracking glitch, not a punch.
	if not _trail.is_empty() and p.distance_to(_trail[0]) > 0.4:
		_trail.clear()
	_trail.push_front(p)
	if _trail.size() > TRAIL_POINTS:
		_trail.pop_back()
	var want := clampf((velocity.length() - TRAIL_MIN_SPEED) / 2.5, 0.0, 1.0)
	_trail_alpha = maxf(want, _trail_alpha - delta * 6.0)
	_trail_mesh.clear_surfaces()
	var cam := get_viewport().get_camera_3d()
	if _trail_alpha <= 0.01 or _trail.size() < 3 or cam == null:
		return
	_trail_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in _trail.size():
		var a := _trail[maxi(i - 1, 0)]
		var b := _trail[mini(i + 1, _trail.size() - 1)]
		var wide := (a - b).cross(cam.global_position - _trail[i]).normalized()
		var f := 1.0 - float(i) / (_trail.size() - 1)
		_trail_mesh.surface_set_color(color * (f * f * _trail_alpha * 0.5))
		_trail_mesh.surface_add_vertex(_trail[i] + wide * 0.045 * f)
		_trail_mesh.surface_set_color(color * (f * f * _trail_alpha * 0.5))
		_trail_mesh.surface_add_vertex(_trail[i] - wide * 0.045 * f)
	_trail_mesh.surface_end()


func speed() -> float:
	return velocity.length()


func rumble(strength: float, duration: float) -> void:
	if controller:
		controller.trigger_haptic_pulse("haptic", 0.0, strength, duration, 0.0)
