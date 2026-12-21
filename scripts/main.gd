extends Node3D
## Entry point: sets up VR (or a desktop fallback), the arena, the menu and
## the results screen. Everything is built from code so the scene file stays tiny.
##
## Desktop controls (no headset): mouse = aim, left/right click = punch with
## left/right hand, C = squat, A / D = lean left / right, Esc = menu.

const WORKOUT_MINUTES := [10, 20, 30]
const WEEKDAYS := ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]

## Pose actions to try, in order, if a controller delivers no tracking data.
const POSES := ["grip", "aim", "default"]
const GAZE_SECONDS := 1.5
## GitHub repository whose releases the game updates itself from.
const UPDATE_REPO := "ShiroCookie/kinetik"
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
var controllers := {}
var pause_menu: Node3D
var update_button: PunchButton
var update_label: Label3D
var version := {"build": 0, "commit": "dev"}
var _update_url := ""
var _update_http: HTTPRequest
var _floor_mat: ShaderMaterial
var _pulse_mats: Array[StandardMaterial3D] = []
var _tunnel: Array[Node3D] = []
var diag_label: Label3D
var _diag_text := ""
var _pose_timer := 0.0
var _gaze_button: PunchButton
var _gaze_time := 0.0
var menu: Node3D
var results: Node3D
var game: Game
var buttons: Array[PunchButton] = []
var select_sfx: AudioStreamPlayer
var height_label: Label3D
var fps_label: Label3D
var tracks: Array = []
var store := StatsStore.new()
var stats_panel: Node3D
## The running session: one or more blocks (track + mode + intensity).
var session := {}
var _autotest_queue: Array = []
var shot_dir := ""
var _shot_step := 0
var _frames := 0

