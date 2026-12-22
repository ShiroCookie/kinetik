class_name Pointer
extends Node3D
## A beam from a controller to the menu. The trigger presses what it touches.

const LENGTH := 3.2

var hovered: PunchButton
var _beam: MeshInstance3D
var _dot: MeshInstance3D
var _mat: StandardMaterial3D


func _init(color: Color) -> void:
	_mat = Fx.flat_mat(color, 0.35)
	var box := BoxMesh.new()
	box.size = Vector3(0.007, 0.007, 1.0)
	_beam = Fx.mesh(box, _mat)
	add_child(_beam)
	var ball := SphereMesh.new()
	ball.radius = 0.02
	ball.height = 0.04
	ball.radial_segments = 12
	ball.rings = 6
	_dot = Fx.mesh(ball, Fx.flat_mat(color.lightened(0.5)))
	add_child(_dot)
	top_level = true
	visible = false


## Points along a ray and highlights the button it meets first.
func aim(from: Vector3, dir: Vector3, buttons: Array[PunchButton]) -> void:
	visible = true
	var hit := pick(from, dir, buttons)
	_hover(hit)
	var length := hit.ray_distance(from, dir) if hit else LENGTH
	look_at_from_position(from, from + dir, Vector3.UP if absf(dir.y) < 0.98 else Vector3.BACK)
	# Starts a little in front of the glove.
	_beam.position.z = -(length + 0.12) / 2.0
	_beam.scale.z = maxf(length - 0.12, 0.01)
	_dot.position.z = -length
	_dot.visible = hit != null
	_mat.albedo_color.a = 0.8 if hit else 0.25


func hide_beam() -> void:
	visible = false
	_hover(null)


func _hover(b: PunchButton) -> void:
	if b == hovered:
		return
	if is_instance_valid(hovered):
		hovered.set_hover(false)
	hovered = b
	if b:
		b.set_hover(true)


## The nearest visible button on a ray, or null.
static func pick(from: Vector3, dir: Vector3, buttons: Array[PunchButton]) -> PunchButton:
	var best: PunchButton = null
	var best_t := INF
	for b in buttons:
		if b.is_visible_in_tree():
			var t := b.ray_distance(from, dir)
			if t < best_t:
				best = b
				best_t = t
	return best
