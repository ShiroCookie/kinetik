class_name Hand
extends Node3D
## One glove. -Z is the punch direction. In VR it sits under an XRController3D; on desktop main.gd
## moves it. Fast punches leave a short light trail.

const TRAIL_POINTS := 10
## Degrees the handle tips forward in most fists.
const USUAL_LEAN := 15.0
const TRAIL_MIN_SPEED := 1.5

var side := "L"
var color := Fx.LEFT
var controller: XRController3D
## Velocity in m/s, world space, measured over the last few frames.
var velocity := Vector3.ZERO
## Where the fist was one frame ago.
var last_position := Vector3.ZERO
## Set in tests: they call track() themselves after moving the hand.
var manual := false

## Length of the measurement: long enough to ignore tracking noise, short
## enough to follow the curve of a hook.
const VELOCITY_SECONDS := 0.03
const HISTORY_SECONDS := 0.1
const GLITCH_STEP := 0.4
## Recent positions, newest first: [position, age in seconds].
var _history: Array = []
var _peak := 0.0
## Seconds since this fist hit something.
var since_hit := 9.0
var _glove: MeshInstance3D
var _charge := -1.0
var _trail_mesh := ImmediateMesh.new()
var _trail: Array[Vector3] = []
var _trail_alpha := 0.0


func setup(p_side: String, p_controller: XRController3D) -> void:
	side = p_side
	color = Fx.LEFT if side == "L" else Fx.RIGHT
	controller = p_controller


func _ready() -> void:
	set_look(Skins.glove)
	var trail := Fx.mesh(_trail_mesh, Fx.trail_mat())
	trail.top_level = true
	trail.custom_aabb = AABB(Vector3(-4, -1, -4), Vector3(8, 5, 8))
	add_child(trail)


## Puts on another glove, see Skins.GLOVES.
func set_look(id: String) -> void:
	if _glove:
		_glove.queue_free()
	_glove = Skins.model("glove_" + id, color, "glove")
	# The hand's origin is just behind the knuckles.
	_glove.position = Vector3(0, 0.008, 0.035)
	if side == "R":
		_glove.scale.x = -1.0
	add_child(_glove)
	_charge = -1.0


## Places the hand on the controller. The OpenXR grip pose sits in the palm: its
## -Z axis runs along the handle towards the thumb, its -Y axis towards the
## knuckles. lean: degrees the handle tips forward in a relaxed fist.
## pose: the pose the controller gives. Only "grip" is as above, the others point
## where the controller points. fit: measured by fit_from(), [] = never.
func fit_to(pose: String, lean: float, fit: Array) -> void:
	var s := 1.0 if side == "L" else -1.0
	if fit.size() == 4:
		basis = Basis(Quaternion(fit[0], fit[1], fit[2], fit[3]).normalized()) * Basis(Vector3.UP, -deg_to_rad(lean - USUAL_LEAN) * s)
	elif pose == "grip":
		# The axes of the grip pose, seen from the glove.
		basis = (Basis(Vector3.UP, deg_to_rad(lean) * s) * Basis(Vector3(0, -s, 0), Vector3(0, 0, 1), Vector3(-s, 0, 0))).inverse()
	else:
		basis = Basis(Vector3.UP, -deg_to_rad(lean - USUAL_LEAN) * s)
	position = basis * Vector3(0, 0.01, -0.03)


## How the glove sits on the controller if the player holds the arm straight out
## with the back of the hand up. Works with every controller.
static func fit_from(controller: Basis, shoulder: Vector3, fist: Vector3) -> Array:
	var glove := Basis.looking_at(fist - shoulder, Vector3.UP)
	var q := (controller.orthonormalized().inverse() * glove).get_rotation_quaternion()
	return [q.x, q.y, q.z, q.w]


## 0..1: the glove glows more the higher the combo multiplier is.
func set_charge(c: float) -> void:
	if is_equal_approx(c, _charge):
		return
	_charge = c
	for i in _glove.get_surface_override_material_count():
		(_glove.get_surface_override_material(i) as ShaderMaterial).set_shader_parameter("charge", c)


func _process(delta: float) -> void:
	if not manual:
		track(delta)


## Takes the current position as the next sample of the motion.
func track(delta: float) -> void:
	if delta <= 0.0:
		return
	since_hit += delta
	var p := global_position
	last_position = p if _history.is_empty() else _history[0][0]
	if p.distance_to(last_position) > GLITCH_STEP:
		_history.clear()
		last_position = p
	for h in _history:
		h[1] += delta
	_history.push_front([p, 0.0])
	while _history.size() > 2 and _history[-1][1] > HISTORY_SECONDS:
		_history.pop_back()
	velocity = _velocity_at(0)
	# Fists slow down right before the hit, so force is the peak just before it.
	_peak = 0.0
	for i in _history.size() - 1:
		_peak = maxf(_peak, _velocity_at(i).length())
	_update_trail(p, delta)


## The motions of the last moments that had real force. A fist that has just
## arrived and stopped, or is already on its way back, still made a punch.
func motions() -> Array[Vector3]:
	var out: Array[Vector3] = [velocity]
	for i in range(1, _history.size() - 1):
		if _history[i][1] > 0.06:
			break
		var v := _velocity_at(i)
		if v.length() > 1.5 and (velocity.length() < 1.5 or velocity.normalized().dot(v.normalized()) < -0.6):
			out.append(v)
	return out


## Mean velocity over VELOCITY_SECONDS, ending at sample i.
func _velocity_at(i: int) -> Vector3:
	for j in range(i + 1, _history.size()):
		var dt: float = _history[j][1] - _history[i][1]
		if dt >= VELOCITY_SECONDS - 0.001:
			return (_history[i][0] - _history[j][0]) / dt
	if i == 0 and _history.size() > 1:
		return (_history[0][0] - _history[-1][0]) / maxf(_history[-1][1], 0.001)
	return Vector3.ZERO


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


## Peak speed of the last tenth of a second in m/s.
func speed() -> float:
	return _peak


func rumble(strength: float, duration: float) -> void:
	if controller:
		controller.trigger_haptic_pulse("haptic", 0.0, strength, duration, 0.0)