# Desktop fallback state.
var _punch := {"L": 0.0, "R": 0.0}
var _aim := Vector3(0, 1.4, -0.6)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	autotest = "--autotest" in args
	idle_test = "--idle" in args
	for a in args:
		if a.begins_with("--shots="):
			shot_dir = a.substr(8)
			autotest = true
	tracks = JSON.parse_string(FileAccess.get_file_as_string("res://music/tracks.json"))
	if autotest:
		# Tests never touch the player's real statistics.
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://kinetik_stats_test.json"))
		store.load_file("user://kinetik_stats_test.json")
		if shot_dir != "":
			_seed_demo_stats()
	else:
		store.load_file()
	_setup_xr()
	_build_arena()
	_build_player()
	select_sfx = AudioStreamPlayer.new()
	select_sfx.stream = load("res://sfx/select.wav")
	add_child(select_sfx)
	_build_menu()
	_build_results()
	_build_pause_menu()
	_show(menu)
	_load_version()
	_check_update()
	if shot_dir != "":
		desktop = false
		(head as Camera3D).current = true
		head.rotation_degrees.x = -14.0
	elif autotest:
		desktop = false
		_autotest_queue = ["Workout 10"]
		_start_session(_autotest_queue.pop_front())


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
	# Headset taken off or system menu opened: pause the workout.
	xr_interface.session_visible.connect(_pause)
	xr_interface.session_stopping.connect(_pause)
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
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color("04060d")
	sky_mat.sky_horizon_color = Color("2b1850")
	sky_mat.ground_horizon_color = Color("1a1030")
	sky_mat.ground_bottom_color = Color("04060d")
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("334155")
	env.ambient_light_energy = 0.6
	# Glow costs GPU time; on ARM hardware (Steam Frame standalone) we skip it
	# to stay at 72+ FPS. The neon colours still read well without it.
	env.glow_enabled = not OS.has_feature("arm64")
	env.glow_intensity = 0.8
	env.glow_bloom = 0.1
	env.fog_enabled = true
	env.fog_light_color = Color("140c28")
	env.fog_density = 0.025
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 30, 0)
	sun.light_energy = 0.8
	add_child(sun)

	var floor_mesh := PlaneMesh.new()
	floor_mesh.size = Vector2(80, 80)
	_floor_mat = ShaderMaterial.new()
	_floor_mat.shader = load("res://shaders/grid.gdshader")
	add_child(Fx.mesh(floor_mesh, _floor_mat))

	# Play area marker and a lane towards the horizon with glowing edges.
	var pad := CylinderMesh.new()
	pad.top_radius = 0.9
	pad.bottom_radius = 0.9
	pad.height = 0.005
	add_child(Fx.mesh(pad, Fx.flat_mat(Color("1e293b"), 0.8), Vector3(0, 0.003, 0)))
	var lane := BoxMesh.new()
	lane.size = Vector3(1.4, 0.004, 40)
	add_child(Fx.mesh(lane, Fx.flat_mat(Fx.LEFT, 0.05), Vector3(0, 0.004, -21)))
	var edge_mat := _pulse_mat(Fx.LEFT)
	for x in [-0.72, 0.72]:
		var strip := BoxMesh.new()
		strip.size = Vector3(0.025, 0.01, 40)
		add_child(Fx.mesh(strip, edge_mat, Vector3(x, 0.006, -21)))

	# Neon tunnel: octagonal rings around the lane, slowly turning.
	var colors := [Fx.LEFT, Color("a78bfa"), Fx.RIGHT]
	for i in 7:
		var torus := TorusMesh.new()
		torus.inner_radius = 4.3
		torus.outer_radius = 4.45
		torus.rings = 8
		torus.ring_segments = 4
		var ring := Fx.mesh(torus, _pulse_mat(colors[i % colors.size()]), Vector3(0, 2.2, -10.0 - i * 6.0))
		ring.rotation_degrees = Vector3(90, 0, 22.5 * i)
		add_child(ring)
		_tunnel.append(ring)

	# Glowing pillars far away give a sense of scale.
	var pillar_mats := [_pulse_mat(Fx.LEFT), _pulse_mat(Color("a78bfa"))]
	for i in 12:
		var x := -17.0 + i * 3.1
		if absf(x) < 5.0:
			continue
		var pillar := BoxMesh.new()
		pillar.size = Vector3(0.25, 6 + (i % 3) * 3, 0.25)
		add_child(Fx.mesh(pillar, pillar_mats[i % 2], Vector3(x, pillar.size.y / 2, -22 - (i % 4) * 3)))

	# Stars: one multimesh, one draw call.
	var star := SphereMesh.new()
	star.radius = 0.08
	star.height = 0.16
	star.radial_segments = 4
	star.rings = 2
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = star
	mm.instance_count = 350
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in mm.instance_count:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.08, 1.0), rng.randf_range(-1, 1)).normalized()
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * rng.randf_range(0.5, 1.6)), dir * 70.0))
	var stars := MultiMeshInstance3D.new()
	stars.multimesh = mm
	stars.material_override = Fx.flat_mat(Color("c7d2fe"))
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(stars)


func _pulse_mat(color: Color) -> StandardMaterial3D:
	var m := Fx.glow_mat(color, 1.2)
	_pulse_mats.append(m)
	return m


