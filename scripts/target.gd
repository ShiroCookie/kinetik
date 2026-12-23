class_name Target
extends Node3D
## A punch target: an orb in the look chosen in Skins. Its hit side (opening or
## target disc) faces the player for straight punches, sideways for hooks and down
## for uppercuts. Small guides run into that side along the path the fist should
## take, and the orb itself swings in from there.

var hand := "L"
var kind := "jab"
var hit_time := 0.0
## Place at the hit moment and position one frame ago (for the hit test).
var base := Vector3.ZERO
var last_position := Vector3.ZERO
var resolved := false
## Seconds until the hit moment, negative afterwards.
var remaining := 9.0
var color := Fx.LEFT
## Number of the combination this punch belongs to, -1 = none.
var group := -1
## Seconds the autopilot swings: shorter is harder.
var swing := 0.12
var _trail: Array[Node3D] = []
var _phase := 0.0

const RADIUS := 0.12
## Share of the strike direction that points at the player (0.85 = 40 degrees).
const TILT := 0.85
const LINGER := 0.12
const TRAIL_COUNT := 3
const TRAIL_LENGTH := 0.3


func setup(p_hand: String, p_kind: String, p_time: float) -> void:
	hand = p_hand
	kind = p_kind
	hit_time = p_time
	color = Fx.LEFT if hand == "L" else Fx.RIGHT


func _ready() -> void:
	add_child(Fx.halo(color, RADIUS * 4.6, 0.5))
	# Everything in here is built with the hit side towards +Z.
	var aimed := Node3D.new()
	var dir := strike_dir() if is_directional() else Vector3.BACK
	aimed.basis = Basis.looking_at(-dir)
	add_child(aimed)
	aimed.add_child(Skins.model("orb_" + Skins.orb, color))
	if is_directional():
		for i in TRAIL_COUNT:
			var g := Node3D.new()
			g.add_child(Skins.guide(color))
			aimed.add_child(g)
			_trail.append(g)
		_process(0.0)


func _process(delta: float) -> void:
	_phase = fmod(_phase + delta * 1.6, 1.0)
	for i in _trail.size():
		var p := fmod(_phase + float(i) / _trail.size(), 1.0)
		_trail[i].position.z = RADIUS + 0.03 + TRAIL_LENGTH * (1.0 - p)
		_trail[i].scale = Vector3.ONE * lerpf(0.25, 1.0, p)


func is_directional() -> bool:
	return kind != "jab"


## Sideways offset while approaching. Zero for the last 0.35 s, so the orb
## flies straight when it is time to hit it.
func approach_offset(left: float) -> Vector3:
	if not is_directional():
		return Vector3.ZERO
	var width := 0.9 if kind == "hook" else 0.6
	return strike_side() * width * smoothstep(0.35, 1.4, left)


## Centre of the hit side, turned towards the player so it
## is easy to see and to reach.
func strike_dir() -> Vector3:
	return (strike_side() + Vector3.BACK * TILT).normalized()


## Distance to the hit point in seconds of flight. Hooks and uppercuts slow
## down around the hit moment, because the fist crosses their path instead of
## meeting them head-on. They still arrive exactly on the beat.
func flight_time(left: float) -> float:
	if left < 0.0:
		# Too late? It waits a moment in front of the chest instead of flying past.
		return left * LINGER
	if not is_directional():
		return left
	return left - 0.13 * tanh(left / 0.2)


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


## Moves the orb. left: seconds until the hit moment. speed: in m/s.
func move_to(left: float, speed: float) -> void:
	remaining = left
	last_position = global_position
	position = base + approach_offset(left) + Vector3(0, 0, -flight_time(left) * speed)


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
