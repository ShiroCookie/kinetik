class_name Hud
extends Node3D
## Two glass panels left and right of the lane. The middle stays free, so
## nothing covers targets and obstacles.

const SIZE := Vector2(1.15, 0.8)

var _score: Label3D
var _combo: Label3D
var _time: Label3D
var _info: Label3D
var _bar: MeshInstance3D


func setup(title: String, h: float) -> void:
	var left := _panel(-1.0, h, Fx.LEFT)
	_text(left, "PUNKTE", 40, Fx.MUTED, Vector3(0, 0.29, 0))
	_score = _text(left, "0", 130, Fx.TEXT, Vector3(0, 0.12, 0))
	_combo = _text(left, "", 64, Fx.LEFT, Vector3(0, -0.2, 0))
	var right := _panel(1.0, h, Fx.RIGHT)
	_text(right, title, 40, Fx.MUTED, Vector3(0, 0.29, 0))
	_time = _text(right, "", 100, Fx.TEXT, Vector3(0, 0.12, 0))
	_info = _text(right, "", 48, Fx.MUTED, Vector3(0, -0.24, 0))
	var back := QuadMesh.new()
	back.size = Vector2(0.95, 0.025)
	right.add_child(Fx.mesh(back, Fx.flat_mat(Color("2a2440")), Vector3(0, -0.07, 0.01)))
	var front := QuadMesh.new()
	front.size = back.size
	_bar = Fx.mesh(front, Fx.flat_mat(Fx.RIGHT), Vector3(0, -0.07, 0.015))
	right.add_child(_bar)


func _panel(side: float, h: float, color: Color) -> Node3D:
	var n := Fx.panel(SIZE, color)
	n.position = Vector3(side * 2.35, h * 0.98, -3.1)
	n.rotation_degrees.y = -side * 32.0
	add_child(n)
	return n


func _text(parent: Node3D, text: String, size: int, color: Color, pos: Vector3) -> Label3D:
	var l := Fx.label(text, size, color, 0.0016)
	l.outline_size = 0  # on a dark panel, saves drawing it twice
	l.position = pos + Vector3(0, 0, 0.02)
	parent.add_child(l)
	return l


func refresh(score: int, mult: int, combo: int, time: String, progress: float, info: String) -> void:
	_score.text = str(score)
	_combo.text = "×%d  ·  Combo %d" % [mult, combo]
	_combo.modulate = [Fx.MUTED, Fx.LEFT, Fx.GOOD, Fx.WARN][mult - 1]
	_time.text = time
	_info.text = info
	var p := clampf(progress, 0.001, 1.0)
	_bar.scale.x = p
	_bar.position.x = -0.475 * (1.0 - p)
