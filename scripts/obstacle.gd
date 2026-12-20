class_name Obstacle
extends Node3D
## Something to dodge: a bar to squat under, or a wall covering one side.

var type := "bar"
var side := "L"
var hit_time := 0.0
var resolved := false
## Bar: height of its lower edge. Set by the game from the player's height.
var bar_bottom := 1.3


func setup(p_type: String, p_side: String, p_time: float, p_bar_bottom: float) -> void:
	type = p_type
	side = p_side
	hit_time = p_time
	bar_bottom = p_bar_bottom


func _ready() -> void:
	var mat := Fx.glow_mat(Fx.WARN, 1.2, 0.35)
	var edge := Fx.glow_mat(Fx.WARN, 2.5)
	if type == "bar":
		var beam := BoxMesh.new()
		beam.size = Vector3(3.0, 0.16, 0.25)
		add_child(Fx.mesh(beam, mat, Vector3(0, bar_bottom + 0.08, 0)))
		var line := BoxMesh.new()
		line.size = Vector3(3.0, 0.015, 0.26)
		add_child(Fx.mesh(line, edge, Vector3(0, bar_bottom, 0)))
		for x in [-1.5, 1.5]:
			var post := BoxMesh.new()
			post.size = Vector3(0.06, bar_bottom + 0.16, 0.06)
			add_child(Fx.mesh(post, edge, Vector3(x, (bar_bottom + 0.16) / 2.0, 0)))
		var l := Fx.label("DUCKEN", 140, Fx.WARN, 0.003)
		l.position = Vector3(0, bar_bottom + 0.42, 0)
		add_child(l)
	else:
		# The wall covers the given side; the player has to move to the other one.
		var sign := -1.0 if side == "L" else 1.0
		var wall := BoxMesh.new()
		wall.size = Vector3(1.6, 2.6, 0.12)
		add_child(Fx.mesh(wall, mat, Vector3(sign * 0.8, 1.3, 0)))
		var rim := BoxMesh.new()
		rim.size = Vector3(0.03, 2.6, 0.13)
		add_child(Fx.mesh(rim, edge, Vector3(0, 1.3, 0)))
		var l := Fx.label("NACH RECHTS" if side == "L" else "NACH LINKS", 80, Fx.WARN)
		l.position = Vector3(sign * 0.8, 1.6, 0.07)
		add_child(l)


## True if a head at this position (relative to the obstacle plane) would collide.
func collides(head: Vector3) -> bool:
	const HEAD_RADIUS := 0.1
	if type == "bar":
		return head.y + HEAD_RADIUS > bar_bottom
	if side == "L":
		return head.x - HEAD_RADIUS < 0.0
	return head.x + HEAD_RADIUS > 0.0
