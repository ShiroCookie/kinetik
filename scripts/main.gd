extends Node3D
## Entry point: sets up VR (or a desktop fallback), the arena, the menus
## (menus.gd) and runs sessions. Everything is built from code so the scene file
## stays tiny.
##
## Desktop controls (no headset): mouse = aim, left/right click = punch with
## left/right hand or choose in the menu, C = squat, A / D = lean left / right, Space = guard,
## Esc = pause.

const CHALLENGE := "Tages-Challenge"

## Pose actions to try, in order, if a controller delivers no tracking data.
const POSES := ["grip", "aim", "default"]
const GAZE_SECONDS := 1.5
## GitHub repository whose releases the game updates itself from.
const UPDATE_REPO := "ShiroCookie/kinetik"
const MIN_REFRESH := 72.0

var xr_interface: XRInterface
var desktop := true
var autotest := false
var idle_test := false
var player_height := 1.75
const MIN_HEIGHT := 1.2
const MAX_HEIGHT := 2.2
const EYE_SECONDS := 3.0
## Seconds without a head in the headset until the workout pauses.
const OFF_SECONDS := 1.0
## Measuring the body ends after so many seconds, also if nobody holds the arms out.
const LONGEST_MEASURING := 9.0
## True while the player should stand straight for the measurement.
var measuring := false
## True while the player holds the fists out, see align_fists().
var aligning := false
var _reach: Reach
var _reach_done := false
var _menus_outdated := false
var _eyes := []
var _eyes_time := 0.0
## The start of a workout that waits for answer_player().
var _waiting := Callable()
## Trigger state per hand, and the slider it is dragging.
var _pulled := {}
var _dragging := {}
var origin: XROrigin3D
var head: Node3D
var hands := {}
var controllers := {}
## Second pose per controller, for pointing at the menu, and its beam.
var aims := {}
var pointers := {}
var menus: Menus
var driver: DriverTune
var bench: Benchmark
var settings := Settings.new()
var version := {"build": 0, "commit": "dev"}
var _update_url := ""
var _update_http: HTTPRequest
## Seconds and bytes of the running download.
var _loaded := []
var arena: Arena
var _diag_text := ""
var _pose_timer := 0.0
var _gaze_button: PunchButton
var _gaze_time := 0.0
var game: Game
var _ui_sfx := {}
## Menu music and song previews.
var menu_music: AudioStreamPlayer
var _preview := {}
var tracks: Array = []
var store := StatsStore.new()
var coach: Coach
## The running session: one or more blocks (track + mode + intensity).
var session := {}
var _autotest_queue: Array = []
## For each block with a finale: did it end as expected?
var _finales: Array[bool] = []
var shot_dir := ""
## --look=glove,orb,obstacle: other looks for the pictures, see Skins.
var _shot_look: PackedStringArray = []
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
		elif a.begins_with("--look="):
			_shot_look = a.substr(7).split(",")
	tracks = JSON.parse_string(FileAccess.get_file_as_string("res://music/tracks.json"))
	if autotest:
		# Tests never touch the player's real statistics.
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://kinetik_stats_test.json"))
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://kinetik_settings_test.json"))
		store.load_file("user://kinetik_stats_test.json")
		settings.load_file("user://kinetik_settings_test.json")
		if shot_dir != "":
			_seed_demo_stats()
	else:
		store.load_file()
		settings.load_file()
	apply_smoothing()
	if settings.height > 0.0:
		player_height = settings.height
	if _shot_look.size() == 3:
		settings.glove = _shot_look[0]
		settings.orb = _shot_look[1]
		settings.obstacle = _shot_look[2]
	Lang.setup("en" if "--english" in args else settings.language)
	coach = Coach.new()
	coach.language = settings.coach
	add_child(coach)
	settings.apply_look()
	_setup_xr()
	arena = Arena.new()
	add_child(arena)
	arena.world = settings.world
	_build_player()
	settings.apply_audio()
	for id: String in ["select", "back", "finish"]:
		var sound := AudioStreamPlayer.new()
		sound.stream = load("res://sfx/%s.wav" % id)
		sound.bus = &"Sfx"
		sound.volume_db = -6.0
		add_child(sound)
		_ui_sfx[id] = sound
	menu_music = AudioStreamPlayer.new()
	menu_music.bus = &"Music"
	add_child(menu_music)
	driver = DriverTune.new()
	add_child(driver)
	driver.setup(self)
	var again := driver.boot()
	bench = Benchmark.new()
	add_child(bench)
	bench.setup(self)
	menus = Menus.new()
	add_child(menus)
	menus.setup(self)
	open_page("main")
	if driver.testing():
		open_page("settings")
		menus.show_tab("Akku")
	if again:
		return
	_load_version()
	_check_update()
	if shot_dir != "":
		desktop = false
		(head as Camera3D).current = true
		head.rotation_degrees.x = -14.0
	elif autotest:
		desktop = false
		_autotest_queue = [start_challenge]
		# Every challenge twist at the highest level, whatever today's one is.
		var mains := _tracks_with_role("main")
		for id: String in MapGen.MODIFIERS:
			var n := _autotest_queue.size()
			var block := {"track": mains[n % mains.size()], "mode": "mix", "intensity": 4}
			_autotest_queue.append(func():
				# Each one in another look.
				settings.orb = Skins.ORBS.keys()[n % Skins.ORBS.size()]
				settings.obstacle = Skins.OBSTACLES.keys()[n % Skins.OBSTACLES.size()]
				settings.glove = Skins.GLOVES.keys()[n % Skins.GLOVES.size()]
				apply_look()
				_start_session("Test " + id, [block], {"modifier": id, "seed": 7, "poses": true}))
		_autotest_queue.append(func(): _start_session("Test Kombis", [{"track": mains[1], "mode": "kombi", "intensity": 4}], {"seed": 7}))
		_autotest_queue.append(func(): _start_session("Test Posen", [{"track": mains[0], "mode": "posen", "intensity": 3}], {"seed": 7}))
		_test_menus()
		# A weak punch from last time, so the workout is played with a focus.
		store.technique = {"L_hook": [40.0, 24.0]}
		await bench.test()
		start_workout(10)
	elif "--messlauf" in args:
		# In the headset as soon as it is worn.
		(get_tree().process_frame if desktop else xr_interface.session_focussed).connect(bench.start, CONNECT_ONE_SHOT)


func _setup_xr() -> void:
	xr_interface = XRServer.find_interface("OpenXR")
	if autotest or xr_interface == null or not xr_interface.is_initialized():
		print("Kinetik: kein VR-Headset gefunden, Desktop-Modus")
		return
	desktop = false
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	# The headset paces frames, so the monitor's vsync must not slow us down.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().use_xr = true
	xr_interface.session_begun.connect(_on_xr_session_begun)
	xr_interface.refresh_rate_changed.connect(_on_refresh_rate)
	xr_interface.user_presence_changed.connect(_on_worn)
	# System menu opened, or the runtime stops because the headset is off: pause the workout.
	xr_interface.session_focussed.connect(func(): _xr_focused = true)
	xr_interface.session_visible.connect(func(): _xr_focused = false)
	xr_interface.session_visible.connect(_pause)
	xr_interface.session_stopping.connect(_pause)
	xr_interface.session_stopping.connect(_cap_framerate)
	_cap_framerate()
	apply_foveation()
	print("Kinetik: OpenXR aktiv")


## Foveated rendering. The Mobile renderer needs the VRS mode for it, the level
## alone does nothing. Follows the eyes if the headset can track them.
func apply_foveation() -> void:
	if desktop or autotest:
		return
	xr_interface.foveation_level = settings.foveation
	get_viewport().vrs_mode = Viewport.VRS_XR if settings.foveation > 0 else Viewport.VRS_DISABLED


