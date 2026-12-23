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
	# Unshaded, like everything else: real lighting costs time and the arena has
	# no lights. 0.18 is what the ambient light would add.
	var c := color.srgb_to_linear() * (energy + 0.18)
	m.albedo_color = Color(c.linear_to_srgb(), alpha)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static var _orb_shader: Shader = preload("res://shaders/orb.gdshader")
static var _barrier_shader: Shader = preload("res://shaders/barrier.gdshader")


static var _halo_shader: Shader = preload("res://shaders/halo.gdshader")
static var _panel_shader: Shader = preload("res://shaders/panel.gdshader")


## Additive, coloured by vertex colours.
static func trail_mat() -> StandardMaterial3D:
	var m := flat_mat(Color.WHITE)
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_fog = true
	return m


## One quad per size. Flashes differ a little each time, so sizes are rounded.
static var _halo_quads := {}


## Just big enough for a round light. A square would draw a fifth more for nothing.
static func _octagon(size: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corner := func(i: int) -> Vector2: return Vector2.from_angle(TAU * (i + 0.5) / 8.0) * 0.5 / cos(PI / 8.0)
	for i in range(1, 7):
		for p: Vector2 in [corner.call(0), corner.call(i + 1), corner.call(i)]:
			st.set_uv(Vector2(0.5 + p.x, 0.5 - p.y))
			st.add_vertex(Vector3(p.x, p.y, 0) * size)
	return st.commit()


## Soft light sprite that always faces the camera.
static func halo(color: Color, size: float, strength := 0.5) -> MeshInstance3D:
	if not _halo_quads.has(size):
		_halo_quads[size] = _octagon(size)
	var m := ShaderMaterial.new()
	m.shader = _halo_shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("strength", strength)
	return mesh(_halo_quads[size], m)


## Dark glass panel as a background for text.
static func panel(size: Vector2, color: Color) -> Node3D:
	var root := Node3D.new()
	var quad := QuadMesh.new()
	quad.size = size
	var m := ShaderMaterial.new()
	m.shader = _panel_shader
	m.render_priority = -10  # text is always drawn on top
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("half_size", size / 2.0)
	root.add_child(mesh(quad, m))
	return root


static func orb_mat(color: Color, core := 0.35, rim := 2.2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _orb_shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("core", core)
	m.set_shader_parameter("rim_energy", rim)
	return m


static func barrier_mat(color: Color, size: Vector3) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _barrier_shader
	m.set_shader_parameter("color", color)
	m.set_shader_parameter("half_size", size / 2.0)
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


static var _half: SphereMesh
static var _shard: PrismMesh
static var _shrink: Curve


## Meshes for shatter(), made once. New ones for every hit would have to be
## sent to the graphics chip in the middle of the song.
static func _make_pieces() -> void:
	_half = SphereMesh.new()
	_half.is_hemisphere = true
	_half.radius = 0.09
	_half.height = 0.09
	_half.radial_segments = 20
	_half.rings = 8
	_shard = PrismMesh.new()
	_shard.size = Vector3(0.028, 0.04, 0.008)
	_shrink = Curve.new()
	_shrink.add_point(Vector2(0, 1))
	_shrink.add_point(Vector2(1, 0))


## The orb breaks in two along the punch, with shards and a flash of light.
static func shatter(parent: Node, pos: Vector3, color: Color, dir: Vector3, power: float) -> void:
	if _half == null:
		_make_pieces()
	dir = dir.normalized() if dir.length() > 0.1 else Vector3.FORWARD
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.1 else Vector3.RIGHT
	var mat := orb_mat(color, 0.5, 2.4)
	for s: float in [-1.0, 1.0]:
		var mi := mesh(_half, mat)
		parent.add_child(mi)
		mi.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, side * s)), pos + side * s * 0.02)
		var tw := mi.create_tween().set_parallel(true)
		tw.tween_property(mi, "global_position", pos + dir * (0.5 + power) + side * s * 0.45 + Vector3(0, -0.15, 0), 0.4) \
				.set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
		tw.tween_property(mi, "rotation", mi.rotation + Vector3(5.0, 3.0 * s, 4.0 * s), 0.4)
		tw.tween_property(mi, "scale", Vector3.ONE * 0.02, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		tw.chain().tween_callback(mi.queue_free)

	var p := CPUParticles3D.new()
	p.mesh = _shard
	p.material_override = glow_mat(color.lightened(0.15), 1.8)
	p.amount = int(14 + 14 * power)
	p.lifetime = 0.55
	p.one_shot = true
	p.explosiveness = 1.0
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.07
	p.direction = dir
	p.spread = 55.0
	p.initial_velocity_min = 1.0 + power
	p.initial_velocity_max = 3.0 + 4.0 * power
	p.particle_flag_rotate_y = true
	p.angle_max = 360.0
	p.angular_velocity_max = 720.0
	p.gravity = Vector3(0, -3, 0)
	p.scale_amount_curve = _shrink
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)

	var flash := halo(color.lightened(0.3), snappedf(0.5 + 0.25 * power, 0.05), 1.0)
	parent.add_child(flash)
	flash.global_position = pos
	var ft := flash.create_tween()
	ft.tween_property(flash.material_override, "shader_parameter/strength", 0.0, 0.18)
	ft.tween_callback(flash.queue_free)


## Fades a text without building it anew, which changing modulate would do in
## every frame. The text must not change afterwards.
static func fade(l: Label3D, alpha: float) -> void:
	var base := l.get_base()
	for i in RenderingServer.mesh_get_surface_count(base):
		RenderingServer.material_set_param(RenderingServer.mesh_surface_get_material(base, i), "albedo", Color(1, 1, 1, alpha))


## Floating text that rises and fades, e.g. "PERFEKT".
static func popup(parent: Node, pos: Vector3, text: String, color: Color, size := 72) -> void:
	var l := label(text, size, color, 0.0011)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	parent.add_child(l)
	# Further away than the hit itself, so it never blocks the next target.
	l.global_position = pos + Vector3(pos.x * 0.8, 0.22, -1.0)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + 0.25, 0.6)
	tw.tween_method(func(a: float): fade(l, a), 1.0, 0.0, 0.6).set_delay(0.15)
	tw.chain().tween_callback(l.queue_free)


## A firework in the sky: flash and a ball of falling sparks.
static func firework(parent: Node, pos: Vector3, color: Color) -> void:
	var p := CPUParticles3D.new()
	var spark := SphereMesh.new()
	spark.radius = 0.05
	spark.height = 0.1
	spark.radial_segments = 6
	spark.rings = 3
	p.mesh = spark
	var mat := glow_mat(color, 2.0)
	mat.disable_fog = true
	p.material_override = mat
	p.amount = 60
	p.lifetime = 1.5
	p.one_shot = true
	p.explosiveness = 1.0
	p.spread = 180.0
	p.initial_velocity_min = 3.5
	p.initial_velocity_max = 5.0
	p.gravity = Vector3(0, -2.2, 0)
	p.damping_min = 1.0
	p.damping_max = 1.6
	var shrink := Curve.new()
	shrink.add_point(Vector2(0, 1))
	shrink.add_point(Vector2(1, 0))
	p.scale_amount_curve = shrink
	parent.add_child(p)
	p.global_position = pos
	p.emitting = true
	p.finished.connect(p.queue_free)
	var flash := halo(color, 5.0, 1.0)
	parent.add_child(flash)
	flash.global_position = pos
	var tw := flash.create_tween()
	tw.tween_property(flash.material_override, "shader_parameter/strength", 0.0, 0.5)
	tw.tween_callback(flash.queue_free)
