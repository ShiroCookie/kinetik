class_name Arena
extends Node3D
## Everything around the player: sky with sun, mountains, floor, lane, arches
## and spectrum bars. Each training mode has its own colour theme.
##
## Built for a standalone headset: unshaded materials, few draw calls, no
## real-time lights or shadows.

## Blue and orange belong to the hands and yellow to obstacles, so no theme
## uses them for the lane or the grid.
const THEMES := {
	"menu": {"top": "05050f", "horizon": "4a1d6e", "sun_top": "ffd166", "sun_bottom": "ff4d8d", "grid": "a855f7", "accent": "f472b6"},
	"warmup": {"top": "04101a", "horizon": "1d5a68", "sun_top": "fff1b8", "sun_bottom": "ff9e6d", "grid": "2dd4bf", "accent": "a7f3d0"},
	"rhythmus": {"top": "080414", "horizon": "5b1a6b", "sun_top": "ffe08a", "sun_bottom": "ff2e88", "grid": "d946ef", "accent": "818cf8"},
	"ausweichen": {"top": "030817", "horizon": "173a78", "sun_top": "d5fbff", "sun_bottom": "6f7dff", "grid": "7c6cff", "accent": "c4b5fd"},
	"mix": {"top": "0c0410", "horizon": "701f35", "sun_top": "ffd36e", "sun_bottom": "ff3d4d", "grid": "f43f5e", "accent": "e879f9"},
	"posen": {"top": "070a1e", "horizon": "2b2f8a", "sun_top": "fef9c3", "sun_bottom": "f472b6", "grid": "818cf8", "accent": "f0abfc"},
	"kombi": {"top": "04120f", "horizon": "14532d", "sun_top": "fef08a", "sun_bottom": "f97373", "grid": "34d399", "accent": "f0abfc"},
	"cooldown": {"top": "0a0a1c", "horizon": "6a4468", "sun_top": "ffe9cf", "sun_bottom": "f08aa8", "grid": "f9a8d4", "accent": "c4b5fd"},
}
const THEME_SECONDS := 2.0
const BANDS := 8
const BAND_EDGES := [40.0, 90.0, 160.0, 300.0, 600.0, 1200.0, 2500.0, 5000.0, 12000.0]
const ARCHES := 6

## Steps already taken to save GPU time, see reduce_detail().
var detail_step := 0
var _optional := {}
var _env: Environment
var _sky: ShaderMaterial
var _floor: ShaderMaterial
var _lane: ShaderMaterial
var _terrain: ShaderMaterial
var _eq: ShaderMaterial
var _arches: Array[ShaderMaterial] = []
var _pad: StandardMaterial3D
var _from := {}
var _now := {}
var _to := {}
var _theme_t := 1.0
var _idle_beats := 0.0
var _cheer := 0.0
var _playing := false
var _levels := PackedFloat32Array()
var _spectrum: AudioEffectSpectrumAnalyzerInstance


func _ready() -> void:
	_levels.resize(BANDS)
	_setup_spectrum()
	_build_environment()
	_build_sky()
	_build_ground()
	_build_mountains()
	_build_arches()
	_build_equalizer()
	set_theme("menu", true)


## Smoothly changes the colours of the whole arena.
func set_theme(id: String, instant := false) -> void:
	var t: Dictionary = THEMES.get(id, THEMES["menu"])
	_to = {}
	for key in t:
		_to[key] = Color(t[key])
	if _to == _now:
		return
	_from = _to if instant or _now.is_empty() else _now
	_theme_t = 0.0
	_apply_theme(1.0 if instant else 0.0)
	if instant:
		_theme_t = 1.0


## Called by the running block every frame. p: 1 on a beat, fading to 0.
## beats: song position in beats. metres: distance targets travel per beat.
func set_beat(p: float, beats: float, metres: float) -> void:
	_playing = true
	_lane.set_shader_parameter("beat_length", metres)
	_apply_beat(p, beats, 1.0)


## Switches off the next most expensive decoration. Returns false when there is
## nothing left to switch off.
func reduce_detail() -> bool:
	detail_step += 1
	match detail_step:
		1:
			_env.glow_enabled = false
			_sky.set_shader_parameter("aurora", false)
		2:
			_optional["arches"].visible = false
			_optional["mountains"].visible = false
		3:
			_optional["bars"].visible = false
			_optional["stars"].visible = false
		_:
			return false
	return true


## A flash through the whole arena, e.g. for a combo milestone.
func cheer() -> void:
	_cheer = 1.0