## Time the graphics chip needs per frame, and what is really running.
func graphics_info() -> String:
	var hz := Engine.physics_ticks_per_second
	var info := tr("GPU %.1f ms von %.1f") % [RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), 1000.0 / hz]
	# Which driver it is matters for the speed: "Turnip" is the open one for Adreno.
	info += " · " + RenderingServer.get_video_adapter_name()
	if driver.result() != "":
		info = driver.result() + "\n" + info
	if desktop or autotest:
		return info
	info += " · %d × %d · %d Hz\n" % [xr_interface.get_render_target_size().x, xr_interface.get_render_target_size().y, hz]
	if absf(hz - settings.refresh) > 1.5:
		if not OS.has_feature("arm64"):
			return info + tr("%d Hz bietet das Headset hier nicht an") % settings.refresh
		return info + (tr("%d Hz ab dem nächsten Start von SteamVR") if _wish_saved else tr("%d Hz bitte in SteamVR einstellen")) % settings.refresh
	if not xr_interface.is_foveation_supported():
		return info + tr("Foveated geht hier nicht")
	return info + (tr("Foveated folgt dem Blick") if xr_interface.is_eye_gaze_interaction_supported() else tr("Foveated mit fester Mitte"))


## The headset sets the pace of the frames, but only while its session runs.
## Without this cap the game would run as fast as it can until then. Not a lambda:
## the signal also comes while the game quits, a lambda crashes there.
func _cap_framerate() -> void:
	Engine.max_fps = int(MIN_REFRESH)


func _on_xr_session_begun() -> void:
	_worn = true
	Engine.max_fps = 0
	_power_saving = false  # a new session starts with the normal levels
	apply_resolution()
	apply_refresh()
	apply_power()


## After choosing a preset.
func apply_graphics() -> void:
	apply_resolution()
	apply_smoothing()
	apply_foveation()
	apply_refresh()


## The saving preset also asks for lower clock rates. Runtimes that don't know
## XR_EXT_performance_settings ignore it.
func apply_power() -> void:
	var saving := settings.preset() == "Sparsam"
	if desktop or autotest or saving == _power_saving:
		return
	_power_saving = saving
	if xr_interface.has_method("set_gpu_level") and xr_interface.has_method("set_cpu_level"):
		var level := OpenXRInterface.PERF_SETTINGS_LEVEL_SUSTAINED_LOW if saving else OpenXRInterface.PERF_SETTINGS_LEVEL_SUSTAINED_HIGH
		xr_interface.set_gpu_level(level)
		xr_interface.set_cpu_level(level)


## Pixels per eye. The size changes at once, no restart needed.
func apply_resolution() -> void:
	if desktop or autotest:
		return
	# What the runtime suggests, without our own factor.
	var suggested: float = xr_interface.get_render_target_size().x / xr_interface.render_target_size_multiplier
	if suggested > 0.0:
		xr_interface.render_target_size_multiplier = settings.resolution / suggested if settings.resolution > 0 else 1.0
		print("Kinetik: Auflösung %s je Auge (vorgeschlagen: %d breit)" % [xr_interface.get_render_target_size(), suggested])


func apply_smoothing() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_4X if settings.smoothing > 2 else Viewport.MSAA_2X


## Asks the headset for the chosen refresh rate or the closest one below, but
## for at least 72 Hz.
func apply_refresh() -> void:
	if desktop or autotest:
		return
	var rates: Array = xr_interface.get_available_display_refresh_rates()
	var chosen := 0.0
	for r in rates:
		var rate := float(r)
		if rate >= MIN_REFRESH - 1.0 and rate <= settings.refresh + 1.0 and rate > chosen:
			chosen = rate
	if chosen == 0.0:
		for r in rates:
			chosen = maxf(chosen, float(r))
	if chosen > 0.0:
		xr_interface.display_refresh_rate = chosen
	if OS.has_feature("arm64") and not OS.has_feature("editor"):
		_wish_saved = Settings.write_steamvr_wish(OS.get_executable_path().get_base_dir(), settings.refresh)
	_on_refresh_rate(xr_interface.display_refresh_rate)
	print("Kinetik: Bildwiederholrate %s Hz (verfügbar: %s)" % [xr_interface.display_refresh_rate, rates])


func _on_refresh_rate(rate: float) -> void:
	if rate > 0.0:
		Engine.physics_ticks_per_second = int(roundf(rate))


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
			c.button_pressed.connect(_on_controller_button)
			var h := Hand.new()
			h.setup(side, c)
			if autotest:
				h.manual = not idle_test
				origin.add_child(h)
			else:
				c.add_child(h)
			hands[side] = h
			var aim := XRController3D.new()
			aim.tracker = c.tracker
			aim.pose = "aim"
			origin.add_child(aim)
			aims[side] = aim
			_add_pointer(side)
		if not autotest:
			_fit_hands()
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
			h.manual = autotest and not idle_test
			origin.add_child(h)
			hands[side] = h
		_add_pointer("L")


func _add_pointer(side: String) -> void:
	pointers[side] = Pointer.new(Fx.LEFT if side == "L" else Fx.RIGHT)
	add_child(pointers[side])


## After a change in the settings: new gloves at once, orbs and obstacles from
## the next one on.
func apply_look() -> void:
	settings.apply_look()
	for h: Hand in hands.values():
		h.set_look(settings.glove)
	if not desktop and not autotest:
		_fit_hands()


## Puts the gloves on the controllers.
func _fit_hands() -> void:
	for side: String in hands:
		var pose := String(controllers[side].pose)
		hands[side].fit_to(pose, settings.glove_lean, settings.fit.get(pose + "_" + side, []))


## Shows a menu page and the music that belongs to it.
func open_page(id: String) -> void:
	if _menus_outdated and id != "settings":
		_menus_outdated = false
		menus.rebuild.call_deferred()
	if id != "free":
		_preview = {}
		arena.set_theme("menu")
		_play_menu_music()
	menus.show_page(id)


func play_ui(sound: String) -> void:
	(_ui_sfx[sound] as AudioStreamPlayer).play()


func _play_menu_music() -> void:
	var stream: AudioStreamOggVorbis = load("res://music/menu.ogg")
	if menu_music.stream == stream and menu_music.playing:
		return
	stream.loop = true
	menu_music.stream = stream
	menu_music.volume_db = -30.0
	menu_music.play()
	create_tween().tween_property(menu_music, "volume_db", -4.0, 1.5)


## Plays the liveliest part of a song while it is selected on the free play page.
func preview(track: Dictionary, mode: String) -> void:
	arena.set_theme(mode)
	if _preview == track and menu_music.playing:
		return
	_preview = track
	var bar := 0
	for s in track["sections"]:
		if int(s["energy"]) >= 2 or track["role"] == "cooldown" and int(s["energy"]) == 1:
			break
		bar += int(s["bars"])
	menu_music.stream = Game.make_stream(track, 0.0)
	menu_music.volume_db = -3.0
	menu_music.play(bar * 240.0 / float(track["bpm"]))


## Lets the arena move to the previewed song.
func _update_preview() -> void:
	if _preview.is_empty():
		arena.set_idle()
		return
	if not menu_music.playing:
		menu_music.play()
	var beats := menu_music.get_playback_position() * float(_preview["bpm"]) / 60.0
	arena.set_beat(exp(-fposmod(beats, 1.0) * 4.5), beats, 4.0)


func _pause() -> void:
	if bench.game:
		bench.stop()
		return
	if game == null or game.paused or game.done:
		return
	game.set_paused(true)
	coach.hush()
	play_ui("select")
	menus.show_page("pause")


## The sensor in the headset. It may slip for a moment while jumping or ducking,
## so only a second without a head counts.
func _on_worn(worn: bool) -> void:
	_worn = worn
	if worn:
		# Maybe somebody else: what was seen before does not count.
		_eyes.clear()
		_eyes_time = 0.0
		return
	await get_tree().create_timer(OFF_SECONDS).timeout
	if not _worn and game:
		_pause()


func resume() -> void:
	if game == null:
		return
	menus.show_page("")
	game.set_paused(false)


func skip_block() -> void:
	if game == null:
		return
	resume()
	game.abort()


## Ends the whole session now; what was played so far still counts.
func end_session_early() -> void:
	if game == null:
		return
	resume()
	session["index"] = session["blocks"].size()
	session["quit"] = true
	game.abort()


