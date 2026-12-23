class_name Benchmark
extends Node3D
## "Messlauf": plays the same scenes every time and measures them, so numbers
## from the real headset can be compared. The player only looks ahead.
##
## A normal block (Game) runs, but this node takes the place of main.gd for it,
## with its own head, gloves and autopilot. So nobody has to move, and nothing
## gets into the statistics. DriverTune uses one of the scenes as well.

const SONG := "neon_puls"
const SEED := 7
## Two full bars of dodging, four of punches, two of dodging. The last scene is
## the end of the song.
const PARTS := [
	{"name": "Berge", "world": "berge", "from": 22.5, "seconds": 15.0},
	{"name": "Stadt", "world": "stadt", "from": 22.5, "seconds": 15.0},
	{"name": "Weltall", "world": "all", "from": 22.5, "seconds": 15.0},
	{"name": "Finale", "world": "all", "from": 80.0, "seconds": 12.0},
]
## Seconds at the start of each scene that do not count: things are loaded, and
## the new world rises.
const SETTLE := 2.0
## A frame counts as a hitch if it takes longer than this many display intervals.
const HITCH := 1.5
const KEEP := 10
const BUTTON := "Starten (etwa 1 Minute)"
const COLUMNS := ["Szene", "GPU", "GPU 95 %", "CPU", "Skripte", "Ruckler", "längstes Bild"]

var main: Node  # main.gd
var path := "user://messlauf.txt"
## The last result: {"rows", "setup", "hz", "date", "before"}, see _finish().
var last := {}

## What Game wants to know from its main.
var autotest := true
var idle_test := false
var desktop := false
var player_height := 1.75
var arena: Arena
var settings: Settings:
	get: return main.settings
var coach: Coach
var head := Node3D.new()
var hands := {}
## The block that is running now, also while DriverTune measures.
var game: Game

var _part := -1
var _time := 0.0
var _rows: Array[Dictionary] = []
var _samples := {}
var _frame_start := 0
var _frame_ms := 0.0
var _sign: Node3D
var _label: Label3D
var _board: Node3D
var _menus: Menus
## Autotest: shorter scenes.
var _short := false


func setup(p_main: Node) -> void:
	main = p_main
	arena = main.arena
	coach = Coach.new()
	coach.language = ""
	add_child(coach)
	add_child(head)
	# After everything else, so all scripts of the frame are measured.
	process_priority = 1000
	get_tree().process_frame.connect(_on_frame)


func start() -> void:
	if main.game or _part >= 0:
		return
	if not main.desktop and not main.autotest:
		XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
	_measure(true)
	_rows.clear()
	_sign = Fx.panel(Vector2(3.4, 0.5), Fx.GOOD)
	_sign.position = Vector3(0, main.player_height * 1.52, -4.0)
	add_child(_sign)
	_label = Fx.label("", 60, Fx.TEXT, 0.0024)
	_label.position.z = 0.02
	_sign.add_child(_label)
	_begin(0)


## Ends it without a result. Does nothing while DriverTune measures.
func stop() -> void:
	if _part < 0:
		return
	_part = -1
	_sign.queue_free()
	_measure(false)
	clear()


## In VR the times are always measured.
func _measure(on: bool) -> void:
	if main.desktop or main.autotest:
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), on)


func _begin(part: int) -> void:
	_part = part
	_time = 0.0
	_samples = {"gpu": [], "cpu": [], "script": [], "frame": []}
	_label.text = tr("Messlauf %d von %d · %s\nBitte ruhig stehen und geradeaus schauen") % [part + 1, PARTS.size(), tr(PARTS[part]["name"])]
	play(PARTS[part])


## Shows one of the PARTS until the next one or clear().
func play(part: Dictionary) -> void:
	if game:
		game.queue_free()
	else:
		_prepare()
	arena.world = part["world"]
	arena.set_theme("mix")
	game = Game.new()
	add_child(game)
	# Everybody else sees a running block: no menu, no beams.
	main.game = game
	var track: Dictionary = main.tracks.filter(func(t): return t["id"] == SONG)[0]
	game.start(self, track, "mix", 3, "", Game.LEAD_IN, {"seed": SEED, "grand": true, "without": ["poses"]})
	# Straight to the place in the song.
	game.song_time = part["from"]
	while game.next_idx < game.events.size() and game.events[game.next_idx]["t"] < game.song_time + 0.5:
		game.next_idx += 1


