extends Node3D
## Entry point: sets up VR (or a desktop fallback), the arena, the menu and
## the results screen. Everything is built from code so the scene file stays tiny.
##
## Desktop controls (no headset): mouse = aim, left/right click = punch with
## left/right hand, C = squat, A / D = lean left / right, Esc = menu.

const TRACKS := [
	{"map": "res://music/neon_puls.json", "label": "Neon-Puls\nRhythmus", "color": Fx.LEFT},
	{"map": "res://music/tiefgang.json", "label": "Tiefgang\nAusweichen", "color": Fx.RIGHT},
]

const MIN_REFRESH := 72.0
const PREFERRED_REFRESH := 90.0

var xr_interface: XRInterface
var desktop := true
var autotest := false
var idle_test := false
var player_height := 1.75
var origin: XROrigin3D
var head: Node3D
var hands := {}
var menu: Node3D
var results: Node3D
var game: Game
var buttons: Array[PunchButton] = []
var select_sfx: AudioStreamPlayer
var height_label: Label3D
var fps_label: Label3D
var last_map := ""
var _autotest_queue: Array = []
var shot_dir := ""
var _shot_step := 0
var _frames := 0

# Desktop fallback state.
var _punch := {"L": 0.0, "R": 0.0}
var _aim := Vector3(0, 1.4, -0.6)


func _ready() -> void:
	autotest = "--autotest" in OS.get_cmdline_user_args()
	idle_test = "--idle" in OS.get_cmdline_user_args()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shots="):
			shot_dir = a.substr(8)
			autotest = true
	_setup_xr()
	_build_arena()
	_build_player()
	select_sfx = AudioStreamPlayer.new()
	select_sfx.stream = load("res://sfx/select.wav")
	add_child(select_sfx)
	_build_menu()
	_build_results()
	_show(menu)
	if shot_dir != "":
		desktop = false
		(head as Camera3D).current = true
		head.rotation_degrees.x = -14.0
	elif autotest:
		desktop = false
		for t in TRACKS:
			_autotest_queue.append(t["map"])
		_start(_autotest_queue.pop_front())


func _setup_xr() -> void:
	xr_interface = XRServer.find_interface("OpenXR")
	if autotest or xr_interface == null or not xr_interface.is_initialized():
		print("Kinetik: kein VR-Headset gefunden, Desktop-Modus")
		return
	desktop = false
	# The headset paces frames, so the monitor's vsync must not slow us down.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().use_xr = true
	xr_interface.session_begun.connect(_on_xr_session_begun)
	print("Kinetik: OpenXR aktiv")


## Ask the headset for the best refresh rate: at least 72 Hz, 90 Hz preferred
## (smooth but still achievable on standalone hardware).
func _on_xr_session_begun() -> void:
	var rates: Array = xr_interface.get_available_display_refresh_rates()
	var chosen := 0.0
	for r in rates:
		var rate := float(r)
		if rate >= MIN_REFRESH and rate <= PREFERRED_REFRESH and rate > chosen:
			chosen = rate
	if chosen == 0.0:
		for r in rates:
			chosen = maxf(chosen, float(r))
	if chosen > 0.0:
		xr_interface.display_refresh_rate = chosen
	var current: float = xr_interface.display_refresh_rate
	if current > 0.0:
		Engine.physics_ticks_per_second = int(roundf(current))
	print("Kinetik: Bildwiederholrate %s Hz (verfügbar: %s)" % [current, rates])