## Called by the game every frame: 1 right on a beat, fading to 0.
func set_pulse(p: float) -> void:
	_floor_mat.set_shader_parameter("pulse", p)
	for m in _pulse_mats:
		m.emission_energy_multiplier = 1.0 + p * 2.2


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
			c.pose = "grip"
			origin.add_child(c)
			controllers[side] = c
			c.button_pressed.connect(func(action: String): _on_controller_button(side, action))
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

	var xs := [-0.42, 0.0, 0.42]
	# Upper row: guided workouts. Lower row: free play and calibration.
	for i in WORKOUT_MINUTES.size():
		var kind := "Workout %d" % WORKOUT_MINUTES[i]
		_menu_button("Workout\n%d Min" % WORKOUT_MINUTES[i], Fx.RIGHT, Vector3(xs[i], h * 0.92, -0.6),
			func(): _start_session(kind))
	_menu_button("Rhythmus\nfrei", Fx.LEFT, Vector3(xs[0], h * 0.6, -0.6), func(): _start_session("Rhythmus"))
	_menu_button("Ausweichen\nfrei", Fx.LEFT, Vector3(xs[1], h * 0.6, -0.6), func(): _start_session("Ausweichen"))
	_menu_button("Höhe\nkalibrieren", Fx.GOOD, Vector3(xs[2], h * 0.6, -0.6), _calibrate)

	height_label = Fx.label("", 48, Fx.MUTED, 0.0022)
	height_label.position = Vector3(0, h * 1.03, -3.0)
	menu.add_child(height_label)
	_update_height_label()
	fps_label = Fx.label("", 40, Fx.MUTED, 0.0022)
	fps_label.position = Vector3(0, h * 0.2, -2.0)
	menu.add_child(fps_label)
	diag_label = Fx.label("", 34, Fx.MUTED, 0.0016)
	diag_label.position = Vector3(0, h * 0.32, -1.6)
	menu.add_child(diag_label)

	update_button = PunchButton.new()
	update_button.setup("Update\ninstallieren", Fx.WARN)
	update_button.position = Vector3(0.85, h * 0.76, -0.75)
	update_button.pressed.connect(_start_update)
	update_button.visible = false
	menu.add_child(update_button)
	buttons.append(update_button)
	update_label = Fx.label("", 36, Fx.MUTED, 0.0016)
	update_label.position = Vector3(0, h * 0.26, -1.6)
	menu.add_child(update_label)

	stats_panel = Node3D.new()
	stats_panel.position = Vector3(-1.5, h * 0.62, -1.3)
	stats_panel.rotation_degrees.y = 50.0
	menu.add_child(stats_panel)
	_refresh_stats()


func _menu_button(text: String, color: Color, pos: Vector3, action: Callable) -> void:
	var b := PunchButton.new()
	b.setup(text, color)
	b.position = pos
	b.pressed.connect(action)
	menu.add_child(b)
	buttons.append(b)


## Rebuilds the statistics board: streak, weekly goal and the last 7 days.
func _refresh_stats() -> void:
	for c in stats_panel.get_children():
		c.queue_free()
	var week := store.week_minutes()
	var goal := store.weekly_goal_min
	var text := "STATISTIK\n\nSerie: %d %s\nDiese Woche: %d / %d Min\n%d Trainings · %d kcal gesamt" % [
		store.streak(), "Tag" if store.streak() == 1 else "Tage", int(week), goal,
		store.sessions.size(), int(store.total_kcal())]
	var l := Fx.label(text, 52, Fx.TEXT, 0.0013)
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	l.position = Vector3(0, 0.75, 0)
	stats_panel.add_child(l)

	# Weekly goal progress bar.
	var bar_w := 0.9
	var frac := clampf(week / maxf(1.0, goal), 0.0, 1.0)
	var bg := BoxMesh.new()
	bg.size = Vector3(bar_w, 0.035, 0.01)
	stats_panel.add_child(Fx.mesh(bg, Fx.flat_mat(Color("1e293b")), Vector3(0, 0.28, 0)))
	if frac > 0.0:
		var fg := BoxMesh.new()
		fg.size = Vector3(bar_w * frac, 0.037, 0.012)
		var col := Fx.GOOD if frac >= 1.0 else Fx.RIGHT
		stats_panel.add_child(Fx.mesh(fg, Fx.glow_mat(col, 1.2), Vector3(-bar_w * (1.0 - frac) / 2.0, 0.28, 0.002)))

	# Minutes per day for the last 7 days.
	var days := store.last7()
	var top := 30.0
	for m in days:
		top = maxf(top, m)
	var now := int(Time.get_unix_time_from_system()) + int(Time.get_time_zone_from_system().get("bias", 0)) * 60
	for i in 7:
		var x := -0.39 + i * 0.13
		var hgt := 0.32 * float(days[i]) / top
		var day_name: String = WEEKDAYS[Time.get_date_dict_from_unix_time(now - (6 - i) * 86400)["weekday"]]
		if hgt > 0.0:
			var col := BoxMesh.new()
			col.size = Vector3(0.08, hgt, 0.02)
			var c := Fx.LEFT if i < 6 else Fx.RIGHT
			stats_panel.add_child(Fx.mesh(col, Fx.glow_mat(c, 1.0), Vector3(x, -0.18 + hgt / 2.0, 0)))
		var dl := Fx.label(day_name, 36, Fx.MUTED, 0.0018)
		dl.position = Vector3(x, -0.24, 0)
		stats_panel.add_child(dl)
	var cap := Fx.label("Minuten pro Tag", 36, Fx.MUTED, 0.0018)
	cap.position = Vector3(0, 0.2, 0)
	stats_panel.add_child(cap)