## Measures body height and arms from headset and controllers and rebuilds the menus to fit.
## Takes a few seconds, because people look down at the button they press.
func calibrate() -> void:
	if measuring:
		return
	if not desktop and not autotest:
		measuring = true
		_reach = Reach.new(clampf(head.position.y / 0.93, MIN_HEIGHT, MAX_HEIGHT))
		_reach_done = false
		var time := 0.0
		# Whoever is still raising the arms gets more time, otherwise they come out too short.
		while time < EYE_SECONDS + 1.0 or not _reach_done and time < LONGEST_MEASURING:
			await get_tree().process_frame
			time += get_process_delta_time()
		measuring = false
		if game or bench.game:
			# A workout has begun meanwhile: nothing may move now.
			return
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
		if _other_player():
			settings.swap_body(_eye_height())
		_measure_height()
		if _reach.arm > 0.0:
			set_arm(_reach.arm)
		play_ui("finish")
	menus.rebuild.call_deferred()


## Turns the gloves so that they fit the player's fists: both arms straight ahead,
## backs of the hands up, still for a moment.
func align_fists() -> void:
	if aligning or desktop or autotest:
		return
	aligning = true
	menus.fit_note("Beide Fäuste gerade nach vorn\nstrecken, Handrücken nach oben …")
	var time := 0.0
	var still := 0.0
	# A moment to put the arms up after pressing the button.
	while still < 0.8 and time < LONGEST_MEASURING:
		await get_tree().process_frame
		var delta := get_process_delta_time()
		time += delta
		still = still + delta if time > 1.2 and _arms_ahead() else 0.0
	aligning = false
	if still >= 0.8:
		for side: String in controllers:
			var c: XRController3D = controllers[side]
			settings.fit[String(c.pose) + "_" + side] = Hand.fit_from(c.global_basis, _shoulder(side), c.global_position)
		settings.glove_lean = int(Hand.USUAL_LEAN)
		settings.save()
		_fit_hands()
		play_ui("finish")
		menus.fit_note("Passt! Fein einstellen kannst\ndu links mit dem Winkel.")
		menus.refresh_lean()
	else:
		menus.fit_note("Nicht erkannt. Bitte noch einmal,\nArme lang nach vorn und ruhig.")


## Where the player holds the fists, seen from the head, without the height.
func _ahead() -> Vector3:
	var middle: Vector3 = (hands["L"].global_position + hands["R"].global_position) / 2.0 - head.global_position
	middle.y = 0.0
	return middle


func _shoulder(side: String) -> Vector3:
	var ahead := _ahead().normalized()
	return head.global_position + Vector3.DOWN * Reach.BELOW * player_height - ahead * Reach.BEHIND * player_height \
		+ ahead.cross(Vector3.UP) * Reach.SHOULDER.x * player_height * (-1.0 if side == "L" else 1.0)


## Both arms are long, ahead, at the height of the shoulders and still.
func _arms_ahead() -> bool:
	for side: String in hands:
		var way: Vector3 = hands[side].global_position - _shoulder(side)
		if way.length() < 0.25 * player_height or absf(way.y) > 0.35 * way.length() or hands[side].velocity.length() > 0.25:
			return false
	return _ahead().length() > 0.2 * player_height


## Height set by hand. The menus move once the settings are closed, so they
## don't slip away under the pointer.
func set_height(metres: float) -> void:
	player_height = clampf(metres, MIN_HEIGHT, MAX_HEIGHT)
	settings.height = player_height
	_menus_outdated = true


## Shoulder to fist in metres: measured, set by hand or guessed from the height.
func arm_length() -> float:
	return settings.arm if settings.arm > 0.0 else Reach.usual(player_height)


## Should the warm-up, or the cool-down without one, measure the arms first?
func arm_unknown() -> bool:
	return settings.arm <= 0.0 and not desktop and not autotest


func set_arm(metres: float) -> void:
	settings.arm = metres
	settings.save()


## Are the eyes clearly higher or lower than those of the last player?
func _other_player() -> bool:
	var eye := _eye_height()
	return eye > 0.0 and settings.eye > 0.0 and _eyes_time > 1.5 and absf(eye - settings.eye) > Settings.SAME_EYE


## The answer to the page "player", then the workout starts. Only asked, never
## decided alone: sitting or a new floor height look the same from here.
func answer_player(other: bool) -> void:
	var eye := _eye_height()
	if eye > 0.0:
		if not other:
			settings.eye = eye
		elif settings.swap_body(eye):
			player_height = clampf(settings.height, MIN_HEIGHT, MAX_HEIGHT)
		else:
			_measure_height()
	settings.save()
	if other:
		menus.rebuild()
	var start := _waiting
	_waiting = Callable()
	if start.is_valid():
		start.call()


## Remembers the eye heights of the last seconds.
func _watch_eyes(delta: float) -> void:
	_eyes.append([head.position.y, delta])
	_eyes_time += delta
	while _eyes_time > EYE_SECONDS and _eyes.size() > 1:
		_eyes_time -= _eyes.pop_front()[1]


## Eye height standing straight, 0 = unknown.
func _eye_height() -> float:
	# Nearly the highest value of the last seconds: looking down or bending
	# lowers the eyes, standing straight is what counts.
	var ys := _eyes.map(func(e): return e[0])
	ys.sort()
	var eye: float = ys[int((ys.size() - 1) * 0.9)] if not ys.is_empty() else head.position.y
	# Eye height is about 93 % of body height. Ignore a headset lying around.
	return eye if eye >= 1.0 else 0.0


func _measure_height() -> void:
	var eye := _eye_height()
	if eye == 0.0:
		return
	settings.eye = eye
	player_height = clampf(eye / 0.93, MIN_HEIGHT, MAX_HEIGHT)
	settings.height = player_height
	settings.save()


func _tracks_with_role(role: String) -> Array:
	return tracks.filter(func(t): return t["role"] == role)


## Workouts up to so many minutes get a short cool-down.
const SHORT := 10


## A guided workout: warm-up, main blocks with rising then falling
## intensity, cool-down. Blocks are added until the time is filled.
## only: just these modes, if the settings allow them. shift: easier or harder.
func _plan_workout(minutes: int, only: Array = [], shift := 0) -> Array:
	var warm: Dictionary = _tracks_with_role("warmup")[0]
	var cool: Dictionary = _tracks_with_role("cooldown")[0]
	if minutes <= SHORT:
		cool = CalmMap.shorter(cool)
	var mains := _tracks_with_role("main")
	if not autotest:
		mains.shuffle()
	var modes := ["rhythmus", "ausweichen", "kombi", "mix", "posen"].filter(func(m: String):
		return {"ausweichen": settings.dodging, "mix": settings.dodging, "kombi": settings.combos, "posen": settings.poses}.get(m, true))
	if modes.any(func(m): return m in only):
		modes = modes.filter(func(m): return m in only)
	elif minutes < SHORT:
		# Only two songs: different ones each time, with more than punches.
		if modes.size() > 2:
			modes.erase("rhythmus")
		if not autotest:
			modes.shuffle()
	var before := [{"track": warm, "mode": "warmup", "intensity": 1}] if settings.warmup else []
	var after := [{"track": cool, "mode": "cooldown", "intensity": 1}] if settings.cooldown else []
	var budget := minutes * 60.0
	for b: Dictionary in before + after:
		budget -= float(b["track"]["length"])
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
	if minutes < SHORT:
		middle[-1]["intensity"] = 3
	for b in middle:
		b["intensity"] = clampi(int(b["intensity"]) + settings.level - 2 + shift, 1, 4)
	return before + middle + after


func start_workout(minutes: int) -> void:
	_start_session("Workout %d" % minutes, _plan_workout(minutes), {"adaptive": settings.adaptive, "without": settings.without()})


## Four weeks with three trainings each: [minutes, what to train]. The first week
## is easier, the last one harder than the level in the settings.
const PLAN := [
	[10, "arme"], [10, "beine"], [15, "alles"],
	[15, "arme"], [15, "beine"], [20, "alles"],
	[20, "arme"], [20, "beine"], [25, "alles"],
	[25, "arme"], [25, "beine"], [30, "alles"],
]
const PLAN_NAME := "Trainingsplan"
const FOCUS := {"arme": ["rhythmus", "kombi"], "beine": ["ausweichen", "mix", "posen"], "alles": []}


func plan_step() -> int:
	return store.plan_step % PLAN.size()


func start_plan() -> void:
	var step := plan_step()
	var blocks := _plan_workout(PLAN[step][0], FOCUS[PLAN[step][1]], [-1, 0, 0, 1][step / 3])
	_start_session(PLAN_NAME, blocks, {"adaptive": settings.adaptive, "without": settings.without()})