## Fireworks at the end of a good session.
func fireworks(count: int) -> void:
	for i in count:
		get_tree().create_timer(0.3 + i * 0.35).timeout.connect(func():
			var pos := Vector3(randf_range(-9, 9), randf_range(6, 11), randf_range(-24, -16))
			Fx.firework(self, pos, [Fx.LEFT, Fx.RIGHT, Fx.GOOD, Fx.WARN, _now["accent"]].pick_random()))


func set_idle() -> void:
	_playing = false


func _process(delta: float) -> void:
	if _theme_t < 1.0:
		_theme_t = minf(1.0, _theme_t + delta / THEME_SECONDS)
		_apply_theme(smoothstep(0.0, 1.0, _theme_t))
	if not _playing:
		_idle_beats += delta * 0.5
		_apply_beat(0.0, _idle_beats, 0.0)
	_cheer = maxf(0.0, _cheer - delta * 1.2)
	_update_levels(delta)


func _apply_beat(p: float, beats: float, bars: float) -> void:
	p = maxf(p, _cheer)
	for m: ShaderMaterial in [_sky, _floor, _lane, _terrain]:
		m.set_shader_parameter("pulse", p)
	_lane.set_shader_parameter("beats", fposmod(beats, 64.0))
	_lane.set_shader_parameter("bars", bars)
	# The flash runs through the arches from far to near.
	for i in _arches.size():
		var phase := fposmod(beats + i * 0.14, 1.0)
		_arches[i].set_shader_parameter("rim_energy", 0.9 + 1.5 * exp(-phase * 4.0) + _cheer * 4.0)


func _apply_theme(f: float) -> void:
	_now = {}
	for key in _to:
		_now[key] = (_from[key] as Color).lerp(_to[key], f)
	_env.fog_light_color = _now["horizon"]
	_sky.set_shader_parameter("top_color", _now["top"])
	_sky.set_shader_parameter("horizon_color", _now["horizon"])
	_sky.set_shader_parameter("sun_top", _now["sun_top"])
	_sky.set_shader_parameter("sun_bottom", _now["sun_bottom"])
	_floor.set_shader_parameter("line_color", _now["grid"])
	_floor.set_shader_parameter("sun_color", _now["sun_bottom"])
	_lane.set_shader_parameter("color", _now["accent"])
	_terrain.set_shader_parameter("line_color", _now["grid"])
	_eq.set_shader_parameter("color_low", _now["grid"])
	_eq.set_shader_parameter("color_high", _now["accent"])
	_pad.albedo_color = _now["accent"]
	for i in _arches.size():
		_arches[i].set_shader_parameter("color", _now["grid"] if i % 2 == 0 else _now["accent"])


## The music plays on its own bus so the bars react to it and not to hit sounds.
func _setup_spectrum() -> void:
	Settings.setup_buses()
	var bus := AudioServer.get_bus_index("Music")
	if AudioServer.get_bus_effect_count(bus) == 0:
		var fx := AudioEffectSpectrumAnalyzer.new()
		fx.fft_size = AudioEffectSpectrumAnalyzer.FFT_SIZE_1024
		AudioServer.add_bus_effect(bus, fx)
	_spectrum = AudioServer.get_bus_effect_instance(bus, 0) as AudioEffectSpectrumAnalyzerInstance


func _update_levels(delta: float) -> void:
	for i in BANDS:
		var v := 0.0 if _playing else 0.14 + 0.06 * sin(_idle_beats * 2.0 + i * 0.9)
		if _spectrum:
			var m := _spectrum.get_magnitude_for_frequency_range(BAND_EDGES[i], BAND_EDGES[i + 1]).length()
			# Higher bands are quieter, lift them a little.
			v = maxf(v, clampf((linear_to_db(maxf(m, 0.00001)) + 62.0 + i * 2.5) / 50.0, 0.0, 1.0))
		v = maxf(v, 0.05)
		# Jump up quickly, fall slowly.
		_levels[i] = lerpf(_levels[i], v, 1.0 - exp(-delta * (30.0 if v > _levels[i] else 6.0)))
	_eq.set_shader_parameter("levels", _levels)


func _shader(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	return m


func _build_environment() -> void:
	_env = Environment.new()
	_env.background_mode = Environment.BG_COLOR
	_env.background_color = Color.BLACK
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color("94a3b8")
	_env.ambient_light_energy = 0.5
	# Glow costs GPU time; on ARM hardware (Steam Frame standalone) it is off to
	# stay at 72+ FPS. Halo sprites give the neon look there.
	_env.glow_enabled = not OS.has_feature("arm64")
	_env.glow_intensity = 0.6
	_env.glow_bloom = 0.04
	_env.fog_enabled = true
	_env.fog_density = 0.022
	_env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)


