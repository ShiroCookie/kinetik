class_name Hand
extends Node3D
## One glove. In VR it sits under an XRController3D; on desktop main.gd moves it.

var side := "L"
var color := Fx.LEFT
var controller: XRController3D
## Smoothed velocity in m/s, world space.
var velocity := Vector3.ZERO
## Set by the autotest to fake a punch without real motion.
var forced_velocity := Vector3.ZERO

var _last_pos := Vector3.ZERO
var _has_last := false


func setup(p_side: String, p_controller: XRController3D) -> void:
	side = p_side
	color = Fx.LEFT if side == "L" else Fx.RIGHT
	controller = p_controller


func _ready() -> void:
	var glove := SphereMesh.new()
	glove.radius = 0.055
	glove.height = 0.11
	var body := Fx.mesh(glove, Fx.glow_mat(color, 0.6))
	body.scale = Vector3(1.0, 0.9, 1.35)
	add_child(body)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.05
	ring.outer_radius = 0.062
	var cuff := Fx.mesh(ring, Fx.glow_mat(color, 2.5), Vector3(0, 0, 0.06))
	cuff.rotation_degrees = Vector3(90, 0, 0)
	add_child(cuff)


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


func speed() -> float:
	return velocity.length()


func rumble(strength: float, duration: float) -> void:
	if controller:
		controller.trigger_haptic_pulse("haptic", 0.0, strength, duration, 0.0)
