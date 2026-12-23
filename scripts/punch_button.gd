class_name PunchButton
extends Node3D
## A menu button you punch. Emits `pressed` once per punch.

signal pressed

var text := ""
var color := Fx.LEFT
## Seconds until it can be pressed again, so that one punch counts once.
var pause_after := 0.8
var _cooldown := 0.0
var _ring: MeshInstance3D
var _label: Label3D
var _symbol_label: Label3D
## Short text shown inside the orb, e.g. the minutes.
var symbol := ""


func setup(p_text: String, p_color: Color) -> void:
	text = p_text
	color = p_color


func _ready() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.128
	torus.outer_radius = 0.146
	torus.rings = 48
	torus.ring_segments = 10
	_ring = Fx.mesh(torus, Fx.glow_mat(color, 1.8))
	_ring.rotation_degrees = Vector3(90, 0, 0)
	add_child(_ring)
	# An orb in the ring, like the targets: the menu teaches the game's language.
	var orb := SphereMesh.new()
	orb.radius = 0.095
	orb.height = 0.19
	orb.radial_segments = 28
	orb.rings = 14
	add_child(Fx.mesh(orb, Fx.orb_mat(color, 0.22, 1.6)))
	add_child(Fx.halo(color, 0.5, 0.35))
	_symbol_label = Fx.label(symbol, 72, Color.WHITE, 0.0013)
	_symbol_label.position = Vector3(0, 0, 0.1)
	add_child(_symbol_label)
	_label = Fx.label(text, 44, Fx.TEXT, 0.0016)
	_label.position = Vector3(0, -0.26, 0)
	add_child(_label)


## Grows into view and ignores hands for a moment, so the punch that opened
## this page does not press the next button as well.
func appear(delay: float) -> void:
	_cooldown = 0.7
	scale = Vector3.ONE * 0.01
	var tw := create_tween()
	tw.tween_interval(delay)
	tw.tween_property(self, "scale", Vector3.ONE, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)


func set_text(t: String) -> void:
	text = t
	if _label:
		_label.text = t


func set_symbol(t: String) -> void:
	symbol = t
	if _symbol_label:
		_symbol_label.text = t


func tick(delta: float) -> void:
	_cooldown = maxf(0.0, _cooldown - delta)


## Punched by a hand?
func check(hands: Array) -> void:
	if _cooldown > 0.0 or not is_visible_in_tree():
		return
	for h in hands:
		var hand := h as Hand
		var close := hand.global_position.distance_to(global_position) < 0.2
		if close and hand.speed() > 0.8:
			hand.rumble(0.6, 0.08)
			press()
			return


## Distance along a ray (length of dir = 1) to this button, INF if it misses.
func ray_distance(from: Vector3, dir: Vector3) -> float:
	var to := global_position - from
	var t := to.dot(dir)
	return t if t > 0.0 and (to - dir * t).length() < 0.16 else INF


## The pointer is on this button.
func set_hover(on: bool) -> void:
	_ring.scale = Vector3.ONE * (1.15 if on else 1.0)


## Triggers the button (also used by pointer and gaze selection).
func press() -> void:
	if _cooldown > 0.0:
		return
	_cooldown = pause_after
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 1.25, 0.06)
	tw.tween_property(self, "scale", Vector3.ONE, 0.12)
	pressed.emit()


## Gaze progress 0..1: the ring grows while it is looked at.
func set_focus(amount: float) -> void:
	_ring.scale = Vector3.ONE * (1.0 + 0.35 * amount)
