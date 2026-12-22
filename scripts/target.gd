class_name Target
extends Node3D
## A punch target: a glowing orb. Plain orb with a ring = straight punch.
## Hooks and uppercuts are half bright, half dark; small balls run into the
## bright half along the path the fist should take, and the orb itself swings
## in from that side.

var hand := "L"
var kind := "jab"
var hit_time := 0.0
## Place at the hit moment and position one frame ago (for the hit test).
var base := Vector3.ZERO
var last_position := Vector3.ZERO
var resolved := false
var color := Fx.LEFT
var _body: MeshInstance3D

var _trail: Array[MeshInstance3D] = []
var _phase := 0.0

const RADIUS := 0.12
## Share of the strike direction that points at the player (0.85 = 40 degrees).
const TILT := 0.85
const TRAIL_COUNT := 3
const TRAIL_LENGTH := 0.3


func setup(p_hand: String, p_kind: String, p_time: float) -> void:
	hand = p_hand
	kind = p_kind
	hit_time = p_time
	color = Fx.LEFT if hand == "L" else Fx.RIGHT


func _ready() -> void:
	var sphere := SphereMesh.new()
	sphere.radius = RADIUS
	sphere.height = RADIUS * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	var mat := Fx.orb_mat(color)
	if is_directional():
		mat.set_shader_parameter("strike_dir", strike_dir())
	_body = Fx.mesh(sphere, mat)
	add_child(_body)
	add_child(Fx.halo(color, RADIUS * 4.6, 0.55))

	if is_directional():
		var dot_mesh := SphereMesh.new()
		dot_mesh.radius = 0.045
		dot_mesh.height = 0.09
		dot_mesh.radial_segments = 12
		dot_mesh.rings = 6
		var dot_mat := Fx.glow_mat(color.lightened(0.1), 1.2)
		for i in TRAIL_COUNT:
			var ball := Fx.mesh(dot_mesh, dot_mat)
			_trail.append(ball)
			add_child(ball)
		_process(0.0)
		return

	# A faint halo ring so targets read well against the dark arena.
	var torus := TorusMesh.new()
	torus.inner_radius = RADIUS * 1.25
	torus.outer_radius = RADIUS * 1.35
	torus.rings = 24
	torus.ring_segments = 4
	var halo := Fx.mesh(torus, Fx.glow_mat(color, 1.2, 0.5))
	halo.rotation_degrees = Vector3(90, 0, 0)
	add_child(halo)


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * 1.6, 1.0)
	for i in _trail.size():
		# 0 = far out and small, 1 = touching the orb and full size.
		var p := fmod(_phase + float(i) / TRAIL_COUNT, 1.0)
		_trail[i].position = strike_dir() * (RADIUS + 0.03 + TRAIL_LENGTH * (1.0 - p))
		_trail[i].scale = Vector3.ONE * lerpf(0.25, 1.0, p)


func is_directional() -> bool:
	return kind != "jab"


## Sideways offset while approaching. Zero for the last 0.35 s, so the orb
## flies straight when it is time to hit it.
func approach_offset(remaining: float) -> Vector3:
	if not is_directional():
		return Vector3.ZERO
	var width := 0.9 if kind == "hook" else 0.6
	return strike_side() * width * smoothstep(0.35, 1.4, remaining)


## Centre of the bright half: the side to hit, turned towards the player so it
## is easy to see and to reach.
func strike_dir() -> Vector3:
	return (strike_side() + Vector3.BACK * TILT).normalized()


## Distance to the hit point in seconds of flight. Hooks and uppercuts slow
## down around the hit moment, because the fist crosses their path instead of
## meeting them head-on. They still arrive exactly on the beat.
func flight_time(remaining: float) -> float:
	if not is_directional():
		return remaining
	return remaining - 0.13 * tanh(remaining / 0.2)


## Where the orb is when it should be hit, without the height of the player.
## Hooks and uppercuts are hit in front of the chest: a hook swings around the
## body and crosses the middle there, further out it would miss.
static func hit_point(hand: String, kind: String) -> Vector3:
	var side := -1.0 if hand == "L" else 1.0
	match kind:
		"hook":
			return Vector3(side * 0.07, 0.0, -0.46)
		"upper":
			return Vector3(side * 0.16, 0.0, -0.44)
	return Vector3(side * 0.22, 0.0, -0.55)


## Moves the orb. remaining: seconds until the hit moment. speed: in m/s.
func move_to(remaining: float, speed: float) -> void:
	last_position = global_position
	position = base + approach_offset(remaining) + Vector3(0, 0, -flight_time(remaining) * speed)


## A thin beam to the partner target: hit both at the same time.
func link_to(offset: Vector3) -> void:
	var beam := BoxMesh.new()
	beam.size = Vector3(offset.length() - RADIUS * 2.7, 0.012, 0.012)
	var mi := Fx.mesh(beam, Fx.glow_mat(Color.WHITE, 1.2), offset / 2.0)
	mi.rotation.z = atan2(offset.y, offset.x)
	add_child(mi)


## Side of the orb (seen from the player) the punch should come from.
func strike_side() -> Vector3:
	match kind:
		"hook":
			return Vector3.LEFT if hand == "L" else Vector3.RIGHT
		"upper":
			return Vector3.DOWN
	return Vector3.BACK  # facing the player


## The direction a good punch travels (used by the autopilot).
func wanted_direction() -> Vector3:
	match kind:
		"hook":
			return Vector3(1.0 if hand == "L" else -1.0, 0, -0.35).normalized()
		"upper":
			return Vector3(0, 1, -0.35).normalized()
	return Vector3(0, 0, -1)


## instant: hit, the shatter effect takes over. Otherwise it shrinks away.
func vanish(instant := false) -> void:
	resolved = true
	if instant:
		queue_free()
		return
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.1)
	tw.tween_callback(queue_free)