func _build_sky() -> void:
	var dome := SphereMesh.new()
	dome.radius = 120.0
	dome.height = 240.0
	dome.radial_segments = 32
	dome.rings = 16
	_sky = _shader("res://shaders/sky_dome.gdshader")
	add_child(Fx.mesh(dome, _sky))

	# Stars: one multimesh, one draw call.
	var star := SphereMesh.new()
	star.radius = 0.1
	star.height = 0.2
	star.radial_segments = 4
	star.rings = 2
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = star
	mm.instance_count = 420
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var i := 0
	while i < mm.instance_count:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.14, 1.0), rng.randf_range(-1, 1)).normalized()
		# None in front of the sun.
		if dir.dot(Vector3(0, 0.17, -0.985)) > 0.95:
			continue
		var s := 0.35 + 1.1 * pow(rng.randf(), 4.0)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), dir * 100.0))
		i += 1
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	var mat := Fx.flat_mat(Color("dbe4ff"))
	mat.disable_fog = true
	stars.material_override = mat
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)
	_optional["stars"] = stars


func _build_ground() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(240, 240)
	_floor = _shader("res://shaders/grid.gdshader")
	add_child(Fx.mesh(plane, _floor))

	var lane := PlaneMesh.new()
	lane.size = Vector2(2.0, 60)
	_lane = _shader("res://shaders/lane.gdshader")
	add_child(Fx.mesh(lane, _lane, Vector3(0, 0.006, -30.9)))

	# Ring that marks where to stand.
	var ring := TorusMesh.new()
	ring.inner_radius = 0.84
	ring.outer_radius = 0.86
	ring.rings = 64
	ring.ring_segments = 4
	_pad = Fx.flat_mat(Color.WHITE)
	add_child(Fx.mesh(ring, _pad, Vector3(0, 0.004, 0)))


func _build_mountains() -> void:
	_terrain = _shader("res://shaders/terrain.gdshader")
	var noise := FastNoiseLite.new()
	noise.seed = 11
	noise.frequency = 0.055
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	const STEP := 4.0
	const COLS := 16
	const ROWS := 40
	var at := func(side: float, c: int, r: int) -> Vector3:
		var x := 9.0 + c * STEP
		var z := 60.0 - r * STEP
		# Flat next to the arena, rising outwards.
		var rise := smoothstep(0.0, 0.55, float(c) / COLS)
		var y := rise * (5.0 + 13.0 * absf(noise.get_noise_2d(x * side * 2.0, z * 2.0)) * 1.6)
		return Vector3(side * x, y - 0.05, z)
	for side: float in [-1.0, 1.0]:
		for c in COLS:
			for r in ROWS:
				for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1)]:
					st.set_uv(Vector2(c + o.x, r + o.y))
					st.add_vertex(at.call(side, c + o.x, r + o.y))
	st.index()
	var mountains := Fx.mesh(st.commit(), _terrain)
	add_child(mountains)
	_optional["mountains"] = mountains


func _build_arches() -> void:
	var root := Node3D.new()
	add_child(root)
	_optional["arches"] = root
	for i in ARCHES:
		var torus := TorusMesh.new()
		torus.inner_radius = 5.0
		torus.outer_radius = 5.09
		torus.rings = 64
		torus.ring_segments = 6
		var mat := Fx.orb_mat(Color.WHITE, 0.55, 0.9)
		var arch := Fx.mesh(torus, mat, Vector3(0, 0.4, -9.0 - i * 7.0))
		arch.rotation_degrees = Vector3(90, 0, 0)
		root.add_child(arch)
		_arches.append(mat)


func _build_equalizer() -> void:
	_eq = _shader("res://shaders/equalizer.gdshader")
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var box := BoxMesh.new()
	mm.mesh = box
	const PER_SIDE := 24
	mm.instance_count = PER_SIDE * 2
	for i in mm.instance_count:
		var side := -1.0 if i < PER_SIDE else 1.0
		var pos := Vector3(side * 3.6, 1.5, -5.0 - (i % PER_SIDE) * 1.3)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(0.12, 3.0, 0.5)), pos))
	var bars := MultiMeshInstance3D.new()
	bars.multimesh = mm
	bars.material_override = _eq
	bars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(bars)
	_optional["bars"] = bars