func start_free() -> void:
	_start_session(menus.free_kind(), [{"track": tracks[menus.free_track],
		"mode": Menus.FREE_MODES[menus.free_mode], "intensity": menus.free_level}],
		{"without": settings.without()})


func start_challenge() -> void:
	var c := challenge()
	_start_session(CHALLENGE, [{"track": c["track"], "mode": "mix", "intensity": 3}],
		{"modifier": c["modifier"], "seed": c["seed"], "without": settings.without()})


## Today's challenge: song, twist and beat map follow from the date, so it is
## the same for everybody and all day long.
func challenge() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = StatsStore.today().hash()
	var mains := _tracks_with_role("main")
	var id: String = MapGen.MODIFIERS.keys()[rng.randi() % MapGen.MODIFIERS.size()]
	return {"track": mains[rng.randi() % mains.size()], "modifier": id, "seed": rng.randi(),
		"name": MapGen.MODIFIERS[id][0], "text": MapGen.MODIFIERS[id][1]}


func repeat_session() -> void:
	_start_session(session["kind"], session["blocks"], session["options"])


## blocks: [{track, mode, intensity}]. options: see Game.start().
func _start_session(kind: String, blocks: Array, options := {}) -> void:
	if not desktop and not autotest:
		if _other_player():
			_waiting = _start_session.bind(kind, blocks, options)
			menus.show_page("player")
			return
		if settings.eye == 0.0:
			settings.eye = _eye_height()
			settings.save()
	session = {"kind": kind, "blocks": blocks, "options": options, "index": 0, "totals": {}, "carry": 0,
		"technique": Technique.new(), "before": store.technique.duplicate(true)}
	menu_music.stop()
	_preview = {}
	if not desktop and not autotest:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
		if settings.height == 0.0:
			_measure_height()
			menus.rebuild.call_deferred()
	_start_block()


func _start_block() -> void:
	menus.show_page("")
	if game:
		game.queue_free()
	var blocks: Array = session["blocks"]
	var idx: int = session["index"]
	var b: Dictionary = blocks[idx]
	var info := ""
	var lead := Game.LEAD_IN
	if blocks.size() > 1:
		info = "%s · Block %d / %d" % [tr(session["kind"]), idx + 1, blocks.size()]
		# Short breather between blocks.
		if idx > 0:
			lead = 8.0
			# The quiet moment after the finale is a part of it.
			if blocks[idx - 1]["mode"] not in ["warmup", "cooldown"]:
				lead -= Finale.CALM
	if b["mode"] in ["warmup", "cooldown"] and arm_unknown():
		# Time to stretch out the arms once, see Calm.
		lead = 10.0
	game = Game.new()
	add_child(game)
	arena.set_theme(b["mode"])
	var intensity: int = b["intensity"]
	if b["mode"] not in ["warmup", "cooldown"]:
		intensity = clampi(intensity + int(session["carry"]), 1, 4)
	if blocks.size() > 1:
		if blocks.size() >= 4 and idx == blocks.size() / 2:
			coach.say("half")
		coach.say(b["mode"])
	# The last block before the cool-down or the end gets the biggest finale.
	var last: bool = idx + 1 >= blocks.size() or blocks[idx + 1]["mode"] == "cooldown"
	game.start(self, b["track"], b["mode"], intensity, info, lead, session["options"].merged({"grand": last, "focus": _focus(b["mode"])}))
	game.finished.connect(_on_block_finished)


## The punch to practise in the next block. The challenge stays the same for everybody.
func _focus(mode: String) -> String:
	if not settings.focus or mode in ["warmup", "cooldown"] or session["options"].get("modifier", "") != "":
		return ""
	return Technique.weakest(store.technique)


func _on_block_finished(stats: Dictionary) -> void:
	print("RESULT ", JSON.stringify(stats))
	# Warm-up punches are meant to be light, they say nothing about technique.
	if game.calm == null:
		print("TECHNIK focus=", game.focus, " ", JSON.stringify(game.technique.short()))
		session["technique"].add(game.technique)
		store.learn(game.technique)
	if autotest and game.finale and game.finale.active:
		# The autopilot bursts it in time, without punches it bursts at the end.
		var f := game.finale
		var early: bool = f.burst_at >= 0.0 and f.burst_at < game.length and f.hits == f.need
		var late: bool = f.burst_at >= game.length and f.hits == 0
		_finales.append(late if idle_test else early)
	var totals: Dictionary = session["totals"]
	for key in stats:
		if key == "title":
			continue
		if key == "max_combo":
			totals[key] = maxi(int(totals.get(key, 0)), int(stats[key]))
		elif key == "top_speed":
			totals[key] = maxf(totals.get(key, 0.0), stats[key])
		else:
			totals[key] = totals.get(key, 0) + stats[key]
	# If the level was adapted, the next block starts from there.
	if game.adaptive:
		session["carry"] = clampi(int(session["carry"]) + game.level - game._base_level, -1, 1)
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
		if kind == PLAN_NAME and not session.has("quit"):
			store.plan_step += 1
		store.add_session(kind, t)
	coach.hush()
	if t.is_empty():
		open_page("main")
		return
	open_page("results")
	menus.fill_results(kind, t, best_before, session["technique"].tip(session["before"]) if session.has("technique") else "")
	print("SESSION %s blocks=%d minutes=%.1f streak=%d week=%.1f saved=%d" % [
		kind, session["blocks"].size(), t["seconds"] / 60.0, store.streak(), store.week_minutes(), store.sessions.size()])
	if autotest and shot_dir == "":
		if _autotest_queue.is_empty():
			print("TEST finale ok=", _finales.size() > 5 and not false in _finales, " blocks=", _finales.size())
			# Quits through the menu button: first press asks, second one closes.
			menus.quit_pressed()
			menus.quit_pressed()
		else:
			(_autotest_queue.pop_front() as Callable).call()
		return
	play_ui("finish")
	if best_before > 0 and int(t["score"]) > best_before:
		coach.say("record")
	elif not session.has("quit"):
		coach.say("done")
	if StatsStore.rank(t) in ["S", "A"]:
		arena.fireworks(12)


