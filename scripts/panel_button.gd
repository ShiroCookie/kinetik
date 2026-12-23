class_name PanelButton
extends PunchButton
## A flat button on a board, out of arm's reach: chosen by pointing at it with a
## controller, the mouse or, without controllers, by looking at it.

var size := Vector2(0.5, 0.14)
## Marks the current choice of a group.
var selected := false:
	set(v):
		selected = v
		_refresh()
var _hovered := false
var _mat: ShaderMaterial


func _ready() -> void:
	pause_after = 0.15
	var glass := Fx.panel(size, color)
	_mat = (glass.get_child(0) as MeshInstance3D).material_override
	_mat.render_priority = -9  # above the board, below the text
	_mat.set_shader_parameter("radius", minf(0.05, size.y * 0.4))
	add_child(glass)
	_label = Fx.label(text, 52, Fx.TEXT, 0.0016)
	_label.outline_size = 0  # on a dark panel, saves drawing it twice
	_label.position.z = 0.012
	add_child(_label)
	_refresh()


func _refresh() -> void:
	if _mat:
		_mat.set_shader_parameter("fill", (0.55 if selected else 0.0) + (0.25 if _hovered else 0.0))


func set_hover(on: bool) -> void:
	_hovered = on
	_refresh()


func set_focus(amount: float) -> void:
	scale = Vector3.ONE * (1.0 + 0.12 * amount)


func check(_hands: Array) -> void:
	pass


func ray_distance(from: Vector3, dir: Vector3) -> float:
	var inv := global_transform.affine_inverse()
	var o := inv * from
	var d := inv.basis * dir
	if o.z <= 0.0 or d.z >= -0.001:
		return INF
	var t := -o.z / d.z
	var p := o + d * t
	if absf(p.x) > size.x / 2.0 + 0.015 or absf(p.y) > size.y / 2.0 + 0.015:
		return INF
	return t