func _build_arena() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("0b0f1a")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("334155")
	env.ambient_light_energy = 0.6
	# Glow costs GPU time; on ARM hardware (Steam Frame standalone) we skip it
	# to stay at 72+ FPS. The neon colours still read well without it.
	env.glow_enabled = not OS.has_feature("arm64")
	env.glow_intensity = 0.8
	env.glow_bloom = 0.1
	env.fog_enabled = true
	env.fog_light_color = Color("0b0f1a")
	env.fog_density = 0.035
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.8
	add_child(sun)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(80, 80)
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = load("res://shaders/grid.gdshader")
	add_child(Fx.mesh(floor_mesh, floor_mat))

	# Play area marker and a lane towards the horizon.
	var pad := CylinderMesh.new()
	pad.top_radius = 0.9
	pad.bottom_radius = 0.9
	pad.height = 0.005
	add_child(Fx.mesh(pad, Fx.flat_mat(Color("1e293b"), 0.8), Vector3(0, 0.003, 0)))
	var lane := BoxMesh.new()
	lane.size = Vector3(1.0, 0.004, 30)
	add_child(Fx.mesh(lane, Fx.flat_mat(Fx.LEFT, 0.06), Vector3(0, 0.004, -16)))

	# Glowing pillars far away give a sense of scale.
	for i in 10:
		var x := -14.0 + i * 3.1
		if absf(x) < 3.0:
			continue
		var pillar := BoxMesh.new()
		pillar.size = Vector3(0.25, 6 + (i % 3) * 3, 0.25)
		var c := Fx.LEFT if i % 2 == 0 else Color("a78bfa")
		add_child(Fx.mesh(pillar, Fx.glow_mat(c, 1.5), Vector3(x, pillar.size.y / 2, -22 - (i % 4) * 3)))


func _build_player() -> void:
	origin = XROrigin3D.new()
	add_child(origin)
	if not desktop:
		var cam := XRCamera3D.new()
		origin.add_child(cam)
		head = cam
		if autotest:
			cam.position = Vector3(0, player_height * 0.93, 0)
		for side in ["L", "R"]:
			var c := XRController3D.new()
			c.tracker = "left_hand" if side == "L" else "right_hand"
			c.pose = "grip_pose"
			origin.add_child(c)
			var h := Hand.new()
			h.setup(side, c)
			# Fist sits a bit in front of the grip point.
			h.position = Vector3(0, 0, -0.04)
			if autotest:
				origin.add_child(h)
			else:
				c.add_child(h)
			hands[side] = h
	else:
		var cam := Camera3D.new()
		cam.position = Vector3(0, player_height * 0.93, 0)
		cam.fov = 75
		cam.rotation_degrees.x = -14.0
		origin.add_child(cam)
		cam.current = true
		head = cam
		for side in ["L", "R"]:
			var h := Hand.new()
			h.setup(side, null)
			origin.add_child(h)
			hands[side] = h


func _build_menu() -> void:
	menu = Node3D.new()
	add_child(menu)
	var h := player_height
	var title := Fx.label("KINETIK", 220, Fx.TEXT, 0.003)
	title.position = Vector3(0, h * 1.32, -3.0)
	menu.add_child(title)
	var sub := Fx.label("Schlag auf einen Ring, um zu starten", 64, Fx.MUTED, 0.0025)
	sub.position = Vector3(0, h * 1.12, -3.0)
	menu.add_child(sub)

	var xs := [-0.45, 0.0, 0.45]
	for i in TRACKS.size():
		var b := PunchButton.new()
		b.setup(TRACKS[i]["label"], TRACKS[i]["color"])
		b.position = Vector3(xs[i], h * 0.8, -0.6)
		var map_path: String = TRACKS[i]["map"]
		b.pressed.connect(func(): _start(map_path))
		menu.add_child(b)
		buttons.append(b)
	var cal := PunchButton.new()
	cal.setup("Höhe\nkalibrieren", Fx.GOOD)
	cal.position = Vector3(xs[2], h * 0.8, -0.6)
	cal.pressed.connect(_calibrate)
	menu.add_child(cal)
	buttons.append(cal)
	height_label = Fx.label("", 48, Fx.MUTED, 0.0022)
	height_label.position = Vector3(0, h * 1.03, -3.0)
	menu.add_child(height_label)
	_update_height_label()
	fps_label = Fx.label("", 40, Fx.MUTED, 0.0022)
	fps_label.position = Vector3(0, h * 0.25, -2.0)
	menu.add_child(fps_label)


func _build_results() -> void:
	results = Node3D.new()
	add_child(results)
	var panel := Fx.label("", 64, Fx.TEXT, 0.0024)
	panel.name = "Panel"
	panel.position = Vector3(0, player_height * 1.05, -2.6)
	results.add_child(panel)
	var again := PunchButton.new()
	again.setup("Nochmal", Fx.RIGHT)
	again.position = Vector3(-0.25, player_height * 0.8, -0.6)
	again.pressed.connect(func(): _start(last_map))
	results.add_child(again)
	buttons.append(again)
	var back := PunchButton.new()
	back.setup("Menü", Fx.LEFT)
	back.position = Vector3(0.25, player_height * 0.8, -0.6)
	back.pressed.connect(func(): _show(menu))
	results.add_child(back)
	buttons.append(back)