func _build_results() -> void:
	results = Node3D.new()
	add_child(results)
	var panel := Fx.label("", 64, Fx.TEXT, 0.0024)
	panel.name = "Panel"
	panel.position = Vector3(0, player_height * 1.1, -2.6)
	results.add_child(panel)
	var again := PunchButton.new()
	again.setup("Nochmal", Fx.RIGHT)
	again.position = Vector3(-0.25, player_height * 0.8, -0.6)
	again.pressed.connect(func(): _start_session(session.get("kind", "Workout 10")))
	results.add_child(again)
	buttons.append(again)
	var back := PunchButton.new()
	back.setup("Menü", Fx.LEFT)
	back.position = Vector3(0.25, player_height * 0.8, -0.6)
	back.pressed.connect(_back_to_menu)
	results.add_child(back)
	buttons.append(back)


func _show(node: Node3D) -> void:
	menu.visible = node == menu
	results.visible = node == results
	pause_menu.visible = node == pause_menu


func _build_pause_menu() -> void:
	pause_menu = Node3D.new()
	add_child(pause_menu)
	var h := player_height
	var title := Fx.label("PAUSE", 160, Fx.TEXT, 0.003)
	title.position = Vector3(0, h * 1.2, -2.6)
	pause_menu.add_child(title)
	var items := [
		["Weiter", Fx.GOOD, _resume],
		["Block\nüberspringen", Fx.LEFT, _skip_block],
		["Beenden", Fx.BAD, _end_session_early],
	]
	for i in items.size():
		var b := PunchButton.new()
		b.setup(items[i][0], items[i][1])
		b.position = Vector3(-0.42 + i * 0.42, h * 0.8, -0.6)
		b.pressed.connect(items[i][2])
		pause_menu.add_child(b)
		buttons.append(b)


func _pause() -> void:
	if game == null or game.paused or game.done:
		return
	game.set_paused(true)
	select_sfx.play()
	_show(pause_menu)


func _resume() -> void:
	if game == null:
		return
	_show(null)
	game.set_paused(false)


func _skip_block() -> void:
	if game == null:
		return
	_show(null)
	game.set_paused(false)
	game.abort()


## Ends the whole session now; what was played so far still counts.
func _end_session_early() -> void:
	if game == null:
		return
	_show(null)
	game.set_paused(false)
	session["index"] = session["blocks"].size()
	game.abort()


func _calibrate() -> void:
	select_sfx.play()
	if not desktop:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
		# Eye height is about 93 % of body height.
		player_height = clampf(head.position.y / 0.93, 1.2, 2.2)
	_update_height_label()


func _update_height_label() -> void:
	height_label.text = "Körpergröße: %.2f m · gerade hinstellen und kalibrieren" % player_height


func _back_to_menu() -> void:
	_refresh_stats()
	_show(menu)


func _tracks_with_role(role: String) -> Array:
	return tracks.filter(func(t): return t["role"] == role)


