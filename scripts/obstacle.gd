class_name Obstacle
extends Node3D
## Something to dodge:
##  bar   – horizontal barrier, squat under it
##  slant – tilted barrier, low on `side`: squat and move to the high side
##  wall  – covers `side`, move to the other side

const SLANT_DEGREES := 25.0
const HEAD_RADIUS := 0.1

var type := "bar"
var side := "L"
var hit_time := 0.0
var resolved := false
## Height of the barrier's lower edge in the middle (x = 0).
var bar_bottom := 1.3


func setup(p_type: String, p_side: String, p_time: float, p_bar_bottom: float) -> void:
	type = p_type
	side = p_side
	hit_time = p_time
	bar_bottom = p_bar_bottom
	if type == "slant":
		# A bit higher in the middle so the high side is passable with a small squat.
		bar_bottom = p_bar_bottom + 0.12


## Slope of the lower edge: y rises towards the high side.
func slope() -> float:
	if type != "slant":
		return 0.0
	var t := tan(deg_to_rad(SLANT_DEGREES))
	return t if side == "L" else -t


## Height of the lower edge at x.
func bottom_at(x: float) -> float:
	return bar_bottom + slope() * x


func _ready() -> void:
	var edge := Fx.glow_mat(Fx.WARN, 3.0)
	if type == "bar" or type == "slant":
		var pivot := Node3D.new()
		pivot.position = Vector3(0, bar_bottom, 0)
		pivot.rotation.z = atan(slope())
		add_child(pivot)
		var size := Vector3(3.2, 0.18, 0.25)
		var beam := BoxMesh.new()
		beam.size = size
		pivot.add_child(Fx.mesh(beam, Fx.barrier_mat(Fx.WARN, size), Vector3(0, size.y / 2.0, 0)))
		var line := BoxMesh.new()
		line.size = Vector3(size.x, 0.02, 0.27)
		pivot.add_child(Fx.mesh(line, edge))
		# Posts down to the floor at both ends.
		for sx in [-1.0, 1.0]:
			var end_x: float = sx * 1.6 * cos(pivot.rotation.z)
			var end_y := bottom_at(end_x)
			var post := BoxMesh.new()
			post.size = Vector3(0.05, end_y, 0.05)
			add_child(Fx.mesh(post, edge, Vector3(end_x, end_y / 2.0, 0)))
		var text := "DUCKEN"
		if type == "slant":
			text = "SCHRÄG · NACH %s" % ("RECHTS" if side == "L" else "LINKS")
		var l := Fx.label(text, 120, Fx.WARN, 0.0028)
		l.position = Vector3(0, bottom_at(0.0) + 0.45, 0)
		add_child(l)
	else:
		# The wall covers the given side; the player has to move to the other one.
		var sign := -1.0 if side == "L" else 1.0
		var size := Vector3(1.6, 2.6, 0.12)
		var wall := BoxMesh.new()
		wall.size = size
		add_child(Fx.mesh(wall, Fx.barrier_mat(Fx.WARN, size), Vector3(sign * 0.8, 1.3, 0)))
		var rim := BoxMesh.new()
		rim.size = Vector3(0.03, 2.6, 0.13)
		add_child(Fx.mesh(rim, edge, Vector3(0, 1.3, 0)))
		var l := Fx.label("NACH RECHTS" if side == "L" else "NACH LINKS", 80, Fx.WARN)
		l.position = Vector3(sign * 0.8, 1.6, 0.07)
		add_child(l)


## True if a head at this position (relative to the obstacle plane) would collide.
func collides(head: Vector3) -> bool:
	match type:
		"bar", "slant":
			return head.y + HEAD_RADIUS > bottom_at(head.x)
		_:
			if side == "L":
				return head.x - HEAD_RADIUS < 0.0
			return head.x + HEAD_RADIUS > 0.0


## Where the autopilot puts its head to pass safely.
func safe_head(standing: Vector3) -> Vector3:
	match type:
		"bar":
			return Vector3(standing.x, bar_bottom - 0.2, standing.z)
		"slant":
			var x := 0.3 if side == "L" else -0.3
			return Vector3(x, minf(standing.y, bottom_at(x) - 0.2), standing.z)
		_:
			return Vector3(0.3 if side == "L" else -0.3, standing.y, standing.z)