func _prepare() -> void:
	main.menu_music.stop()
	main.menus.show_page("")
	player_height = main.player_height
	# Always the same looks, whatever the player has chosen.
	Settings.new().apply_look()
	for side: String in ["L", "R"]:
		main.hands[side].visible = false
		var h := Hand.new()
		h.setup(side, null)
		h.manual = true
		add_child(h)
		hands[side] = h


## Back to the settings page, everything as it was before.
func clear() -> void:
	if game == null:
		return
	game.queue_free()
	game = null
	main.game = null
	for side: String in hands:
		hands[side].queue_free()
		main.hands[side].visible = true
	hands.clear()
	settings.apply_look()
	arena.world = settings.world
	main.open_page("settings")


## Before the scripts of a frame. In VR the headset sets the pace of the frames,
## the waiting happens just before this.
func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	_frame_ms = (now - _frame_start) / 1000.0
	_frame_start = now


func _process(delta: float) -> void:
	if _part < 0:
		return
	# Not Performance.TIME_PROCESS: that is the longest frame of the last second,
	# together with the drawing.
	var script_ms := (Time.get_ticks_usec() - _frame_start) / 1000.0
	_time += delta
	if _time > SETTLE:
		var view := get_viewport().get_viewport_rid()
		# These two are from a frame or two before.
		_samples["gpu"].append(RenderingServer.viewport_get_measured_render_time_gpu(view))
		_samples["cpu"].append(RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu())
		_samples["script"].append(script_ms)
		_samples["frame"].append(_frame_ms)
	var seconds: float = PARTS[_part]["seconds"]
	if _short and _part < PARTS.size() - 1:
		seconds = 4.0
	if _time < seconds:
		return
	_rows.append(_summary(PARTS[_part]["name"], _samples, 1000.0 / _hz()))
	_rows[-1]["samples"] = _samples["gpu"]
	_rows[-1]["missed"] = game.stats["missed"]
	_rows[-1]["hits"] = game.stats["perfect"] + game.stats["finales_ok"]
	if _part + 1 < PARTS.size():
		_begin(_part + 1)
	else:
		_finish()


func _hz() -> int:
	if main.desktop or main.autotest:
		var rate := DisplayServer.screen_get_refresh_rate()
		return roundi(rate) if rate > 0.0 else 60
	return Engine.physics_ticks_per_second


## interval: milliseconds between two pictures on the display.
static func _summary(part: String, samples: Dictionary, interval: float) -> Dictionary:
	var frames: Array = samples["frame"]
	return {"name": part, "gpu": _share(samples["gpu"], 0.5), "gpu95": _share(samples["gpu"], 0.95),
		"cpu": _share(samples["cpu"], 0.5), "script": _share(samples["script"], 0.5),
		"hitches": frames.filter(func(ms): return ms > interval * HITCH).size(), "longest": _share(frames, 1.0), "frames": frames.size()}


## The value that this share of all values does not exceed. 0.5 = median.
static func _share(values: Array, share: float) -> float:
	if values.is_empty():
		return 0.0
	var sorted := values.duplicate()
	sorted.sort()
	return sorted[clampi(ceili(sorted.size() * share) - 1, 0, sorted.size() - 1)]


func _finish() -> void:
	var gpu := []
	for r in _rows:
		gpu += r["samples"]
		r.erase("samples")
	var runs := _load_runs()
	last = {"rows": _rows.duplicate(), "setup": _setup(), "hz": _hz(), "date": Time.get_datetime_string_from_system(false, true),
		"gpu": _share(gpu, 0.5), "before": _numbers(runs[0]) if not runs.is_empty() else {}}
	var text := _text()
	last["saved"] = _save(runs, text)
	print("Kinetik: ", text, "\n", _place())
	stop()
	_fill()
	main.open_page("bench")
	main.play_ui("finish")


# ---------------------------------------------------------------- the result

