class_name Guard
extends Node3D
## A shock wave to block: hold both fists in front of the face when it arrives.

const COLOR := Fx.GOOD
## The block counts if both fists are up at any moment within this time.
const WINDOW := 0.18

var hit_time := 0.0
var resolved := false
var _eye := 1.6


func setup(p_time: float, eye_height: float) -> void:
	hit_time = p_time
	_eye = eye_height


func _ready() -> void:
	var size := Vector3(1.5, 1.1, 0.06)
	var wave := BoxMesh.new()
	wave.size = size
	add_child(Fx.mesh(wave, Fx.barrier_mat(COLOR, size), Vector3(0, _eye - 0.1, 0)))
	# Two rings show where the fists belong.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.1
	ring.outer_radius = 0.125
	ring.rings = 28
	ring.ring_segments = 6
	for x: float in [-0.14, 0.14]:
		var mi := Fx.mesh(ring, Fx.glow_mat(Fx.LEFT if x < 0.0 else Fx.RIGHT, 2.0), Vector3(x, _eye - 0.14, 0.06))
		mi.rotation_degrees = Vector3(90, 0, 0)
		add_child(mi)
	var l := Fx.label("DECKUNG", 100, COLOR, 0.0024)
	l.position = Vector3(0, _eye + 0.62, 0)
	add_child(l)


## True if both fists are up in front of the face.
static func is_guarding(head: Vector3, hands: Array) -> bool:
	for hand: Hand in hands:
		var d := hand.global_position - head
		if absf(d.x) > 0.3 or d.y < -0.36 or d.y > 0.15 or d.z < -0.55 or d.z > 0.08:
			return false
	return true


static func fist_position(head: Vector3, side: String) -> Vector3:
	return head + Vector3(-0.1 if side == "L" else 0.1, -0.14, -0.25)