## A guided workout: warm-up, main blocks with rising then falling
## intensity, cool-down. Blocks are added until the time is filled.
func _plan_workout(minutes: int) -> Array:
	var warm: Dictionary = _tracks_with_role("warmup")[0]
	var cool: Dictionary = _tracks_with_role("cooldown")[0]
	var mains := _tracks_with_role("main")
	if not autotest:
		mains.shuffle()
	var modes := ["rhythmus", "ausweichen", "mix"]
	var budget := minutes * 60.0 - float(warm["length"]) - float(cool["length"])
	var middle: Array = []
	var used := 0.0
	var i := 0
	while used < budget - 30.0:
		var tr: Dictionary = mains[i % mains.size()]
		middle.append({"track": tr, "mode": modes[i % modes.size()], "intensity": 2})
		used += float(tr["length"])
		i += 1
	for k in middle.size():
		var frac := float(k) / middle.size()
		if frac < 0.25:
			middle[k]["intensity"] = 1 if minutes >= 20 else 2
		elif frac < 0.75 and minutes >= 20:
			middle[k]["intensity"] = 3
	return [{"track": warm, "mode": "warmup", "intensity": 1}] + middle + [{"track": cool, "mode": "cooldown", "intensity": 1}]


func _start_session(kind: String) -> void:
	select_sfx.play()
	var blocks: Array = []
	if kind.begins_with("Workout"):
		blocks = _plan_workout(int(kind.split(" ")[1]))
	else:
		var mains := _tracks_with_role("main")
		var mode := "rhythmus" if kind == "Rhythmus" else "ausweichen"
		blocks = [{"track": mains[randi() % mains.size()], "mode": mode, "intensity": 2}]
	session = {"kind": kind, "blocks": blocks, "index": 0, "totals": {}}
	if not desktop and not autotest:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
	_start_block()


func _start_block() -> void:
	_show(null)
	if game:
		game.queue_free()
	var blocks: Array = session["blocks"]
	var idx: int = session["index"]
	var b: Dictionary = blocks[idx]
	var info := ""
	var lead := Game.LEAD_IN
	if blocks.size() > 1:
		info = "%s · Block %d / %d" % [session["kind"], idx + 1, blocks.size()]
		# Short breather between blocks.
		if idx > 0:
			lead = 8.0
	game = Game.new()
	add_child(game)
	game.start(self, b["track"], b["mode"], b["intensity"], info, lead)
	game.finished.connect(_on_block_finished)


func _on_block_finished(stats: Dictionary) -> void:
	print("RESULT ", JSON.stringify(stats))
	var totals: Dictionary = session["totals"]
	for key in stats:
		if key == "title":
			continue
		if key == "max_combo":
			totals[key] = maxi(int(totals.get(key, 0)), int(stats[key]))
		else:
			totals[key] = totals.get(key, 0) + stats[key]
	game.queue_free()
	game = null
	session["index"] += 1
	if session["index"] < session["blocks"].size():
		_start_block()
		return
	_finish_session()


func _finish_session() -> void:
	var t: Dictionary = session["totals"]
	var kind: String = session["kind"]
	var best_before := store.best_score(kind)
	# Very short aborted sessions are not worth a statistics entry.
	if float(t.get("seconds", 0.0)) >= 30.0:
		store.add_session(kind, t)
	if t.is_empty():
		_back_to_menu()
		return
	var hits: int = t["perfect"] + t["good"] + t["ok"]
	var quote := 100.0 * hits / maxf(1.0, t["punches"])
	var record := "  NEUER REKORD!" if t["score"] > best_before else ""
	var text := "%s geschafft!\n\n%d Punkte%s · beste Combo %d\nTreffer %d / %d (%.0f %%) · davon perfekt %d\nKniebeugen %d · ausgewichen %d / %d\nca. %d kcal in %s (grobe Schätzung)\n\nSerie: %d Tage · Woche: %d / %d Min" % [
		kind, t["score"], record, t["max_combo"], hits, t["punches"], quote,
		t["perfect"], t["squats"], t["dodges"], t["obstacles"],
		int(t["kcal"]), Game._fmt(t["seconds"]),
		store.streak(), int(store.week_minutes()), store.weekly_goal_min]
	(results.get_node("Panel") as Label3D).text = text
	print("SESSION %s blocks=%d minutes=%.1f streak=%d week=%.1f saved=%d" % [
		kind, session["blocks"].size(), t["seconds"] / 60.0, store.streak(), store.week_minutes(), store.sessions.size()])
	if autotest:
		if _autotest_queue.is_empty():
			get_tree().quit()
		else:
			_start_session(_autotest_queue.pop_front())
		return
	_show(results)


