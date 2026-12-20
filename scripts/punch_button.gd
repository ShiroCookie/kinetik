class_name PunchButton
extends Node3D
## A menu button you punch. Emits `pressed` once per punch.

signal pressed

var text := ""
var color := Fx.LEFT
var _cooldown := 0.0
var _ring: MeshInstance3D


func setup(p_text: String, p_color: Color) -> void:
	text = p_text
	color = p_color


func _ready() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.12
	torus.outer_radius = 0.16
	_ring = Fx.mesh(torus, Fx.glow_mat(color, 1.8))
	_ring.rotation_degrees = Vector3(90, 0, 0)
	add_child(_ring)
	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.125
	disc_mesh.bottom_radius = 0.125
	disc_mesh.height = 0.01
	var disc := Fx.mesh(disc_mesh, Fx.flat_mat(color.darkened(0.65), 0.7))
	disc.rotation_degrees = Vector3(90, 0, 0)
	add_child(disc)
	var l := Fx.label(text, 44, Fx.TEXT, 0.0016)
	l.position = Vector3(0, -0.26, 0)
	add_child(l)


func check(hands: Array, desktop: bool) -> void:
	_cooldown = maxf(0.0, _cooldown - get_process_delta_time())
	_ring.rotation_degrees.y += 40.0 * get_process_delta_time()
	if _cooldown > 0.0 or not is_visible_in_tree():
		return
	for h in hands:
		var hand := h as Hand
		var close := hand.global_position.distance_to(global_position) < 0.2
		if close and (desktop or hand.speed() > 0.8):
			hand.rumble(0.6, 0.08)
			press()
			return


## Triggers the button (also used by pointer and gaze selection).
func press() -> void:
	if _cooldown > 0.0:
		return
	_cooldown = 0.8
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 1.25, 0.06)
	tw.tween_property(self, "scale", Vector3.ONE, 0.12)
	pressed.emit()


## Gaze progress 0..1: the ring grows while it is looked at.
func set_focus(amount: float) -> void:
	_ring.scale = Vector3.ONE * (1.0 + 0.35 * amount)