## Autotest: goes through all menu pages once.
func _test_menus() -> void:
	# The beam: point at a glove on the look page and pull the trigger.
	open_page("look")
	var chip: PanelButton = menus.look_chips["glove"]["mma"]
	chip.scale = Vector3.ONE
	chip.tick(2.0)
	var eye := Vector3(0.2, 1.3, 0)
	var pointed := press_on_ray(eye, (chip.global_position - eye).normalized(), "L") and settings.glove == "mma" and chip.selected
	print("TEST pointer ok=", pointed)
	open_page("settings")
	menus.show_tab("Körper")
	var slider: PanelSlider = menus.height_slider
	slider.scale = Vector3.ONE
	var at := slider.to_global(Vector3(0.25 * slider.size.x, 0, 0))
	press_on_ray(eye, (at - eye).normalized(), "L")
	var up := player_height
	slider.drag(eye, (slider.to_global(Vector3(-2, 0, 0)) - eye).normalized())
	_set_pull("L", 0.0)
	print("TEST slider ok=", up > 1.9 and up < 2.05 and player_height == MIN_HEIGHT and _dragging.is_empty())
	player_height = 1.75
	# 4 MB/s, 20 of 100 MB done.
	for i in 21:
		_download_text(i * 1_000_000, 100_000_000, i * 0.25)
	print("TEST download ok=", _download_text(20_000_000, 100_000_000, 5.0) == "Lade Update … 20 %\n4,0 MB/s · noch 20 s")
	_loaded.clear()
	# Leaving things out must work in every mode and at every level.
	var clean := true
	for m: String in MapGen.MODE_NAMES:
		for l in [1, 2, 3, 4]:
			for e in MapGen.generate(tracks[1], m, l, 7, "", ["squats", "guards"]):
				clean = clean and not e["type"] in ["bar", "slant", "guard"] and (e["type"] != "pose" or PoseWall.pose(e["pose"])["head"].y < 0.2)
			for e in MapGen.generate(tracks[1], m, l, 7, "", ["dodging", "poses"]):
				clean = clean and not e["type"] in ["bar", "slant", "wall"]
	print("TEST without ok=", clean)
	# Both hands get about the same to do, in every song at every level.
	var fair := true
	for track: Dictionary in _tracks_with_role("main"):
		for m: String in ["rhythmus", "ausweichen", "mix"]:
			for l in [1, 2, 3, 4]:
				var n := {"L": 0, "R": 0}
				for e in MapGen.generate(track, m, l, 7):
					if e["type"] == "punch":
						n[e["hand"]] += 1
				if mini(n["L"], n["R"]) < maxi(n["L"], n["R"]) * 0.5:
					fair = false
					print("  one-sided: ", track["title"], " ", m, " ", l, " ", n)
	print("TEST hands ok=", fair)
	# Every training of the plan has the right length and content.
	var planned := true
	for step in PLAN.size():
		var blocks := _plan_workout(PLAN[step][0], FOCUS[PLAN[step][1]])
		var minutes := 0.0
		for b in blocks:
			minutes += b["track"]["length"] / 60.0
			planned = planned and (b["mode"] in ["warmup", "cooldown"] or FOCUS[PLAN[step][1]].is_empty() or b["mode"] in FOCUS[PLAN[step][1]])
		planned = planned and absf(minutes - PLAN[step][0]) < 1.6
	# Five minutes are mostly action, with two different modes.
	var quick := _plan_workout(5)
	var all := 0.0
	var action := 0.0
	for b in quick:
		all += b["track"]["length"]
		action += 0.0 if b["mode"] in ["warmup", "cooldown"] else float(b["track"]["length"])
	planned = planned and quick.size() == 4 and quick[1]["mode"] != quick[2]["mode"] and action / all > 0.55 and absf(all - 300.0) < 45.0
	# Without warm-up and cool-down the time goes to the songs.
	settings.warmup = false
	settings.cooldown = false
	for minutes: int in [5, 10, 30]:
		var blocks := _plan_workout(minutes)
		var sum := 0.0
		for b in blocks:
			sum += b["track"]["length"] / 60.0
			planned = planned and not b["mode"] in ["warmup", "cooldown"]
		planned = planned and absf(sum - minutes) < 1.6
	settings.warmup = true
	settings.cooldown = true
	print("TEST plan ok=", planned, " 5 min: %.0f s, action %.0f %%" % [all, 100.0 * action / all])
	# Every line is spoken in both languages.
	var spoken := true
	for l: String in Coach.LANGUAGES:
		for id: String in Coach.LINES + range(MapGen.COMBOS.size()).map(func(i): return "combo_%d" % i):
			spoken = spoken and ResourceLoader.exists(Coach.PATH % [l, id])
	print("TEST voice ok=", spoken)
	_test_presets()
	_test_technique()
	_test_english()
	for page: String in ["look", "Körper", "Training", "Ton", "Grafik", "Akku", "free", "main"]:
		if page in Menus.TABS:
			open_page("settings")
			menus.show_tab(page)
		else:
			open_page(page)
		for b in menus.buttons.duplicate():
			if page != "main" and b.is_visible_in_tree() and not b.text in ["Zurück", "START", Benchmark.BUTTON] and not b.text in Menus.TABS:
				b.pressed.emit()
	menus.rebuild()
	var fresh := Settings.new()
	fresh.load_file(settings.path)
	var plan := challenge()
	print("TEST menus ok=", fresh.level == settings.level and menus.page == "main" and plan == challenge(),
		" free=", menus.free_kind(), " challenge=", plan["name"])
	settings = Settings.new()
	settings.path = "user://kinetik_settings_test.json"
	apply_look()
	Lang.setup(settings.language)
	menus.rebuild()


## Autotest: presets, and graphics settings of older versions.
func _test_presets() -> void:
	var s := Settings.new()
	s.path = "user://kinetik_preset_test.json"
	var fine := s.smoothing == 2
	for id: String in Settings.PRESETS:
		s.use_preset(id)
		s.save()
		var again := Settings.new()
		again.load_file(s.path)
		fine = fine and again.preset() == id
	s.foveation = 3
	fine = fine and s.preset() == ""
	# 4 was the default once: back to 2, everything else stays.
	var f := FileAccess.open(s.path, FileAccess.WRITE)
	f.store_string('{"smoothing": 4, "resolution": 2592, "foveation": 1, "refresh": 90}')
	f.close()
	s.load_file(s.path)
	fine = fine and s.smoothing == 2 and s.resolution == 2592 and s.foveation == 1 and s.refresh == 90
	DirAccess.remove_absolute(ProjectSettings.globalize_path(s.path))
	print("TEST presets ok=", fine)
	# Restarts for the driver: never in circles, and off after a crash.
	print("TEST driver ok=", DriverTune.decide(false, 0.0, false, false) == "" and DriverTune.decide(true, 0.0, true, false) == "tiles"
		and DriverTune.decide(true, 0.0, false, false) == "off" and DriverTune.decide(false, 3.0, false, false) == "off"
		and DriverTune.decide(false, 3.0, false, true) == "measure" and DriverTune.decide(true, 0.0, false, true) == "")


## A made-up player: [clean, wrong direction, wrong hand, missed] per punch, all
## others are fine. off, spread: seconds off the beat.
func _made_up(punches: Dictionary, off := 0.0, spread := 0.02, usual := [20, 1, 0, 0]) -> Technique:
	var t := Technique.new()
	for id: String in Technique.NAMES:
		var n: Array = punches.get(id, usual)
		for i: int in n[0]:
			t.hit(id[0], id.substr(2), true, true, off + (spread if i % 2 == 0 else -spread) - Technique.REACH / 5.0, 5.0)
		for i: int in n[1]:
			t.hit(id[0], id.substr(2), false, true, 0.0, 5.0)
		for i: int in n[2]:
			t.hit(id[0], id.substr(2), false, false, 0.0, 5.0)
		for i: int in n[3]:
			t.miss(id[0], id.substr(2))
	return t