var _pause_tested := false


func _process(delta: float) -> void:
	# Autotest: pause during block 2, then skip the rest of it.
	if autotest and shot_dir == "" and game and session.get("index", 0) == 1:
		if not _pause_tested and game.song_time > 5.0:
			_pause_tested = true
			_pause()
			print("TEST pause ok=", game.paused, " menu=", pause_menu.visible)
		elif game.paused:
			_skip_block()
			print("TEST skip")
	if menu.visible:
		fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	if shot_dir != "":
		_shots()
	if desktop:
		_desktop_controls(delta)
	elif not autotest:
		_check_controller_poses(delta)
		if game == null or game.paused:
			_gaze_select(delta)
		if menu.visible:
			_update_diagnostics()
	if game == null or game.paused:
		for b in buttons:
			b.check(hands.values(), desktop)
	if game == null:
		set_pulse(0.0)
	for i in _tunnel.size():
		_tunnel[i].rotate_object_local(Vector3.UP, delta * (0.08 if i % 2 == 0 else -0.08))
	if _update_http and _update_http.get_http_client_status() == HTTPClient.STATUS_BODY:
		var total := _update_http.get_body_size()
		if total > 0:
			update_label.text = "Lade Update … %d %%" % (100 * _update_http.get_downloaded_bytes() / total)


func _any_hand_tracked() -> bool:
	for c in controllers.values():
		if (c as XRController3D).get_has_tracking_data():
			return true
	return false


## If a controller gives no pose, try the next pose action. Some runtimes
## only provide some of them for some controllers.
func _check_controller_poses(delta: float) -> void:
	_pose_timer += delta
	if _pose_timer < 1.5:
		return
	_pose_timer = 0.0
	for side in controllers:
		var c: XRController3D = controllers[side]
		if c.get_has_tracking_data():
			continue
		var next: String = POSES[(POSES.find(c.pose) + 1) % POSES.size()]
		c.pose = next


## Trigger (or A/X) while pointing at a ring selects it, as an alternative to punching.
func _on_controller_button(side: String, action: String) -> void:
	if action in ["menu_button", "by_button"]:
		if game and not game.paused:
			_pause()
		elif game and game.paused:
			_resume()
		return
	if (game != null and not game.paused) or not action in ["trigger_click", "ax_button", "select_button"]:
		return
	var c: XRController3D = controllers[side]
	var b := _button_on_ray(c.global_position, -c.global_transform.basis.z)
	if b:
		(hands[side] as Hand).rumble(0.5, 0.06)
		b.press()


func _button_on_ray(from: Vector3, dir: Vector3) -> PunchButton:
	var best: PunchButton = null
	var best_t := INF
	for b in buttons:
		if not b.is_visible_in_tree():
			continue
		var to := b.global_position - from
		var t := to.dot(dir)
		if t <= 0.0:
			continue
		if (to - dir * t).length() < 0.2 and t < best_t:
			best = b
			best_t = t
	return best