## Everything the numbers depend on, in German, see Lang.parts().
func _setup() -> Array:
	var view := get_viewport()
	var vr: bool = not main.desktop and not main.autotest
	var size := Vector2i(main.xr_interface.get_render_target_size()) if vr else Vector2i(view.get_visible_rect().size)
	var foveated: int = settings.foveation if vr and main.xr_interface.is_foveation_supported() else 0
	var out := ["Build %d" % int(main.version["build"]), "%d × %d" % [size.x, size.y], "%d Hz" % _hz(),
		"MSAA 4×" if view.msaa_3d == Viewport.MSAA_4X else "MSAA 2×", "Foveated " + Settings.FOVEATION_NAMES[foveated],
		"Kacheln an" if DriverTune.tiled() else "Kacheln aus", RenderingServer.get_video_adapter_name()]
	if main._power_saving:
		out.append("niedriger Takt")
	if arena.detail_step > 0:
		out.append("weniger Details")
	return out


static func _ms(value: float, digits := 2) -> String:
	if value <= 0.0:
		return "–"
	return String.num(value, digits).pad_decimals(digits).replace(".", "." if Lang.english() else ",")


## The table without its head, as texts.
func _cells() -> Array:
	return last["rows"].map(func(r): return [tr(r["name"]), _ms(r["gpu"]), _ms(r["gpu95"]), _ms(r["cpu"]), _ms(r["script"]),
		str(int(r["hitches"])), _ms(r["longest"], 1)])


## One line: what was different in the run before, and what it changed.
func _compare() -> String:
	var old: Dictionary = last["before"]
	if float(old.get("gpu", 0.0)) <= 0.0 or last["gpu"] <= 0.0:
		return ""
	var other: Array = old.get("setup", [])
	var with := Lang.parts(" · ".join(other.filter(func(s): return not s in last["setup"])))
	if other == last["setup"]:
		with = tr("gleichen Einstellungen")
	elif with == "":
		with = tr("anderen Einstellungen")
	return tr("Zuletzt mit %s: GPU %s statt %s ms") % [with, _ms(last["gpu"], 1), _ms(old["gpu"], 1)]


func _limits() -> String:
	return tr("Zeiten in ms, bei %d Hz ist Platz für %s. Ruckler: Bilder, die deutlich zu spät kamen.") % [last["hz"], _ms(1000.0 / last["hz"], 1)]


## For the file and the log. The last line is for _numbers().
func _text() -> String:
	var lines := PackedStringArray([tr("Messlauf") + " " + last["date"], Lang.parts(" · ".join(last["setup"]))])
	for row: Array in [COLUMNS.map(func(c): return tr(c))] + _cells():
		var line: String = row[0].rpad(12)
		for i in range(1, row.size()):
			line += row[i].lpad(15 if i == row.size() - 1 else 10)
		lines.append(line)
	lines.append(_limits())
	if _compare() != "":
		lines.append(_compare())
	lines.append("# " + JSON.stringify({"gpu": last["gpu"], "setup": last["setup"], "rows": last["rows"]}))
	return "\n".join(lines)


func _load_runs() -> Array:
	if not FileAccess.file_exists(path):
		return []
	return Array(FileAccess.get_file_as_string(path).strip_edges().split("\n\n", false))


static func _numbers(run: String) -> Dictionary:
	var line := run.get_slice("\n", run.get_slice_count("\n") - 1)
	var found: Variant = JSON.parse_string(line.substr(2)) if line.begins_with("# {") else null
	return found if found is Dictionary else {}


## Newest first.
func _save(runs: Array, text: String) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	return f != null and f.store_string("\n\n".join(([text] + runs).slice(0, KEEP)) + "\n")


func _place() -> String:
	if not last["saved"]:
		return tr("Konnte nicht gespeichert werden")
	var file := ProjectSettings.globalize_path(path)
	# Without the name of the user, for screenshots.
	var home := OS.get_environment("HOME")
	return tr("Gespeichert: %s") % ("~" + file.trim_prefix(home) if home != "" and file.begins_with(home + "/") else file)