## Autotest: the tip after a session, and the punch to practise in the maps.
func _test_technique() -> void:
	var weak := _made_up({"L_hook": [12, 6, 1, 1]})
	var tips := {
		"weak hook": [weak.tip(), "Linker Haken: 60 % sauber.\nHol weiter von der Seite aus."],
		"other hand": [_made_up({"R_upper": [12, 0, 8, 0]}).tip(), "Rechter Aufwärtshaken: 60 % sauber.\nOrange Ziele gehören der rechten Faust."],
		"few clean": [_made_up({"L_hook": [6, 14, 0, 0]}).tip(), "Linker Haken:\nHol weiter von der Seite aus."],
		"early": [_made_up({}, -0.08).tip(), "Du schlägst eher früh.\nWarte auf den Takt."],
		"early, misses": [_made_up({"R_jab": [12, 0, 0, 8]}, -0.08).tip(), "Du schlägst eher früh.\nWarte auf den Takt."],
		"late": [_made_up({}, 0.1, 0.05).tip(), "Du schlägst eher spät.\nSchlag einen Tick früher los."],
		"a bit early": [_made_up({"R_hook": [30, 0, 0, 0]}, -0.04).tip(), "Dein stärkster Schlag:\nrechter Haken, 100 % sauber"],
		"no habit": [_made_up({"R_hook": [30, 0, 0, 0]}, 0.07, 0.09).tip(), "Dein stärkster Schlag:\nrechter Haken, 100 % sauber"],
		"too little": [_made_up({"L_hook": [1, 5, 0, 0]}, 0.0, 0.0, [1, 0, 0, 0]).tip(), ""],
		"nobody": [_made_up({}, 0.0, 0.0, [0, 0, 0, 20]).tip(), ""],
		"better": [_made_up({"L_hook": [15, 5, 0, 0]}).tip({"L_hook": [40.0, 24.0]}), "Linker Haken: 75 % sauber statt 60 %.\nWeiter so!"],
	}
	var right := true
	for id: String in tips:
		if tips[id][0] != tips[id][1]:
			right = false
			print("  tip ", id, ": ", tips[id][0])
	# Everything fits next to the rank, in both languages.
	var widest := 0.0
	for l: String in Lang.NAMES:
		Lang.setup(l)
		for id: String in Technique.NAMES:
			for n: Array in [[12, 6, 1, 1], [12, 1, 6, 1], [12, 1, 1, 6], [40, 0, 0, 0]]:
				for line in (_made_up({id: n}).tip() + "\n" + _made_up({id: [15, 5, 0, 0]}).tip({id: [40.0, 24.0]})).split("\n"):
					widest = maxf(widest, ThemeDB.fallback_font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 56).x * 0.0018)
	Lang.setup("de")
	print("TEST tip ok=", right and widest < 2.5, " widest=%.2f" % widest)

	# The practised punch in every song, mode and level.
	var fine := true
	var most := 0
	for track: Dictionary in _tracks_with_role("main"):
		for m: String in Menus.FREE_MODES:
			for l in [1, 2, 3, 4]:
				var map := MapGen.generate(track, m, l, 7)
				for id: String in Technique.NAMES:
					var before := map.duplicate(true)
					var after := Technique.practise(map, id)
					var normal := 0
					var extra := 0
					fine = fine and map == before and after.size() == map.size()
					for i in map.size():
						var a: Dictionary = map[i]
						var b: Dictionary = after[i]
						normal += 1 if a["type"] == "punch" and "%s_%s" % [a["hand"], a["kind"]] == id else 0
						if a != b:
							extra += 1
							# Same moment and same hand, so gaps and balance stay.
							fine = fine and a["t"] == b["t"] and a["hand"] == b["hand"] and not a.has("group") and b["hand"] + "_" + b["kind"] == id
					fine = fine and extra <= maxi(Technique.AT_LEAST, ceili(normal * 0.25)) and (m != "kombi" or extra == 0)
					most = maxi(most, extra)
	print("TEST focus ok=", fine and most > 5, " most=", most)

	# The challenge ignores the weakest punch, a workout does not. The switch works.
	var old := store.technique
	store.technique = {"L_hook": [20.0, 10.0]}
	session = {"options": {"modifier": challenge()["modifier"]}}
	var same := _focus("mix") == ""
	session = {"options": {}}
	same = same and _focus("mix") == "L_hook" and _focus("warmup") == "" and _focus("cooldown") == ""
	settings.focus = false
	same = same and _focus("mix") == ""
	settings.focus = true
	print("TEST challenge ok=", same)

	# Statistics: older and damaged files load, new punches push out the old ones.
	var s := StatsStore.new()
	var path := "user://kinetik_stats_old_test.json"
	var loads := true
	for text: String in ['{"weekly_goal_min": 90, "plan_step": 2, "sessions": []}',
			'{"weekly_goal_min": 90, "sessions": [], "technique": {"L_hook": [9], "R_jab": "x", "new": [1, 1], "L_jab": [5, 9]}}',
			'{"weekly_goal_min": 90, "sessions": [], "technique": 3}']:
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_string(text)
		f.close()
		s = StatsStore.new()
		s.load_file(path)
		loads = loads and s.weekly_goal_min == 90 and s.technique.is_empty()
	s.learn(weak)
	loads = loads and Technique.weakest(s.technique) == "L_hook"
	s.save()
	var again := StatsStore.new()
	again.load_file(path)
	loads = loads and again.technique == s.technique
	for i in 3:
		again.learn(_made_up({}))
	loads = loads and Technique.weakest(again.technique) == "" and again.technique["L_hook"][0] <= StatsStore.MEMORY
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("TEST memory ok=", loads)
	session = {}
	store.technique = old


## Autotest: nothing on the menu pages may stay German.
func _test_english() -> void:
	var german: Array[String] = []
	Lang.setup("en")
	menus.rebuild()
	for page: String in ["main", "free", "settings", "look"]:
		open_page(page)
	menus.fill_results("Tiefgang · Rhythmus · Schwer", {"perfect": 1, "good": 0, "ok": 0, "score": 1, "punches": 1, "kcal": 1.0,
		"max_combo": 1, "dodges": 0, "obstacles": 0, "top_speed": 1.0, "seconds": 60.0}, 0, _made_up({"L_upper": [12, 0, 8, 0]}).tip())
	var words := RegEx.create_from_string("[äöüßÄÖÜ]|\\b(Min|von|und|in Folge|Tage?|Woche|Stufe|Leicht|Schwer|An|Aus|noch|nicht)\\b")
	# The pages from before the change are still there until the next frame.
	var labels := []
	for p: Node3D in menus._pages.values():
		labels += p.find_children("*", "Label3D", true, false)
	for l: Label3D in labels:
		var shown := tr(l.text)
		if words.search(shown) and not german.has(shown):
			german.append(shown)
	print("TEST english ok=", german.is_empty(), " ", german)
	Lang.setup("de")
	menus.rebuild()


var _pause_tested := false


func _process(delta: float) -> void:
	# Autotest: pause during block 2, then skip the rest of it.
	if autotest and shot_dir == "" and game and session.get("index", 0) == 1:
		if not _pause_tested and game.song_time > 5.0:
			_pause_tested = true
			_pause()
			print("TEST pause ok=", game.paused, " menu=", menus.page == "pause")
		elif game.paused:
			skip_block()
			print("TEST skip")
	if menus.page == "main":
		menus.fps_label.text = "%d FPS" % Engine.get_frames_per_second()
	elif menus.page == "settings":
		menus.settings_note("Gerade stehen, Arme lang zur Seite, geradeaus schauen …" if measuring else "")
	if shot_dir != "":
		_shots()
	if desktop:
		_desktop_controls(delta)
	elif not autotest:
		_check_controller_poses(delta)
		_watch_eyes(delta)
		if measuring:
			_reach_done = _reach.look(head.global_position, hands["L"].global_position, hands["R"].global_position, delta)
		if (game == null or game.paused) and _worn:
			_gaze_select(delta)
		if menus.page == "main":
			_update_diagnostics()
	if (game == null and not driver.testing()) or (game and game.paused):
		for b in menus.buttons.duplicate():
			b.tick(delta)
			if not desktop:
				b.check(hands.values())
	_update_pointers()
	_update_triggers()
	if game == null:
		_update_preview()
	if xr_interface and not desktop and not autotest and bench.game == null:
		_watch_framerate(delta)
	if _update_http and _update_http.get_http_client_status() == HTTPClient.STATUS_BODY:
		var total := _update_http.get_body_size()
		if total > 0:
			menus.update_label.text = _download_text(_update_http.get_downloaded_bytes(), total, Time.get_ticks_msec() / 1000.0)


var _slow_time := 0.0
## SteamVR got the wish for another refresh rate, see Settings.write_steamvr_wish().
var _wish_saved := true
var _power_saving := false
## False while the headset is off or a system menu is open.
var _xr_focused := false
## Is the headset on a head? Always true if it has no sensor for that.
var _worn := true


## Holds the frame rate: if it stays clearly below the headset's refresh rate
## for 3 seconds, the arena drops its next most expensive decoration.
func _watch_framerate(delta: float) -> void:
	var goal := minf(settings.refresh, Engine.physics_ticks_per_second)
	if _xr_focused and Engine.get_frames_per_second() < goal * 0.95 and Time.get_ticks_msec() > 8000:
		_slow_time += delta
	else:
		_slow_time = 0.0
	if _slow_time > 3.0:
		_slow_time = 0.0
		if arena.reduce_detail():
			print("Kinetik: Bildrate zu niedrig (%d FPS), Detailstufe -%d" % [Engine.get_frames_per_second(), arena.detail_step])


func _any_hand_tracked() -> bool:
	for c in controllers.values():
		if (c as XRController3D).get_has_tracking_data():
			return true
	return false


## Takes the best pose each controller gives. Some runtimes only provide some of
## them for some controllers. The grip comes first and is taken again as soon as
## it is back: the gloves would be at a wrong angle with any other.
func _check_controller_poses(delta: float) -> void:
	_pose_timer += delta
	if _pose_timer < 0.5:
		return
	_pose_timer = 0.0
	for side: String in controllers:
		var c: XRController3D = controllers[side]
		var best := best_pose(XRServer.get_tracker(c.tracker) as XRPositionalTracker)
		if best != "" and best != c.pose:
			c.pose = best
			_fit_hands()


static func best_pose(tracker: XRPositionalTracker) -> String:
	if tracker:
		for id: String in POSES:
			var pose := tracker.get_pose(id)
			if pose and pose.has_tracking_data:
				return id
	return ""


func _on_controller_button(action: String) -> void:
	if action in ["menu_button", "by_button"]:
		if game and not game.paused:
			_pause()
		elif game and game.paused:
			resume()