## Without tracked controllers, looking at a ring for a moment selects it.
func _gaze_select(delta: float) -> void:
	var target: PunchButton = null
	if not _any_hand_tracked():
		target = _button_on_ray(head.global_position, -head.global_transform.basis.z)
	if target != _gaze_button:
		if _gaze_button:
			_gaze_button.set_focus(0.0)
		_gaze_button = target
		_gaze_time = 0.0
	if target == null:
		return
	_gaze_time += delta
	target.set_focus(minf(1.0, _gaze_time / GAZE_SECONDS))
	if _gaze_time >= GAZE_SECONDS:
		_gaze_time = 0.0
		target.set_focus(0.0)
		select_sfx.play()
		target.press()


## One line per hand: interaction profile, pose in use and tracking state.
func _update_diagnostics() -> void:
	var lines: Array[String] = []
	var info := xr_interface.get_system_info() if xr_interface else {}
	lines.append("Runtime: %s %s" % [info.get("XRRuntimeName", "?"), info.get("XRRuntimeVersion", "")])
	for side in ["L", "R"]:
		var c: XRController3D = controllers.get(side)
		if c == null:
			continue
		var tracker := XRServer.get_tracker(c.tracker) as XRPositionalTracker
		var profile := tracker.profile if tracker and tracker.profile != "" else "kein Profil"
		lines.append("%s: %s · %s · %s" % [
			"Links" if side == "L" else "Rechts", profile.get_file(), c.pose,
			"getrackt" if c.get_has_tracking_data() else "NICHT getrackt"])
	if not _any_hand_tracked():
		lines.append("Ohne Controller: einen Ring %.1f s anschauen" % GAZE_SECONDS)
	var text := "\n".join(lines)
	if text != _diag_text:
		_diag_text = text
		diag_label.text = text
		print("Kinetik Diagnose: ", text.replace("\n", " | "))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_P] and game:
		if game.paused:
			_resume()
		else:
			_pause()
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
		["menu", "", "", 0.0],
		["rhythmus", "neon_puls", "rhythmus", 22.15],
		["ausweichen", "tiefgang", "ausweichen", -1.0],
		["ziele", "gallery", "", 0.0],
	]
	if _shot_step >= steps.size():
		get_tree().quit()
		return
	var step: Array = steps[_shot_step]
	if step[1] == "gallery":
		if _gallery == null:
			_frames = 0
			_show(null)
			head.position = Vector3(0, player_height * 0.93, 0)
			head.rotation_degrees.x = -8.0
			_gallery = Node3D.new()
			add_child(_gallery)
			var kinds := [["L", "jab"], ["R", "jab"], ["L", "hook"], ["R", "hook"], ["L", "upper"], ["R", "upper"]]
			for i in kinds.size():
				var t := Target.new()
				t.setup(kinds[i][0], kinds[i][1], 0.0)
				t.position = Vector3([-1.15, -0.8, -0.2, 0.2, 0.75, 1.15][i], player_height * 0.85, -1.6)
				_gallery.add_child(t)
				var l := Fx.label({"jab": "gerade", "hook": "Haken", "upper": "Aufwärts"}[kinds[i][1]], 40, Fx.TEXT, 0.0012)
				l.position = t.position + Vector3(0, 0.22, 0)
				_gallery.add_child(l)
		elif _frames == 10:
			_save_shot(step[0])
		return
	if step[1] == "":
		# Step back a little so the whole menu fits the flat screenshot.
		head.position = Vector3(0.25, player_height * 0.93, 1.0)
		if _frames == 30:
			_save_shot(step[0])
		return
	if game == null:
		var track: Dictionary = tracks.filter(func(t): return t["id"] == step[1])[0]
		game = Game.new()
		add_child(game)
		_show(null)
		game.start(self, track, step[2], 3)
		return
	var when: float = step[3]
	if when < 0.0:
		# Just before the first tilted barrier reaches the player.
		for e in game.events:
			if e["type"] == "slant":
				when = float(e["t"]) - 0.45
				break
	if game.song_time >= when and not _shooting:
		_save_shot(step[0])


