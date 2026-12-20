class_name Target
extends Node3D
## A punch target. Built from code: ring + symbol (dot = jab, arrow = hook/upper).

var hand := "L"
var kind := "jab"
var hit_time := 0.0
var resolved := false
var color := Fx.LEFT


func setup(p_hand: String, p_kind: String, p_time: float) -> void:
	hand = p_hand
	kind = p_kind
	hit_time = p_time
	color = Fx.LEFT if hand == "L" else Fx.RIGHT


func _ready() -> void:
	var torus := TorusMesh.new()
	torus.inner_radius = 0.115
	torus.outer_radius = 0.15
	torus.rings = 24
	var ring := Fx.mesh(torus, Fx.glow_mat(color, 2.2))
	ring.rotation_degrees = Vector3(90, 0, 0)
	add_child(ring)

	var disc_mesh := CylinderMesh.new()
	disc_mesh.top_radius = 0.118
	disc_mesh.bottom_radius = 0.118
	disc_mesh.height = 0.01
	var disc := Fx.mesh(disc_mesh, Fx.flat_mat(color.darkened(0.6), 0.55))
	disc.rotation_degrees = Vector3(90, 0, 0)
	add_child(disc)

	var sym := Fx.glow_mat(color.lightened(0.3), 2.0)
	if kind == "jab":
		var dot := SphereMesh.new()
		dot.radius = 0.035
		dot.height = 0.07
		add_child(Fx.mesh(dot, sym, Vector3(0, 0, 0.01)))
	else:
		var arrow := Node3D.new()
		var shaft := BoxMesh.new()
		shaft.size = Vector3(0.03, 0.1, 0.02)
		arrow.add_child(Fx.mesh(shaft, sym, Vector3(0, -0.03, 0.01)))
		var head := PrismMesh.new()
		head.size = Vector3(0.1, 0.06, 0.02)
		arrow.add_child(Fx.mesh(head, sym, Vector3(0, 0.05, 0.01)))
		if kind == "hook":
			# Left hook travels to the right, right hook to the left.
			arrow.rotation_degrees.z = -90.0 if hand == "L" else 90.0
		add_child(arrow)


## The direction a good punch should travel for this target.
func wanted_direction() -> Vector3:
	match kind:
		"hook":
			return Vector3(1.0 if hand == "L" else -1.0, 0, -0.6).normalized()
		"upper":
			return Vector3(0, 1, -0.5).normalized()
	return Vector3(0, 0, -1)


func vanish() -> void:
	resolved = true
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector3.ONE * 0.01, 0.12)
	tw.tween_callback(queue_free)