## The trigger chooses in the menus. How far it is pulled counts, not the click
## at the very end, which some controllers only give under real pressure.
func _update_triggers() -> void:
	if desktop:
		_set_pull("L", 1.0 if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0.0)
	for side: String in controllers:
		var c: XRController3D = controllers[side]
		# Very simple controllers have a select button instead.
		_set_pull(side, 1.0 if c.is_button_pressed("select_button") else c.get_float("trigger"))


func _set_pull(side: String, pull: float) -> void:
	var was: bool = _pulled.get(side, false)
	var now := pull > (0.35 if was else 0.55)
	_pulled[side] = now
	if not now:
		if is_instance_valid(_dragging.get(side)):
			_dragging[side].dropped.emit()
		_dragging.erase(side)
		return
	if game != null and not game.paused:
		return
	if not was:
		var ray := _pointer_ray(side)
		press_on_ray(ray[0], ray[1], side)
	elif is_instance_valid(_dragging.get(side)):
		var ray := _pointer_ray(side)
		_dragging[side].drag(ray[0], ray[1])


## Presses what a ray meets first. Returns false if there is nothing.
func press_on_ray(from: Vector3, dir: Vector3, side: String) -> bool:
	var b := Pointer.pick(from, dir, menus.buttons)
	if b == null:
		return false
	(hands[side] as Hand).rumble(0.5, 0.06)
	if b is PanelSlider:
		_dragging[side] = b
		b.drag(from, dir)
	else:
		b.press()
	return true


## Start and direction of a controller's beam, or of the mouse on desktop.
func _pointer_ray(side: String) -> Array:
	if shot_dir != "":
		# Screenshots: point at a glove.
		var from := Vector3(-0.5, 1.0, -0.6)
		return [from, (menus.look_chips["glove"]["wraps"].global_position - from).normalized()]
	if desktop:
		var cam := head as Camera3D
		var mouse := get_viewport().get_mouse_position()
		return [cam.project_ray_origin(mouse), cam.project_ray_normal(mouse)]
	var c: XRController3D = aims[side]
	if not c.get_has_tracking_data():
		c = controllers[side]
	return [c.global_position, -c.global_transform.basis.z.normalized()]


## The beams are only there while a menu is open.
func _update_pointers() -> void:
	var open := game == null or game.paused
	for side: String in pointers:
		var p: Pointer = pointers[side]
		var usable: bool = shot_dir != "" and menus.page == "look" if autotest \
				else desktop or controllers[side].get_has_tracking_data()
		if open and usable:
			var ray := _pointer_ray(side)
			p.aim(ray[0], ray[1], menus.buttons)
			if desktop:
				p.visible = false  # the mouse cursor is enough
		elif p.visible or p.hovered:
			p.hide_beam()


## Without tracked controllers, looking at a ring for a moment selects it.
func _gaze_select(delta: float) -> void:
	var target: PunchButton = null
	if not _any_hand_tracked():
		target = Pointer.pick(head.global_position, -head.global_transform.basis.z, menus.buttons)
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
		target.press()


## One line per hand: interaction profile, pose in use and tracking state.
func _update_diagnostics() -> void:
	var lines: Array[String] = []
	var info := xr_interface.get_system_info() if xr_interface else {}
	lines.append("Runtime: %s %s · %s" % [info.get("XRRuntimeName", "?"), info.get("XRRuntimeVersion", ""),
		tr("erkennt Absetzen") if xr_interface and xr_interface.is_user_presence_supported() else tr("erkennt Absetzen nicht")])
	for side in ["L", "R"]:
		var c: XRController3D = controllers.get(side)
		if c == null:
			continue
		var tracker := XRServer.get_tracker(c.tracker) as XRPositionalTracker
		var profile := tracker.profile if tracker and tracker.profile != "" else tr("kein Profil")
		lines.append("%s: %s · %s · %s" % [
			tr("Links") if side == "L" else tr("Rechts"), profile.get_file(), c.pose,
			tr("getrackt") if c.get_has_tracking_data() else tr("NICHT getrackt")])
	if not _any_hand_tracked():
		lines.append(tr("Ohne Controller: einen Ring %.1f s anschauen") % GAZE_SECONDS)
	var text := "\n".join(lines)
	if text != _diag_text:
		_diag_text = text
		menus.diag_label.text = text
		print("Kinetik Diagnose: ", text.replace("\n", " | "))


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode in [KEY_ESCAPE, KEY_P] and game:
		if game.paused:
			resume()
		else:
			_pause()
	if not desktop:
		return
	if event is InputEventMouseButton and event.pressed:
		if game == null or game.paused:
			return  # see _update_triggers()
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
		if Input.is_key_pressed(KEY_SPACE):
			h.position = Guard.fist_position(cam.position, side)


