class_name Fx
## Small helpers for materials, labels and effects, shared by all scripts.

const LEFT := Color("38bdf8")
const RIGHT := Color("fb923c")
const WARN := Color("facc15")
const GOOD := Color("4ade80")
const BAD := Color("f87171")
const TEXT := Color("e2e8f0")
const MUTED := Color("94a3b8")


static func glow_mat(color: Color, energy := 1.6, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func flat_mat(color: Color, alpha := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color, alpha)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func mesh(m: Mesh, mat: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func label(text: String, size := 64, color := TEXT, pixel := 0.002) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.outline_size = 10
	l.outline_modulate = Color(0.02, 0.03, 0.06, 0.9)
	l.modulate = color
	l.pixel_size = pixel
	l.shaded = false
	l.double_sided = true
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.no_depth_test = false
	return l


## A one-shot burst of glowing sparks at a world position.
static func burst(parent: Node, pos: Vector3, color: Color, amount := 28) -> void:
	var p := CPUParticles3D.new()
	var spark := SphereMesh.new()
	spark.radius = 0.012
	spark.height = 0.024
	spark.radial_segments = 6
	spark.rings = 3
	p.mesh = spark
	p.material_override = glow_mat(color, 3.0)
	p.amount = amount
	p.lifetime = 0.45
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3(0, 0, 1)
	p.spread = 180.0
	p.initial_velocity_min = 1.5
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -4, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.get_tree().create_timer(1.0).timeout.connect(p.queue_free)


## Floating text that rises and fades, e.g. "PERFEKT".
static func popup(parent: Node, pos: Vector3, text: String, color: Color) -> void:
	var l := label(text, 72, color, 0.0011)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(l)
	l.global_position = pos + Vector3(0, 0.12, 0)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 0.25, 0.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.15)
	tw.tween_property(l, "outline_modulate:a", 0.0, 0.6).set_delay(0.15)
	tw.chain().tween_callback(l.queue_free)
