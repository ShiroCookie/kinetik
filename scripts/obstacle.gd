class_name Obstacle
extends Node3D
## Something to dodge:
##  bar   – horizontal barrier, squat under it
##  slant – tilted barrier, low on `side`: squat and move to the high side
##  wall  – covers `side`, move to the other side
## The look is chosen in Skins, the rules are the same for all looks.

const SLANT_DEGREES := 25.0
const HEAD_RADIUS := 0.1
## Bars reach from -HALF_WIDTH to +HALF_WIDTH, walls from the middle outwards.
const HALF_WIDTH := 1.6
const WALL_HEIGHT := 2.6

static var _gate_shader: Shader = preload("res://shaders/gate.gdshader")
static var _laser_shader: Shader = preload("res://shaders/laser.gdshader")

var type := "bar"
var side := "L"
var hit_time := 0.0
var resolved := false
## Height of the barrier's lower edge in the middle (x = 0).
var bar_bottom := 1.3
## The same for level bars: 80 % of the body height.
var bar_bottom_level := 1.3


func setup(p_type: String, p_side: String, p_time: float, p_bar_bottom: float) -> void:
	type = p_type
	side = p_side
	hit_time = p_time
	bar_bottom = p_bar_bottom
	bar_bottom_level = p_bar_bottom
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
	match Skins.obstacle:
		"laser":
			_build_laser()
		"pose":
			_build_pose()
		_:
			_build_gate()


## -1 or 1: the side a wall covers or a slant is low on.
func _sign() -> float:
	return -1.0 if side == "L" else 1.0


## A holder along the lower edge of a bar, tilted for slants.
func _edge() -> Node3D:
	var n := Node3D.new()
	n.position.y = bar_bottom
	n.rotation.z = atan(slope())
	add_child(n)
	return n


## A dark metal gate. Green lines and arrows show the way through.
func _build_gate() -> void:
	var m := ShaderMaterial.new()
	m.shader = _gate_shader
	var plate := BoxMesh.new()
	if type == "wall":
		plate.size = Vector3(HALF_WIDTH, WALL_HEIGHT, 0.14)
		m.set_shader_parameter("edge_dir", Vector2(-_sign(), 0))
		m.set_shader_parameter("arrow_dir", Vector2(-_sign(), 0))
		m.set_shader_parameter("arrow_size", 0.75)
		add_child(Fx.mesh(plate, m, Vector3(_sign() * HALF_WIDTH / 2.0, WALL_HEIGHT / 2.0, 0)))
	else:
		var edge := _edge()
		plate.size = Vector3(2.0 * HALF_WIDTH / cos(edge.rotation.z), 0.5, 0.16)
		if type == "slant":
			m.set_shader_parameter("arrow_dir", Vector2(-_sign(), 0))
		edge.add_child(Fx.mesh(plate, m, Vector3(0, 0.25, 0)))
		for sx: float in [-1.0, 1.0]:
			var y := bottom_at(sx * HALF_WIDTH)
			add_child(Skins.box(Vector3(0.18, y + 0.52, 0.22), "metal2", Vector3(sx * (HALF_WIDTH + 0.06), (y + 0.52) / 2.0, 0)))
			add_child(Skins.box(Vector3(0.025, y, 0.24), "glow", Vector3(sx * (HALF_WIDTH - 0.04), y / 2.0, 0), Fx.GOOD))
	m.set_shader_parameter("half_size", plate.size / 2.0)


## Laser beams between two towers.
func _build_laser() -> void:
	var text := "DUCKEN"
	var label_at := Vector3(0, bottom_at(0.0) + 0.75, 0)
	if type == "wall":
		for x: float in [0.0, _sign() * HALF_WIDTH]:
			_tower(x, WALL_HEIGHT)
		add_child(_beams(Vector2(HALF_WIDTH, 2.53), 11, Vector3(_sign() * HALF_WIDTH / 2.0, 1.3, 0)))
		text = "NACH RECHTS" if side == "L" else "NACH LINKS"
		label_at = Vector3(_sign() * HALF_WIDTH / 2.0, WALL_HEIGHT + 0.15, 0)
	else:
		var edge := _edge()
		# The lowest beam runs along the edge.
		edge.add_child(_beams(Vector2(2.0 * HALF_WIDTH / cos(edge.rotation.z), 0.48), 4, Vector3(0, 0.20, 0)))
		for sx: float in [-1.0, 1.0]:
			_tower(sx * HALF_WIDTH, bottom_at(sx * HALF_WIDTH) + 0.5)
		if type == "slant":
			text = "SCHRÄG · NACH RECHTS" if side == "L" else "SCHRÄG · NACH LINKS"
	var l := Fx.label(text, 80, PoseWall.DANGER.lightened(0.4), 0.0024)
	l.position = label_at
	add_child(l)


func _tower(x: float, height: float) -> void:
	add_child(Skins.box(Vector3(0.14, height, 0.16), "metal2", Vector3(x, height / 2.0, 0)))
	add_child(Skins.box(Vector3(0.26, 0.1, 0.3), "metal2", Vector3(x, 0.05, 0)))
	add_child(Skins.box(Vector3(0.025, height - 0.25, 0.175), "glow", Vector3(x, height / 2.0, 0), PoseWall.DANGER))


func _beams(size: Vector2, count: int, pos: Vector3) -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = size
	var m := ShaderMaterial.new()
	m.shader = _laser_shader
	m.set_shader_parameter("beams", float(count))
	m.set_shader_parameter("band", size.y / count)
	return Fx.mesh(quad, m, pos)


## A wall whose cut-out figure shows how to dodge. Only the head counts here,
## unlike in a PoseWall.
func _build_pose() -> void:
	var body := bar_bottom_level / 0.8 / PoseWall.BODY
	var head := Vector2.ZERO
	if type == "wall":
		head.x = -_sign() * 0.5
	else:
		head.x = 0.0 if type == "bar" else -_sign() * 0.36
		head.y = maxf(0.0, PoseWall.EYES - (bottom_at(head.x * body) / body - 0.16))
	var chest := PoseWall.EYES - head.y - 0.26
	add_child(PoseWall.make_wall({"head": head, "L": Vector2(head.x - 0.27, chest + 0.08), "R": Vector2(head.x + 0.27, chest + 0.08)}, body))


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