## Called by Menus, also when it builds everything anew.
func build_page(menus: Menus) -> void:
	_menus = menus
	var p := menus._page("bench")
	_board = menus._board(p, Vector2(3.7, 1.75), Fx.GOOD, 0, 1.17, 2.7)
	menus._button(p, "Nochmal", Fx.RIGHT, -17, 0.58, start)
	menus._button(p, "Zurück", Fx.MUTED, 17, 0.58, func(): main.open_page("settings"), "", "back")
	_fill()


func _fill() -> void:
	if last.is_empty():
		return
	_menus._clear(_board)
	_menus._text(_board, tr("Messlauf") + "  ·  " + last["date"], 64, Color.WHITE, Vector3(0, 0.75, 0), 0.0018)
	_wide(Lang.parts(" · ".join(last["setup"])), Fx.TEXT, 0.55)
	var cells := _cells()
	for i in COLUMNS.size():
		var x := -1.62 if i == 0 else -0.55 + (i - 1) * 0.42 + (0.12 if i == COLUMNS.size() - 1 else 0.0)
		var column := "\n".join(cells.map(func(row): return row[i]))
		for l: Label3D in [_menus._text(_board, COLUMNS[i], 44, Fx.MUTED, Vector3(x, 0.32, 0), 0.0016),
				_menus._text(_board, column, 60, Fx.TEXT, Vector3(x, -0.02, 0), 0.0018)]:
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT
	_wide(_compare(), Fx.WARN, -0.4)
	_wide(_limits(), Fx.MUTED, -0.57)
	_wide(_place(), Fx.MUTED, -0.74)


func _wide(text: String, color: Color, y: float) -> void:
	var l := _menus._text(_board, text, 44, color, Vector3(0, y, 0), 0.0016)
	l.width = 3.5 / 0.0016
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


# ---------------------------------------------------------------- test

## Autotest: a short run gives sensible numbers and changes nothing else.
func test() -> void:
	path = "user://messlauf_test.txt"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	_short = true
	settings.glove = "mma"
	settings.world = "stadt"
	var state := func() -> Array: return [FileAccess.get_file_as_string(main.store.path), main.store.sessions.size(), main.store.plan_step,
		FileAccess.get_file_as_string(settings.path), settings.glove, settings.world, main.player_height, main.session]
	var before: Array = state.call()
	start()
	while game:
		await get_tree().process_frame
	var good: bool = main.menus.page == "bench" and last["rows"].size() == PARTS.size() and _load_runs().size() == 1
	for r in last["rows"]:
		good = good and r["frames"] > 100 and r["script"] > 0.0 and r["longest"] >= r["script"] and r["hits"] > 0 and r["missed"] == 0
	# Taking the headset off ends it, without a result.
	start()
	for i in 20:
		await get_tree().process_frame
	main._pause()
	good = good and game == null and main.game == null and main.menus.page == "settings" and _load_runs().size() == 1
	good = good and before == state.call() and Skins.glove == "mma" and arena.world == "stadt" and main.hands["L"].visible
	print("TEST benchmark ok=", good, " ", last["rows"])
	# Only the last runs stay, and what was different is named.
	last["gpu"] = 4.0
	last["setup"][3] = "MSAA 4×"
	for i in 12:
		_save(_load_runs(), _text())
	var kept := _load_runs()
	last["before"] = _numbers(kept[0])
	last["gpu"] = 3.06
	last["setup"] = last["setup"].duplicate()
	last["setup"][3] = "MSAA 2×"
	good = kept.size() == KEEP and _compare() == "Zuletzt mit MSAA 4×: GPU 3,1 statt 4,0 ms"
	Lang.setup("en")
	good = good and _compare() == "Last time with MSAA 4×: GPU 3.1 instead of 4.0 ms"
	var words := RegEx.create_from_string("[äöüß]|\\b(Berge|Stadt|Weltall|Szene|Skripte|Ruckler|Kacheln|Aus|bei|statt|mit)\\b")
	good = good and words.search(_text().get_slice("\n# ", 0)) == null
	Lang.setup(settings.language)
	print("TEST benchmark file ok=", good)
	settings.glove = "armor"
	settings.world = "mix"
	settings.apply_look()
	arena.world = settings.world
