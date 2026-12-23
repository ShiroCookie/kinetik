class_name DriverTune
extends Node
## The open graphics driver of the Steam Frame ("Turnip") can draw in small tiles
## inside the chip or straight to the main memory. It picks one by itself, not
## always the better one. This measures both and keeps the faster one.
##
## The driver reads its mode only when a program starts, so changing it means
## starting the game again. Settings that crash or do not help switch themselves
## off: see boot().

const VAR := "TU_DEBUG"
const TILES := "gmem"
## Set for every start by restart(), so there are never endless restarts.
const MARK := "KINETIK_RESTARTED"
const SETTLE := 4.0
const MEASURE := 8.0
## Tiles have to be at least this much faster.
const BETTER := 0.92
## Instead of a time: the normal mode still has to be measured.
const WANTED := 999.0

var main: Node
## "" or what is going on, for the settings page.
var message := ""
var _time := -1.0
var _samples: Array[float] = []
var _label: Label3D
var _alive := 0.0
## The picture really reached the headset.
var _seen := false
## Tests on other hardware: pretend that the driver fits.
var _fake := false


func setup(p_main: Node) -> void:
	main = p_main
	_fake = "--driver-test" in OS.get_cmdline_user_args()
	if _fake:
		RenderingServer.viewport_set_measure_render_time(main.get_viewport().get_viewport_rid(), true)


func available() -> bool:
	return _fake or (OS.has_feature("arm64") and not main.desktop and not main.autotest and RenderingServer.get_video_adapter_name().containsn("turnip"))


func testing() -> bool:
	return _time >= 0.0


static func tiled() -> bool:
	return TILES in OS.get_environment(VAR).split(",")


## What to do at the start. tiles, test: saved state. sure: tiles have run well
## before. marked: started by restart(). Returns "", "tiles", "measure" or "off".
static func decide(tiles: bool, test: float, sure: bool, marked: bool) -> String:
	if marked:
		return "measure" if test > 0.0 else ""
	if test > 0.0 or (tiles and not sure):
		# The last start with tiles never got far: back to normal.
		return "off"
	return "tiles" if tiles else ""


## Call once at the start. True: the game is about to start again.
func boot() -> bool:
	var s: Settings = main.settings
	if not available():
		return false
	var marked := OS.get_environment(MARK) != ""
	if not marked and OS.get_environment(VAR) != "":
		# Somebody chose a mode by hand, that wins.
		return false
	match decide(s.tiles, s.tiles_test, s.tiles_sure, marked):
		"tiles":
			s.tiles_sure = false
			s.save()
			restart(true)
			return true
		"off":
			s.tiles = false
			s.tiles_test = 0.0
			s.save()
			message = tr("Kacheln liefen nicht stabil und sind aus")
		"measure":
			_time = 0.0
	return false


## Measures the normal mode first, the other one follows after the restart.
func start_test() -> void:
	if not available() or _time >= 0.0:
		return
	main.settings.tiles_result = []
	if tiled():
		# The normal mode always comes first.
		main.settings.tiles = false
		main.settings.tiles_test = WANTED
		main.settings.save()
		restart(false)
		return
	_samples.clear()
	_time = 0.0


func turn_off() -> void:
	_time = -1.0
	main.settings.tiles = false
	main.settings.tiles_test = 0.0
	main.settings.save()
	if tiled() and available():
		restart(false)


## Tiles work: the headset showed the game. Leaving early counts as well.
func _confirm() -> void:
	var s: Settings = main.settings
	if _seen and available() and tiled() and s.tiles and not s.tiles_sure:
		s.tiles_sure = true
		s.save()


func _exit_tree() -> void:
	_confirm()


func _process(delta: float) -> void:
	if _seen:
		_alive += delta
	_seen = _seen or _fake or main._xr_focused
	if _alive > 5.0:
		_confirm()
	if _time < 0.0:
		return
	if main.game and main.game != main.bench.game:
		# Somebody would rather play.
		_time = -1.0
		message = ""
		main.settings.tiles_test = 0.0
		main.settings.save()
		return
	# Only counts while the headset is worn.
	if not main.desktop and not main._xr_focused:
		if main.bench.game:
			# Once more from the start when it is back on.
			main.bench.clear()
			_samples.clear()
			_time = 0.0
		return
	if main.bench.game == null:
		# With an empty arena the answer could be another one: tiles pay off when
		# many things are drawn on top of each other.
		main.bench.play(Benchmark.PARTS[1])
	_time += delta
	main.menus.visible = false
	_show(true)
	message = tr("Test läuft, bitte ruhig geradeaus schauen … %d s") % ceili(SETTLE + MEASURE - _time)
	_label.text = message
	if _time > SETTLE:
		_samples.append(RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()))
	if _time > SETTLE + MEASURE:
		_time = -1.0
		main.menus.visible = true
		_show(false)
		_samples.sort()
		_done(_samples[_samples.size() / 2])
		main.bench.clear()


func _done(ms: float) -> void:
	var s: Settings = main.settings
	print("Kinetik: Treibertest %s %.2f ms" % ["Kacheln" if tiled() else "normal", ms])
	if ms < 0.05:
		# No usable time: change nothing.
		s.tiles_test = 0.0
		s.tiles = false
		s.save()
		message = tr("Die GPU-Zeit lässt sich hier nicht messen")
		if tiled():
			restart(false)
		return
	if not tiled():
		s.tiles_test = ms
		s.save()
		restart(true)
		return
	var normal := s.tiles_test
	s.tiles_test = 0.0
	s.tiles = ms < normal * BETTER
	s.tiles_sure = s.tiles  # it just ran for the whole test
	s.tiles_result = [normal, ms, _graphics()]
	s.save()
	message = ""
	if not s.tiles:
		restart(false)


## The answer may be another one with other settings.
func _graphics() -> String:
	var s: Settings = main.settings
	return "%d %d %d" % [s.resolution, s.smoothing, s.foveation]


## The menu is hidden while measuring, a song does not show it either.
func _show(on: bool) -> void:
	if on and _label == null:
		_label = Fx.label("", 60, Fx.TEXT, 0.0024)
		_label.position = Vector3(0, main.player_height, -3.0)
		main.add_child(_label)
	elif not on and _label:
		_label.queue_free()
		_label = null


func result() -> String:
	var r: Array = main.settings.tiles_result
	if message != "" or r.size() < 2:
		return message
	if r.size() > 2 and r[2] != _graphics():
		return tr("Grafik geändert: Treiber am besten neu testen")
	return tr("Test: normal %.1f ms, Kacheln %.1f ms · %s") % [r[0], r[1], tr("Kacheln an") if main.settings.tiles else tr("normal ist besser")]


func restart(with_tiles: bool) -> void:
	var env := "export %s=1; " % MARK + ("export %s=%s; " % [VAR, TILES] if with_tiles else "unset %s; " % VAR)
	print("Kinetik: starte neu, Kacheln ", "an" if with_tiles else "aus")
	relaunch(env)


## Starts the game again. env: shell commands that change the environment.
## exe: after an update, the path from before the file was replaced.
static func relaunch(env := "", exe := OS.get_executable_path()) -> void:
	var args := OS.get_cmdline_args()
	if not OS.get_cmdline_user_args().is_empty():
		args = args + PackedStringArray(["--"]) + OS.get_cmdline_user_args()
	# Wait briefly so this process has released its VR session first.
	OS.create_process("/bin/sh", PackedStringArray(["-c", "sleep 2; " + env + "exec \"$0\" \"$@\"", exe]) + args)
	(Engine.get_main_loop() as SceneTree).quit()