## Screenshot mode for the README: menu, a punch moment, a dodge moment.
func _shots() -> void:
	_frames += 1
	var steps := [
		["menu", "", "", 0.0],
		["rhythmus", "neon_puls", "rhythmus", 22.15],
		["ausweichen", "tiefgang", "ausweichen", -1.0],
		["ziele", "gallery", "", 0.0],
		["mix", "hochspannung", "mix", 14.0],
		["cooldown", "ausklang", "cooldown", 6.0, "SEITE DEHNEN"],
		["ergebnis", "results", "", 0.0],
		["songauswahl", "page", "free", 0.0],
		["einstellungen", "page", "settings", 0.0, "Training"],
		["spieler", "page", "player", 0.0],
		["einstellungen_ton", "page", "settings", 0.0, "Ton"],
		["arena_stadt", "bruchwerk", "rhythmus", 24.0],
		["arena_weltall", "hoehenflug", "mix", 30.0],
		["kombis", "neon_puls", "kombi", 26.0],
		["einstellungen_koerper", "page", "settings", 0.0, "Körper"],
		["einstellungen_grafik", "page", "settings", 0.0, "Grafik"],
		["einstellungen_akku", "page", "settings", 0.0, "Akku"],
		["deckung", "neon_puls", "rhythmus", -2.0],
		["aussehen", "page", "look", 0.0],
		["posen", "tiefgang", "posen", -3.0],
		["kraftschlag", "hochspannung", "rhythmus", -4.0],
		["pendeln", "tiefgang", "ausweichen", -5.0],
		["hindernisse", "gallery", "obstacles", 0.0],
		["finale_anflug", "neon_puls", "rhythmus", -6.6, "end"],
		["finale", "neon_puls", "rhythmus", -3.0, "end"],
		["finale_burst", "neon_puls", "rhythmus", 0.12, "burst"],
		# Seconds after the start of this exercise.
		["aufwaermen_kreise", "morgenlicht", "warmup", 5.0, "ARME KREISEN"],
		["aufwaermen_drehen", "morgenlicht", "warmup", 1.6, "OBERKÖRPER DREHEN"],
		["aufwaermen_acht", "morgenlicht", "warmup", 2.0, "LIEGENDE ACHT"],
		["aufwaermen_sterne", "morgenlicht", "warmup", 3.0, "STERNE GREIFEN"],
		["aufwaermen_seite", "morgenlicht", "warmup", 1.8, "SEITSCHRITTE"],
		["aufwaermen_boxen", "morgenlicht", "warmup", 1.4, "BOXEN UND AUSWEICHEN"],
		["aufwaermen_tief", "morgenlicht", "warmup", 3.2, "TIEF UND HOCH"],
		["aufwaermen_kombi", "morgenlicht", "warmup", 1.8, "ERSTE KOMBI"],
		["cooldown_seite", "ausklang", "cooldown", 5.0, "SEITE DEHNEN"],
		["cooldown_gross", "ausklang", "cooldown", 5.0, "GANZ GROSS"],
		["cooldown_schulter", "ausklang", "cooldown", 4.0, "SCHULTER DEHNEN"],
		["cooldown_brust", "ausklang", "cooldown", 2.0, "BRUST ÖFFNEN"],
		["cooldown_atmen", "ausklang", "cooldown", 3.0, "TIEF ATMEN"],
		["cooldown_schluss", "ausklang", "cooldown", 1.0, "GUT GEMACHT!"],
	]
	# --only=a,b renders just these pictures.
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			var only := a.substr(7).split(",")
			steps = steps.filter(func(s): return s[0] in only)
	if _shot_step >= steps.size():
		get_tree().quit()
		return
	var step: Array = steps[_shot_step]
	if step[1] == "gallery":
		if _gallery == null:
			_frames = 0
			menus.show_page("")
			head.position = Vector3(0, player_height * 0.93, 0)
			head.rotation_degrees.x = -8.0
			_gallery = Node3D.new()
			add_child(_gallery)
			var kinds := [["L", "jab"], ["R", "jab"], ["L", "hook"], ["R", "hook"], ["L", "upper"], ["R", "upper"]]
			if step[2] == "obstacles":
				kinds = []
				for i in 4:
					var o := Obstacle.new()
					o.setup(["wall", "slant", "bar", "wall"][i], ["L", "L", "", "R"][i], 0.0, player_height * 0.8)
					o.position = Vector3([-5.6, -1.9, 1.9, 5.6][i], 0, -6.0)
					_gallery.add_child(o)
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
	if step[1] == "results":
		if menus.page != "results":
			_frames = 0
			_menu_camera()
			session = {"kind": "Workout 20", "blocks": [], "options": {}, "totals": {"perfect": 512, "good": 48, "ok": 9, "score": 684300,
				"punches": 590, "squats": 61, "kcal": 163.0, "max_combo": 214, "dodges": 88, "obstacles": 92, "guards": 12, "guards_ok": 12,
				"top_speed": 8.7, "seconds": 1210.0}, "technique": _made_up({"L_hook": [12, 7, 1, 0]}), "before": {}}
			_finish_session()
		elif _frames == 60:
			_save_shot(step[0])
		return
	if step[1] == "page":
		if menus.page != step[2]:
			_frames = 0
			_menu_camera()
			open_page(step[2])
		elif _frames == 30:
			_save_shot(step[0])
		elif _frames == 5 and step.size() > 4:
			menus.show_tab(step[4])
		return
	if step[1] == "":
		# Step back a little so the whole menu fits the flat screenshot.
		_menu_camera()
		if _frames == 30:
			_save_shot(step[0])
		return
	if game == null:
		head.rotation_degrees.x = -14.0
		var track: Dictionary = tracks.filter(func(t): return t["id"] == step[1])[0]
		game = Game.new()
		add_child(game)
		menus.show_page("")
		menu_music.stop()
		arena.set_theme(step[2], true)
		var options := {}
		var calm_step: bool = step.size() > 4 and step[2] in ["warmup", "cooldown"]
		if calm_step:
			# The first seed that has this exercise.
			options["seed"] = range(200).filter(func(s): return CalmMap.start_of(CalmMap.generate(track, step[2], s), step[4]) >= 0.0)[0]
		game.start(self, track, step[2], 3, "", Game.LEAD_IN, options)
		if calm_step:
			# Go straight there.
			var from := CalmMap.start_of(game.events, step[4])
			game.song_time = maxf(game.song_time, from - 3.0)
			while game.events[game.next_idx]["t"] < from - 0.001:
				game.next_idx += 1
		elif step.size() > 4:
			# Straight to the last bars: times count from the end or the burst.
			game.events = []
			game.song_time = game.length - 9.0
		return
	var when: float = step[3]
	if step.size() > 4 and game.calm:
		when += CalmMap.start_of(game.events, step[4])
	elif step.size() > 4:
		when += game.length if step[4] == "end" or game.finale.burst_at < 0.0 else game.finale.burst_at
	elif when < 0.0:
		# Just before the first tilted barrier or shock wave reaches the player.
		for e in game.events:
			var what: String = {-1.0: "slant", -2.0: "guard", -3.0: "pose", -4.0: "power", -5.0: "weave"}[when]
			if e["type"] == what or e.has(what):
				# The rope first brings a punch, then the way to the other side.
				when = float(e["t"]) + (1.2 * float(e["beat"]) if what == "weave" else (-0.17 if what == "power" else -0.45))
				break
	if game.song_time >= when and not _shooting:
		_save_shot(step[0])


func _menu_camera() -> void:
	head.position = Vector3(0, player_height * 0.93, 1.0)
	head.rotation_degrees.x = -4.0


## Example history so the screenshot shows a filled statistics board.
func _seed_demo_stats() -> void:
	var demo := {"perfect": 150, "good": 20, "ok": 5, "score": 90000, "punches": 190, "squats": 30, "kcal": 120.0, "dodges": 60, "obstacles": 62, "top_speed": 7.9}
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
	if _gallery:
		_gallery.queue_free()
		_gallery = null
		head.rotation_degrees.x = -14.0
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
	menus.update_label.text = "Build %s (%s)" % [version["build"], version["commit"]] if int(version["build"]) > 0 else tr("Entwicklerversion")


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
			menus.update_label.text += tr(" · Update-Prüfung nicht möglich (%d)") % code
			print("Kinetik: Update-Prüfung nicht möglich (%d / %d)" % [result, code])
			return
		var rel: Variant = JSON.parse_string(body.get_string_from_utf8())
		if not rel is Dictionary:
			return
		var latest := int(String(rel.get("tag_name", "")).trim_prefix("build-"))
		if latest <= int(version["build"]):
			menus.update_label.text += tr(" · aktuell")
			print("Kinetik: Build %d ist aktuell" % int(version["build"]))
			return
		for asset in rel.get("assets", []):
			if asset.get("name", "") == _update_asset_name():
				_update_url = asset["browser_download_url"]
				menus.update_button.visible = true
				menus.update_label.text += tr(" · Update auf Build %d verfügbar") % latest
				print("Kinetik: Update auf Build %d verfügbar" % latest)
				if OS.get_environment("KINETIK_UPDATE_AUTO") == "1":
					start_update())
	# KINETIK_UPDATE_API lets tests point the updater at a local server.
	var api := OS.get_environment("KINETIK_UPDATE_API")
	if api == "":
		api = "https://api.github.com"
	http.request("%s/repos/%s/releases/latest" % [api, UPDATE_REPO],
		["User-Agent: kinetik-game", "Accept: application/vnd.github+json"])


## Progress, rate and time left. The rate is the average of the last seconds, so
## the time left does not jump around.
func _download_text(done: int, total: int, now: float) -> String:
	if _loaded.is_empty() or now - _loaded[-1][0] >= 0.25:
		_loaded.append([now, done])
	while _loaded.size() > 2 and now - _loaded[0][0] > 5.0:
		_loaded.pop_front()
	var text := tr("Lade Update … %d %%") % (100 * done / total)
	var seconds: float = now - _loaded[0][0]
	var rate: float = (done - int(_loaded[0][1])) / maxf(seconds, 0.001)
	if seconds < 1.0 or rate <= 0.0:
		return text
	var left := ceili((total - done) / rate)
	return text + tr("\n%s MB/s · noch %s") % [("%.1f" % (rate / 1e6)).replace(".", "." if Lang.english() else ","),
		"%d s" % left if left < 60 else tr("%d:%02d Min") % [left / 60, left % 60]]


## Downloads the new build next to the running one, swaps it in and restarts.
func start_update() -> void:
	if _update_url == "" or _update_http:
		return
	var exe := OS.get_executable_path()
	var tmp := exe + ".download"
	_loaded.clear()
	_update_http = HTTPRequest.new()
	_update_http.download_file = tmp
	add_child(_update_http)
	menus.update_label.text = "Lade Update …"
	_update_http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray):
		_update_http.queue_free()
		_update_http = null
		if result != HTTPRequest.RESULT_SUCCESS or code != 200:
			menus.update_label.text = tr("Update fehlgeschlagen (%d / %d)") % [result, code]
			DirAccess.remove_absolute(tmp)
			return
		OS.execute("chmod", ["+x", tmp])
		# Linux allows replacing a running executable by renaming over it.
		if DirAccess.rename_absolute(tmp, exe) != OK:
			menus.update_label.text = tr("Update geladen, aber %s ist nicht beschreibbar") % exe.get_base_dir()
			return
		menus.update_label.text = "Update installiert, starte neu …"
		print("Kinetik: Update installiert, starte neu")
		DriverTune.relaunch("unset %s; " % DriverTune.MARK + ("unset %s; " % DriverTune.VAR if OS.get_environment(DriverTune.MARK) != "" else ""), exe))
	_update_http.request(_update_url, ["User-Agent: kinetik-game"])
