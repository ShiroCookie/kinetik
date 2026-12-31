extends SceneTree
## Measures the body in the real game with guided head and hands: from the
## settings and in the countdown of the first warm-up.
## Run: godot --headless --xr-mode off --fixed-fps 72 --audio-driver Dummy -s tools/measure_test.gd

const FILE := "user://kinetik_settings_measure_test.json"
const HEIGHT := 1.75
const ARM := 0.64
## The eyes are ahead of the shoulders.
const AHEAD := 0.1
## Seconds nothing may take longer than.
const PATIENCE := 20.0

var main: Node
var time := 0.0
## When the arms start to come up and when they are straight.
var raise := INF
var straight := INF
## Height of who wears the headset.
var tall := HEIGHT
## Fists straight ahead, and how the controllers are turned in them. INF = not.
var ahead := Vector3.INF
var problems: Array[String] = []


## Moves head and hands before the game looks at them.
class Mover:
	extends Node
	var test: SceneTree

	func _process(delta: float) -> void:
		test.move(delta)


func _initialize() -> void:
	_run()


func _run() -> void:
	main = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	root.add_child(main)
	while not main.is_node_ready():
		await process_frame
	# Never touches the player's real settings.
	main.settings.path = FILE
	main.desktop = false
	for side: String in ["L", "R"]:
		main.controllers[side] = XRController3D.new()
		main.aims[side] = XRController3D.new()
		root.add_child(main.controllers[side])
		root.add_child(main.aims[side])
	var mover := Mover.new()
	mover.test = self
	mover.process_priority = -100
	root.add_child(mover)

	# Arms out at once: as quick as it gets.
	await _settings("quick", 0.8, 1.6)
	_check(time < 4.5, "quick: took %.1f s" % time)
	_right("quick")
	# Still coming up after 4 seconds, when the measuring used to end.
	await _settings("slow", 2.5, 4.6)
	_right("slow")
	# Nobody holds the arms out: the height counts, the arms stay unknown.
	await _settings("never", INF, INF)
	_check(time < 10.0, "never: took %.1f s" % time)
	_check(main.settings.arm == 0.0, "never: arm %.3f" % main.settings.arm)
	_check(absf(main.player_height - HEIGHT) < 0.02, "never: height %.2f" % main.player_height)

	# A workout starts meanwhile: nothing of it may be changed.
	_begin(0.8, 1.6)
	main.calibrate()
	await _wait(func(): return time > 1.0)
	_start("main", "mix")
	main.player_height = 1.6
	await _wait(func(): return not main.measuring)
	await process_frame
	_check(main.settings.arm == 0.0 and main.player_height == 1.6, "workout: arm %.3f, height %.2f" % [main.settings.arm, main.player_height])
	await _stop()

	# Headset off: pauses, but not if the sensor slips for a moment.
	_begin(INF, INF)
	_start("main", "mix")
	main._on_worn(false)
	await _wait(func(): return time > 0.5)
	main._on_worn(true)
	await _wait(func(): return time > 2.0)
	_check(not main.game.paused, "headset: pauses at once")
	main._on_worn(false)
	await _wait(func(): return time > 3.5)
	_check(main.game.paused and main.menus.page == "pause", "headset off: no pause")
	var clock: float = main.game.song_time
	main._on_worn(true)
	await _wait(func(): return time > 5.0)
	_check(main.game.paused and main.game.song_time == clock, "headset on again: goes on by itself")
	main.resume()
	_check(not main.game.paused, "headset: does not go on")
	await _stop()

	await _players()
	_poses()
	# Gloves at a wrong angle: straight ahead with any controller after aligning.
	for turned: Vector3 in [Vector3.ZERO, Vector3(-0.9, 0.4, 1.2)]:
		_begin(INF, INF)
		main.settings.fit = {}
		ahead = turned
		main.align_fists()
		await _wait(func(): return not main.aligning)
		for side: String in ["L", "R"]:
			var glove: Basis = main.controllers[side].global_basis * main.hands[side].basis
			_check((-glove.z).dot(Vector3.FORWARD) > 0.99 and glove.y.dot(Vector3.UP) > 0.99, "align: glove %s is at a wrong angle" % side)
		_check(main.settings.fit.size() == 2, "align: not saved")
	ahead = Vector3.INF
	main.settings.fit = {}
	main.align_fists()
	await _wait(func(): return not main.aligning)
	_check(main.settings.fit.is_empty(), "align: measured without arms ahead")

	# The first warm-up asks and measures by itself.
	_begin(2.5, 5.0)
	_start("warmup", "warmup")
	_check(main.game.calm.asked, "warm-up: did not ask")
	await _wait(func(): return main.settings.arm > 0.0 or main.game.song_time > 0.0)
	_check(main.game.song_time < 0.0, "warm-up: too late")
	_right("warm-up")
	await _stop()
	_start("warmup", "warmup")
	_check(not main.game.calm.asked, "warm-up: asks again although it knows")
	await _stop()
	# With the warm-up switched off the cool-down asks.
	_begin(2.5, 5.0)
	_start("cooldown", "cooldown")
	_check(main.game.calm.asked, "cool-down: did not ask")
	await _wait(func(): return main.settings.arm > 0.0 or main.game.song_time > 0.0)
	_check(main.game.song_time < 0.0, "cool-down: too late")
	_right("cool-down")
	await _stop()
	# Nobody does it: it goes on with the usual length and asks next time.
	_begin(INF, INF)
	_start("warmup", "warmup")
	await _wait(func(): return main.game.song_time > 0.0)
	_check(main.settings.arm == 0.0 and main.arm_unknown(), "warm-up without arms: arm %.3f" % main.settings.arm)
	_check(absf(main.arm_length() - Reach.usual(main.player_height)) < 0.001, "warm-up without arms: not the usual length")
	await _stop()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))
	for p in problems:
		print("MEASURE FAIL ", p)
	print("MEASURETEST ", "OK" if problems.is_empty() else "FAILED")
	quit(0 if problems.is_empty() else 1)


