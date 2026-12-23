class_name PanelSlider
extends PanelButton
## A slider on a board: point at it, hold the trigger and drag.

signal changed(value: float)
## Let go after dragging.
signal dropped

var low := 0.0
var high := 1.0
var step := 0.01
var value := 0.0:
	set(v):
		value = clampf(snappedf(v, step), low, high)
		_place_knob()
var _fill: MeshInstance3D
var _knob: MeshInstance3D


func _ready() -> void:
	super()
	add_child(_bar(Vector2(_track(), 0.05), Color("2a2440"), 0.004))
	_fill = _bar(Vector2(_track(), 0.05), color, 0.008)
	add_child(_fill)
	_knob = _bar(Vector2(0.05, size.y * 0.75), Fx.TEXT, 0.012)
	add_child(_knob)
	_place_knob()


static func _bar(s: Vector2, c: Color, z: float) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = s
	return Fx.mesh(quad, Fx.flat_mat(c), Vector3(0, 0, z))


func _track() -> float:
	return size.x - 0.1


func _place_knob() -> void:
	if _knob == null:
		return
	var part := clampf((value - low) / (high - low), 0.001, 1.0)
	_knob.position.x = (part - 0.5) * _track()
	_fill.scale.x = part
	_fill.position.x = (part - 1.0) * _track() / 2.0


## Moves the knob to where the ray points, also beyond the ends.
func drag(from: Vector3, dir: Vector3) -> void:
	var inv := global_transform.affine_inverse()
	var o := inv * from
	var d := inv.basis * dir
	if d.z >= -0.001:
		return
	var before := value
	value = low + ((o.x - d.x * o.z / d.z) / _track() + 0.5) * (high - low)
	if value != before:
		changed.emit(value)


## A press without a position (looking at it) changes nothing.
func press() -> void:
	pass