## Example history so the screenshot shows a filled statistics board.
func _seed_demo_stats() -> void:
	var demo := {"perfect": 150, "good": 20, "ok": 5, "score": 90000, "punches": 190, "squats": 30, "kcal": 120.0}
	for d in [6, 5, 3, 2, 1]:
		var s := demo.duplicate()
		s["seconds"] = 600.0 + d * 240.0
		store.add_session("Workout 20", s)
		store.sessions[-1]["date"] = StatsStore.day_offset(d)
	store.save()


var _shooting := false
var _gallery: Node3D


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


# ---------------------------------------------------------------- updates

func _load_version() -> void:
	if FileAccess.file_exists("res://version.json"):
		var v: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://version.json"))
		if v is Dictionary:
			version = v
	update_label.text = "Build %s (%s)" % [version["build"], version["commit"]] if int(version["build"]) > 0 else "Entwicklerversion"


func _update_asset_name() -> String:
	return "kinetik-steamframe.arm64" if OS.has_feature("arm64") else "kinetik-pc-linux.x86_64"


## Asks GitHub for the newest release. Only exported builds update themselves.
func _check_update() -> void:
	if autotest or OS.has_feature("editor") or int(version["build"]) == 0:
		return
	var http := HTTPRequest.new()
	add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, body: PackedByteArray):
		http.queue_free()
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			update_label.text += " · Update-Prüfung nicht möglich (%d)" % code
			print("Kinetik: Update-Prüfung nicht möglich (%d / %d)" % [result, code])
			return
		var rel: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not rel is Dictionary:
			return
		var latest := int(String(rel.get("tag_name", "")).trim_prefix("build-"))
		if latest <= int(version["build"]):
			update_label.text += " · aktuell"
			print("Kinetik: Build %d ist aktuell" % int(version["build"]))
			return
		for asset in rel.get("assets", []):
			if asset.get("name", "") == _update_asset_name():
				_update_url = asset["browser_download_url"]
				update_button.visible = true
				update_label.text += " · Update auf Build %d verfügbar" % latest
				print("Kinetik: Update auf Build %d verfügbar" % latest)
				if OS.get_environment("KINETIK_UPDATE_AUTO") == "1":
					_start_update())
	# KINETIK_UPDATE_API lets tests point the updater at a local server.
	var api := OS.get_environment("KINETIK_UPDATE_API")
	if api == "":
		api = "https://api.github.com"
	http.request("%s/repos/%s/releases/latest" % [api, UPDATE_REPO],
		["User-Agent: kinetik-game", "Accept: application/vnd.github+json"])


## Downloads the new build next to the running one, swaps it in and restarts.
func _start_update() -> void:
	if _update_url == "" or _update_http:
		return
	var exe := OS.get_executable_path()
	var tmp := exe + ".download"
	_update_http = HTTPRequest.new()
	_update_http.download_file = tmp
	add_child(_update_http)
	update_label.text = "Lade Update …"
	_update_http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray):
		_update_http.queue_free()
		_update_http = null
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			update_label.text = "Update fehlgeschlagen (%d / %d)" % [result, code]
			DirAccess.remove_absolute(tmp)
			return
		OS.execute("chmod", ["+x", tmp])
		# Linux allows replacing a running executable by renaming over it.
		if DirAccess.rename_absolute(tmp, exe) != OK:
			update_label.text = "Update geladen, aber %s ist nicht beschreibbar" % exe.get_base_dir()
			return
		update_label.text = "Update installiert, starte neu …"
		print("Kinetik: Update installiert, starte neu")
		# Wait briefly so this process has released its VR session first.
		OS.create_process("/bin/sh", PackedStringArray(["-c", "sleep 2; exec \"$0\" \"$@\"", exe]) + OS.get_cmdline_args())
		get_tree().quit())
	_update_http.request(_update_url, ["User-Agent: kinetik-game"])