## Somebody else puts the headset on, and the first player comes back.
func _players() -> void:
	_begin(INF, INF)
	main.settings.bodies = []
	main.settings.arm = ARM
	# Height corrected by hand: still the same player.
	main.set_height(1.85)
	for change: Array in [[HEIGHT, false], [HEIGHT - 0.03, false], [1.6, true]]:
		await _put_on(change[0])
		_start("main", "mix")
		_check((main.menus.page == "player") == change[1] and (main.game == null) == change[1], "players: %.2f m, page %s" % [change[0], main.menus.page])
		if main.game:
			await _stop()
	# Sitting or a new floor: nothing changes, and no second question.
	main.answer_player(false)
	_check(main.game != null and main.player_height == 1.85 and main.settings.arm == ARM, "players: changed although the same")
	await _stop()
	_start("main", "mix")
	_check(main.game != null, "players: asks again")
	await _stop()
	# Another one: measured anew. Then the first one is back.
	await _put_on(1.95)
	_start("main", "mix")
	main.answer_player(true)
	_check(main.game != null and absf(main.player_height - 1.95) < 0.02 and main.arm_unknown(), "players: other one has height %.2f, arm %.2f" % [main.player_height, main.settings.arm])
	await _stop()
	main.set_arm(0.7)
	await _put_on(1.6)
	_start("main", "mix")
	main.answer_player(true)
	_check(main.player_height == 1.85 and main.settings.arm == ARM, "players: first one not known, height %.2f, arm %.2f" % [main.player_height, main.settings.arm])
	await _stop()
	var saved := Settings.new()
	saved.load_file(FILE)
	_check(saved.bodies.size() == 1 and absf(saved.bodies[0]["arm"] - 0.7) < 0.001 and absf(saved.eye - 1.6 * 0.93) < 0.01, "players: not in the file")
	await _put_on(HEIGHT)


func _put_on(height: float) -> void:
	main._on_worn(false)
	tall = height
	main._on_worn(true)
	var from := time
	await _wait(func(): return time > from + 3.2)


## The grip comes back after a controller was away for a moment.
func _poses() -> void:
	var tracker := XRPositionalTracker.new()
	_check(main.best_pose(tracker) == "", "poses: found one without tracking")
	for id: String in ["aim", "grip"]:
		tracker.set_pose(id, Transform3D.IDENTITY, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		_check(main.best_pose(tracker) == id, "poses: %s not taken" % id)
	tracker.invalidate_pose("grip")
	_check(main.best_pose(tracker) == "aim", "poses: lost grip still in use")


func _begin(from: float, to: float) -> void:
	time = 0.0
	raise = from
	straight = to
	main.settings.arm = 0.0
	main.settings.eye = 0.0
	main.settings.height = HEIGHT
	main.player_height = HEIGHT


## "Körper messen" in the settings.
func _settings(what: String, from: float, to: float) -> void:
	_begin(from, to)
	main.player_height = 1.6
	main.calibrate()
	_check(main.measuring, what + ": does not measure")
	await _wait(func(): return not main.measuring)
	await process_frame


func _start(role: String, mode: String) -> void:
	var track: Dictionary = main.tracks.filter(func(t): return t["role"] == role)[0]
	main._start_session("Test", [{"track": track, "mode": mode, "intensity": 1}], {"seed": 1})


## Without a result: nothing gets into the statistics.
func _stop() -> void:
	var game: Game = main.game
	main.game = null
	game.queue_free()
	await process_frame


func _wait(done: Callable) -> void:
	var until := time + PATIENCE
	while not done.call():
		if time > until:
			problems.append("waited in vain")
			return
		await process_frame


## The arm is right, also in the file.
func _right(what: String) -> void:
	_check(absf(main.settings.arm - ARM) < 0.01, "%s: arm %.3f instead of %.3f" % [what, main.settings.arm, ARM])
	var saved := Settings.new()
	saved.load_file(FILE)
	_check(absf(saved.arm - ARM) < 0.01, "%s: arm %.3f in the file" % [what, saved.arm])


func _check(good: bool, text: String) -> void:
	if not good:
		problems.append(text)


func move(delta: float) -> void:
	time += delta
	main.head.global_position = Vector3(0, tall * 0.93, -AHEAD)
	# Hanging down, then out to the sides with bent elbows that get straight.
	var up := time >= raise
	var arm := ARM * lerpf(0.78, 1.0, clampf((time - raise) / (straight - raise), 0.0, 1.0)) if up else 0.05
	for s: String in ["L", "R"]:
		var side := -1.0 if s == "L" else 1.0
		if ahead != Vector3.INF:
			var c: Node3D = main.controllers[s]
			c.global_position = Vector3(side * Reach.SHOULDER.x * HEIGHT, HEIGHT * Reach.SHOULDER.y, -ARM)
			c.global_basis = Basis.from_euler(ahead)
			main.hands[s].global_position = c.global_position
			continue
		main.hands[s].global_position = Vector3(side * (Reach.SHOULDER.x * HEIGHT + arm), HEIGHT * (Reach.SHOULDER.y if up else 0.45), 0)