func _show(node: Node3D) -> void:
	menu.visible = node == menu
	results.visible = node == results


func _calibrate() -> void:
	select_sfx.play()
	if not desktop:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
		# Eye height is about 93 % of body height.
		player_height = clampf(head.position.y / 0.93, 1.2, 2.2)
	_update_height_label()


func _update_height_label() -> void:
	height_label.text = "Körpergröße: %.2f m · gerade hinstellen und kalibrieren" % player_height


func _start(map_path: String) -> void:
	select_sfx.play()
	last_map = map_path
	_show(null)
	if game:
		game.queue_free()
	if not desktop and not autotest:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
	game = Game.new()
	add_child(game)
	game.start(self, map_path)
	game.finished.connect(_on_finished)


func _on_finished(stats: Dictionary) -> void:
	var hits: int = stats["perfect"] + stats["good"] + stats["ok"]
	var quote := 100.0 * hits / maxf(1.0, stats["punches"])
	var text := "%s geschafft!\n\n%d Punkte · beste Combo %d\nTreffer %d / %d (%.0f %%) · davon perfekt %d\nKniebeugen %d · ausgewichen %d / %d\nca. %d kcal in %s (grobe Schätzung)" % [
		stats["title"], stats["score"], stats["max_combo"], hits, stats["punches"], quote,
		stats["perfect"], stats["squats"], stats["dodges"], stats["obstacles"],
		int(stats["kcal"]), Game._fmt(stats["seconds"])]
	(results.get_node("Panel") as Label3D).text = text
	print("RESULT ", JSON.stringify(stats))
	game.queue_free()
	game = null
	if autotest:
		if _autotest_queue.is_empty():
			get_tree().quit()
		else:
			_start(_autotest_queue.pop_front())
		return
	_show(results)


func _process(delta: float) -> void:
	if menu.visible:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if shot_dir != "":
		_shots()
	if desktop:
		_desktop_controls(delta)
	if game == null:
		for b in buttons:
			b.check(hands.values(), desktop)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and game:
		game.queue_free()
		game = null
		_show(menu)
	if not desktop:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_punch["L"] = 0.16
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			_punch["R"] = 0.16


func _desktop_controls(delta: float) -> void:
	var cam := head as Camera3D
	var want := Vector3(0, player_height * 0.93, 0)
	if Input.is_key_pressed(KEY_C):
		want.y -= 0.45
	if Input.is_key_pressed(KEY_A):
		want.x -= 0.35
	if Input.is_key_pressed(KEY_D):
		want.x += 0.35
	cam.position = cam.position.lerp(want, minf(1.0, delta * 12.0))
	var mouse := get_viewport().get_mouse_position()
	var from := cam.project_ray_origin(mouse)
	var dir := cam.project_ray_normal(mouse)
	# Aim at the plane where targets are hit.
	if dir.z < -0.01:
		_aim = from + dir * ((-0.55 - from.z) / dir.z)
	for side in ["L", "R"]:
		var h: Hand = hands[side]
		var rest := cam.position + Vector3(-0.2 if side == "L" else 0.2, -0.3, -0.3)
		_punch[side] = maxf(0.0, _punch[side] - delta)
		var k: float = sin(_punch[side] / 0.16 * PI)
		h.position = rest.lerp(_aim, k)


## Screenshot mode for the README: menu, a punch moment, a dodge moment.
func _shots() -> void:
	_frames += 1
	var steps := [
		["menu", "", 0.0],
		["rhythmus", "res://music/neon_puls.json", 22.15],
		["ausweichen", "res://music/tiefgang.json", 15.9],
	]
	if _shot_step >= steps.size():
		get_tree().quit()
		return
	var step: Array = steps[_shot_step]
	if step[1] == "":
		if _frames == 30:
			_save_shot(step[0])
		return
	if game == null:
		_start(step[1])
		return
	if game.song_time >= step[2] and not _shooting:
		_save_shot(step[0])


var _shooting := false


func _save_shot(name: String) -> void:
	_shooting = true
	get_tree().paused = false
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(shot_dir.path_join(name + ".png"))
	print("shot ", name)
	_shot_step += 1
	if game:
		game.queue_free()
		game = null
	_shooting = false
