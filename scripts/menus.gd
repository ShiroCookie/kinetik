class_name Menus
extends Node3D
## All menu pages: main menu, free play, settings, looks, pause and results.
## Pages only show things and report choices; sessions are run by main.gd.
##
## Round buttons are close enough to punch. Flat ones (PanelButton) sit on the
## boards behind them and are chosen with the controller's beam.

const FREE_MODES := ["rhythmus", "ausweichen", "mix", "posen", "kombi"]
const WEEKDAYS := ["So", "Mo", "Di", "Mi", "Do", "Fr", "Sa"]
const VIOLET := Color("a855f7")
## Buttons sit on an arc around the player, so all are equally easy to reach.
const REACH := 0.72
const TOP := 0.86
const LOW := 0.56

var main: Node  # main.gd
var page := ""
var buttons: Array[PunchButton] = []
var _pages := {}

var update_button: PunchButton
var update_label: Label3D
var fps_label: Label3D
var diag_label: Label3D
var _hint: Label3D
var _quit_button: PunchButton
var _quit_until := 0
var _stats_panel: Node3D

## Choices on the free play page.
var free_track := 0
var free_mode := 0
var free_level := 2
var _free_panel: Node3D
var _free_mode_button: PunchButton
var _free_level_button: PunchButton

## The open part of the settings, see TABS.
var tab := "Training"
var _tab_nodes := {}
var _tab_chips := {}
## Bring the buttons of the settings in line with the values.
var _updaters: Array[Callable] = []
var _note: Label3D
var _note_until := 0
var _plan_button: PunchButton
var _length_buttons: Array[PunchButton] = []
var height_slider: PanelSlider
## Flat buttons of the look page: {"glove": {id: button}, "orb": …, "obstacle": …}.
var look_chips := {}
var _look_panel: Node3D
var _lean_label: Label3D
var _fit_label: Label3D
var _previews := {}
var _preview_time := 0.0
var _results_panel: Node3D


func setup(p_main: Node) -> void:
	main = p_main
	free_level = main.settings.level
	_build()


## Rebuilds everything, e.g. after the body height changed.
func rebuild() -> void:
	for c in get_children():
		c.queue_free()
	buttons.clear()
	_pages.clear()
	var keep := [update_button.visible, update_label.text, diag_label.text]
	_build()
	update_button.visible = keep[0]
	update_label.text = keep[1]
	diag_label.text = keep[2]
	var p := page
	page = ""
	show_page(p)


func _build() -> void:
	_build_main()
	_build_free()
	_build_settings()
	_build_look()
	_build_pause()
	_build_results()
	_build_player()
	main.bench.build_page(self)
	for p: Node3D in _pages.values():
		p.visible = false


## "" hides all pages.
func show_page(id: String) -> void:
	page = id
	for key in _pages:
		_pages[key].visible = key == id
	if id == "":
		return
	match id:
		"main":
			_refresh_main()
		"free":
			_refresh_free()
		"settings":
			_refresh_settings()
		"look":
			_refresh_look()
	var i := 0
	for b in buttons:
		if b.is_visible_in_tree():
			b.appear(i * 0.04)
			i += 1


# ---------------------------------------------------------------- helpers

func _page(id: String) -> Node3D:
	var n := Node3D.new()
	add_child(n)
	_pages[id] = n
	return n


## Point on the arc: angle in degrees (0 = straight ahead, + = right).
func _place(n: Node3D, angle: float, height: float, dist := REACH) -> void:
	var a := deg_to_rad(angle)
	n.position = Vector3(sin(a) * dist, main.player_height * height, -cos(a) * dist)
	n.rotation.y = -a


func _button(parent: Node3D, text: String, color: Color, angle: float, height: float, action: Callable, symbol := "", sound := "select") -> PunchButton:
	var b := PunchButton.new()
	b.symbol = symbol
	b.setup(text, color)
	_place(b, angle, height)
	b.pressed.connect(func():
		main.play_ui(sound)
		action.call())
	parent.add_child(b)
	buttons.append(b)
	return b


## A flat button on a board, chosen by pointing.
func _chip(board: Node3D, text: String, size: Vector2, color: Color, pos: Vector2, action: Callable) -> PanelButton:
	var b := PanelButton.new()
	b.size = size
	b.setup(text, color)
	b.position = Vector3(pos.x, pos.y, 0.03)
	b.pressed.connect(func():
		main.play_ui("select")
		action.call())
	board.add_child(b)
	buttons.append(b)
	return b


func _text(parent: Node3D, text: String, size: int, color: Color, pos: Vector3, pixel := 0.0013) -> Label3D:
	var l := Fx.label(text, size, color, pixel)
	l.position = pos + Vector3(0, 0, 0.02)
	parent.add_child(l)
	return l


func _board(parent: Node3D, size: Vector2, color: Color, angle: float, height: float, dist: float) -> Node3D:
	var n := Fx.panel(size, color)
	_place(n, angle, height, dist)
	parent.add_child(n)
	return n


func _bar(parent: Node3D, size: Vector2, color: Color, pos: Vector3) -> void:
	var q := QuadMesh.new()
	q.size = size
	parent.add_child(Fx.mesh(q, Fx.flat_mat(color), pos + Vector3(0, 0, 0.015)))


static func bold_font(spacing := 0) -> FontVariation:
	var f := FontVariation.new()
	f.base_font = ThemeDB.fallback_font
	f.variation_embolden = 1.1
	f.spacing_glyph = spacing
	return f


## Empties a panel except its glass background (the first child).
func _clear(panel: Node3D) -> void:
	for i in range(1, panel.get_child_count()):
		panel.get_child(i).queue_free()


# ---------------------------------------------------------------- main menu

func _build_main() -> void:
	var p := _page("main")
	var h: float = main.player_height
	var title := _text(p, "KINETIK", 240, Color.WHITE, Vector3(0, h * 1.47, -3.0), 0.0026)
	title.font = bold_font(14)
	title.outline_size = 24
	title.outline_modulate = Color("7e22ce")
	var hint_board := Fx.panel(Vector2(3.5, 0.36), Fx.WARN)
	hint_board.position = Vector3(0, h * 1.17, -3.0)
	p.add_child(hint_board)
	_hint = _text(hint_board, "", 52, Fx.TEXT, Vector3.ZERO, 0.0023)

	_plan_button = _button(p, "", Fx.GOOD, -42, TOP, func(): main.start_plan(), " ")
	_length_buttons.clear()
	for i in 3:
		_length_buttons.append(_button(p, "", Fx.RIGHT, -14.0 + i * 28.0, TOP, func(): main.start_workout(_minutes(i)), str(_minutes(i))))
	_refresh_lengths()
	_button(p, "Freies\nSpiel", Fx.LEFT, -52, LOW, func(): main.open_page("free"))
	_button(p, "Tages-\nChallenge", Fx.WARN, -26, LOW, func(): main.start_challenge(), "!")
	_button(p, "Aussehen", VIOLET, 0, LOW, func(): main.open_page("look"))
	_button(p, "Einstel-\nlungen", Fx.GOOD, 26, LOW, func(): main.open_page("settings"))
	_quit_button = _button(p, "Spiel\nbeenden", Fx.BAD, 52, LOW, quit_pressed, "", "back")

	# System board on the right: FPS, version, controller diagnostics.
	var board := _board(p, Vector2(1.15, 0.8), VIOLET, 62, 0.7, 2.1)
	_text(board, "SYSTEM", 52, Fx.MUTED, Vector3(0, 0.31, 0))
	fps_label = _text(board, "", 90, Fx.TEXT, Vector3(0, 0.2, 0))
	update_label = _wrapped(board, 0.08)
	diag_label = _wrapped(board, -0.12)
	update_button = _button(p, "Update\ninstallieren", Fx.WARN, 68, TOP, func(): main.start_update())
	update_button.visible = false

	_stats_panel = Node3D.new()
	_place(_stats_panel, -62, 0.66, 2.1)
	p.add_child(_stats_panel)


func _minutes(i: int) -> int:
	return Settings.LENGTHS[main.settings.lengths][i]


func _refresh_lengths() -> void:
	for i in _length_buttons.size():
		_length_buttons[i].set_text(tr("Workout\n%d Min") % _minutes(i))
		_length_buttons[i].set_symbol(str(_minutes(i)))


func _wrapped(board: Node3D, y: float) -> Label3D:
	var l := _text(board, "", 34, Fx.MUTED, Vector3(0, y, 0))
	l.width = 1.0 / 0.0013
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## Asks once more, so a stray punch does not close the game.
func quit_pressed() -> void:
	if Time.get_ticks_msec() < _quit_until:
		print("Kinetik: beendet")
		get_tree().quit()
		return
	_quit_until = Time.get_ticks_msec() + 4000
	_quit_button.set_text("Sicher?\nNochmal wählen")
	get_tree().create_timer(4.0).timeout.connect(func():
		if is_instance_valid(_quit_button):
			_quit_button.set_text("Spiel\nbeenden"))


func _refresh_main() -> void:
	var step: int = main.plan_step()
	_plan_button.set_text(tr("Plan\n%d von %d") % [step + 1, main.PLAN.size()])
	_plan_button.set_symbol(str(main.PLAN[step][0]))
	var c: Dictionary = main.challenge()
	var best: int = main.store.best_on(main.CHALLENGE, StatsStore.today())
	_hint.text = tr("Heutige Challenge: %s\n%s") % [tr(c["name"]),
		"%s · %s" % [c["track"]["title"], tr(c["text"])] if best == 0 else tr("Geschafft! Bestwert heute: %s") % points(best)]
	_refresh_stats()


## The statistics board: streak, weekly goal and the last 7 days.
func _refresh_stats() -> void:
	var store: StatsStore = main.store
	for c in _stats_panel.get_children():
		c.queue_free()
	var glass := Fx.panel(Vector2(1.15, 1.25), Fx.LEFT)
	glass.position = Vector3(0, 0.24, -0.03)
	_stats_panel.add_child(glass)
	var week := store.week_minutes()
	var goal := store.weekly_goal_min
	var days_text := tr("Tag") if store.streak() == 1 else tr("Tage")
	_text(_stats_panel, "STATISTIK", 52, Fx.MUTED, Vector3(0, 0.78, 0))
	_text(_stats_panel, tr("%d %s in Folge") % [store.streak(), days_text], 84, Fx.TEXT, Vector3(0, 0.66, 0))
	var line := tr("%d Trainings · %d kcal") % [store.sessions.size(), int(store.total_kcal())]
	if store.best_speed() > 0.0:
		line += tr("\nHärtester Schlag: %d km/h") % roundi(store.best_speed() * 3.6)
	_text(_stats_panel, line, 48, Fx.MUTED, Vector3(0, 0.51, 0))

	# Weekly goal progress bar.
	_text(_stats_panel, tr("Diese Woche: %d / %d Min") % [int(week), goal], 48, Fx.TEXT, Vector3(0, 0.36, 0))
	var bar_w := 0.9
	var frac := clampf(week / maxf(1.0, goal), 0.0, 1.0)
	_bar(_stats_panel, Vector2(bar_w, 0.035), Color("2a2440"), Vector3(0, 0.29, 0))
	if frac > 0.0:
		_bar(_stats_panel, Vector2(bar_w * frac, 0.035), Fx.GOOD if frac >= 1.0 else Fx.RIGHT,
			Vector3(-bar_w * (1.0 - frac) / 2.0, 0.29, 0.004))

	# Minutes per day for the last 7 days.
	_text(_stats_panel, "Minuten pro Tag", 40, Fx.MUTED, Vector3(0, 0.21, 0))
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
			_bar(_stats_panel, Vector2(0.08, hgt), Fx.LEFT if i < 6 else Fx.RIGHT, Vector3(x, -0.2 + hgt / 2.0, 0))
		_text(_stats_panel, day_name, 40, Fx.MUTED, Vector3(x, -0.27, 0))


# ---------------------------------------------------------------- free play

func _build_free() -> void:
	var p := _page("free")
	_free_panel = _board(p, Vector2(2.3, 1.2), Fx.LEFT, 0, 1.31, 2.5)
	_button(p, "Voriger", Fx.LEFT, -32, TOP, func(): _pick_track(-1), "<")
	_button(p, "START", Fx.RIGHT, 0, TOP, func(): main.start_free(), "GO")
	_button(p, "Nächster", Fx.LEFT, 32, TOP, func(): _pick_track(1), ">")
	_free_mode_button = _button(p, "", Fx.GOOD, -32, LOW, func():
		free_mode = (free_mode + 1) % FREE_MODES.size()
		_refresh_free())
	_free_level_button = _button(p, "", Fx.WARN, 0, LOW, func():
		free_level = free_level % 4 + 1
		_refresh_free())
	_button(p, "Zurück", Fx.MUTED, 32, LOW, func(): main.open_page("main"), "", "back")


func _pick_track(step: int) -> void:
	free_track = posmod(free_track + step, main.tracks.size())
	_refresh_free()


## Name under which a free session is stored, so each combination has its own record.
func free_kind() -> String:
	return "%s · %s · %s" % [main.tracks[free_track]["title"], MapGen.MODE_NAMES[FREE_MODES[free_mode]], Settings.LEVEL_NAMES[free_level]]


func _refresh_free() -> void:
	var t: Dictionary = main.tracks[free_track]
	_clear(_free_panel)
	_text(_free_panel, "SONG %d / %d" % [free_track + 1, main.tracks.size()], 48, Fx.MUTED, Vector3(0, 0.49, 0), 0.0018)
	var title := _text(_free_panel, t["title"], 130, Color.WHITE, Vector3(0, 0.31, 0), 0.0018)
	title.font = bold_font()
	var best: int = main.store.best_score(free_kind())
	_text(_free_panel, "%d BPM  ·  %s  ·  %s" % [int(t["bpm"]), Game._fmt(t["length"]),
		tr("Bestwert %s") % points(best) if best > 0 else tr("noch nicht gespielt")], 56, Fx.TEXT, Vector3(0, 0.12, 0), 0.0018)
	# The song's shape: one bar per section, taller = more energy.
	var total := 0.0
	for s in t["sections"]:
		total += float(s["bars"])
	var x := -1.0
	for s in t["sections"]:
		var w := 2.0 * float(s["bars"]) / total
		var e := int(s["energy"])
		var hgt := 0.08 + e * 0.12
		_bar(_free_panel, Vector2(w - 0.02, hgt), [Color("475569"), Fx.LEFT, VIOLET, Fx.RIGHT][e], Vector3(x + w / 2.0, -0.5 + hgt / 2.0, 0))
		x += w
	_free_mode_button.set_text(tr("Modus:\n%s") % tr(MapGen.MODE_NAMES[FREE_MODES[free_mode]]))
	_free_level_button.set_text(tr("Stufe:\n%s") % tr(Settings.LEVEL_NAMES[free_level]))
	main.preview(t, FREE_MODES[free_mode])


# ---------------------------------------------------------------- settings

## Rows of the settings board from top to bottom.
const ROWS := [0.55, 0.32, 0.09, -0.14, -0.37, -0.6]
const TABS := ["Körper", "Training", "Ton", "Grafik", "Akku"]
const TIP := "Auf ein Feld zeigen und den Abzug drücken, Regler dabei ziehen"


func _build_settings() -> void:
	var p := _page("settings")
	var board := _board(p, Vector2(3.0, 2.15), Fx.GOOD, 0, 1.17, 2.6)
	var set: Settings = main.settings
	_updaters.clear()
	_tab_nodes.clear()
	for i in TABS.size():
		var id: String = TABS[i]
		_tab_chips[id] = _chip(board, id, Vector2(0.53, 0.18), Fx.GOOD, Vector2(-1.14 + i * 0.57, 0.88), func(): show_tab(id))
		_tab_nodes[id] = Node3D.new()
		board.add_child(_tab_nodes[id])

	var t: Node3D = _tab_nodes["Körper"]
	height_slider = _slider(t, 0, "Körpergröße", [main.MIN_HEIGHT, main.MAX_HEIGHT, 0.01],
		func(): return main.player_height, func(v: float): main.set_height(v), func(v: float): return "%.2f m" % v)
	_slider(t, 1, "Armlänge", [0.40, 0.85, 0.01],
		func(): return main.arm_length(), func(v: float): set.arm = v, func(v: float): return "%d cm" % roundi(v * 100.0))
	_slider(t, 2, "Gewicht", [Settings.MIN_WEIGHT, Settings.MAX_WEIGHT, 1],
		func(): return set.weight, func(v: float): set.weight = roundi(v), func(v: float): return "%d kg" % v)
	_slider(t, 3, "Wochenziel", [15, 300, 15],
		func(): return main.store.weekly_goal_min, func(v: float): main.store.set_goal(roundi(v)), func(v: float): return tr("%d Min") % v)
	_text(t, "Armlänge: Schulter bis Faust, für Aufwärmen und Cool-down.\nDas Gewicht zählt nur für die geschätzten Kalorien.", 46, Fx.MUTED, Vector3(0, ROWS[4] - 0.03, 0), 0.0018)

	t = _tab_nodes["Training"]
	_choices(t, 0, "Stufe", [["Leicht", 1], ["Normal", 2], ["Schwer", 3]], func(): return set.level, func(v):
		set.level = v
		free_level = v)
	_choices(t, 1, "Längen", Settings.LENGTHS.map(func(l): return ["%d/%d/%d" % l, Settings.LENGTHS.find(l)]),
		func(): return set.lengths, func(v):
			set.lengths = v
			_refresh_lengths())
	_switches(t, 2, "", [["Ausweichen", "dodging"], ["Kniebeugen", "squats"], ["Pendeln", "weave"]])
	_switches(t, 3, "", [["Posen", "poses"], ["Deckung", "guards"], ["Kraftschlag", "power"]])
	_switches(t, 4, "Verlauf", [["Adaptiv", "adaptive"], ["Kombis", "combos"], ["Fokus", "focus"]])
	_switches(t, 5, "", [["Aufwärmen", "warmup"], ["Cool-down", "cooldown"]])

	t = _tab_nodes["Ton"]
	_slider(t, 0, "Musik", [0, 10, 1], func(): return set.music, func(v: float): set.music = roundi(v), func(v: float): return "%d" % v)
	_slider(t, 1, "Effekte", [0, 10, 1], func(): return set.sfx, func(v: float): set.sfx = roundi(v), func(v: float): return "%d" % v)
	_slider(t, 2, "Stimme", [0, 10, 1], func(): return set.voice, func(v: float): set.voice = roundi(v), func(v: float): return "%d" % v)
	_choices(t, 3, "Ansagen", [["Aus", ""], ["English", "en"], ["Deutsch", "de"]], func(): return set.coach, func(v):
		set.coach = v
		main.coach.hush()
		main.coach.language = v
		main.coach.say("level_up"))
	_choices(t, 4, "Sprache", Lang.NAMES.keys().map(func(l): return [Lang.NAMES[l], l]), func(): return set.language, func(v):
		set.language = v
		Lang.setup(v)
		rebuild.call_deferred())

	t = _tab_nodes["Grafik"]
	_choices(t, 0, "Pixel", Settings.RESOLUTIONS.map(func(r): return ["Auto" if r == 0 else "%d %%" % roundi(100.0 * r / Settings.DISPLAY), r]),
		func(): return set.resolution, func(v):
			set.resolution = v
			main.apply_resolution())
	_choices(t, 1, "Kanten", [["2×", 2], ["4×", 4]], func(): return set.smoothing, func(v):
		set.smoothing = v
		main.apply_smoothing())
	_choices(t, 2, "Foveated", range(Settings.FOVEATION_NAMES.size()).map(func(i): return [Settings.FOVEATION_NAMES[i], i]),
		func(): return set.foveation, func(v):
			set.foveation = v
			main.apply_foveation())
	_choices(t, 3, "Bildrate", [["72 Hz", 72], ["90 Hz", 90]], func(): return set.refresh, func(v):
		set.refresh = v
		main.apply_refresh())
	_choices(t, 4, "Arena", Arena.WORLDS.keys().map(func(w): return [Arena.WORLDS[w], w]), func(): return set.world, func(v):
		set.world = v
		main.arena.world = v)

	t = _tab_nodes["Akku"]
	_choices(t, 0, "Grafik", Settings.PRESETS.keys().map(func(id): return [id, id]), set.preset, func(v):
		set.use_preset(v)
		main.apply_graphics())
	if main.driver.available():
		_choices(t, 4, "Treiber", [["Normal", false], ["Testen", true]], func(): return set.tiles, func(v):
			if v:
				main.driver.start_test()
			else:
				main.driver.turn_off())
	_row_name(t, 3, "Messlauf")
	_chip(t, Benchmark.BUTTON, Vector2(1.87, 0.17), Fx.WARN, Vector2(0.44, ROWS[3]), func(): main.bench.start())
	_text(t, "Schön: glatte Kanten und 90 Hz, braucht am meisten Strom.\nAusgewogen: genauso scharf, etwas gröbere Kanten, 72 Hz.\nSparsam: weniger Pixel, die SteamVR hochrechnet, und\nam Rand des Blickfelds gröber.",
		46, Fx.TEXT, Vector3(0, 0.2, 0), 0.0018)
	if not main.driver.available():
		_text(t, "Alles einzeln: siehe Grafik. Den Verbrauch in Watt zeigt\ndie Leistungsanzeige von SteamVR.", 46, Fx.MUTED, Vector3(0, -0.38, 0), 0.0018)

	_note = _text(board, "", 46, Fx.TEXT, Vector3(0, -0.66, 0), 0.0018)
	_text(board, TIP, 46, Fx.MUTED, Vector3(0, -0.95, 0), 0.0018)
	_button(p, "Körper\nmessen", VIOLET, -28, LOW, func():
		show_tab("Körper")
		main.calibrate())
	_button(p, "Aussehen", Fx.LEFT, 0, LOW, func(): main.open_page("look"))
	_button(p, "Zurück", Fx.MUTED, 28, LOW, func(): main.open_page("main"), "", "back")
	show_tab(tab)


func show_tab(id: String) -> void:
	tab = id
	_note_until = 0
	for key: String in _tab_nodes:
		_tab_nodes[key].visible = key == id
		_tab_chips[key].selected = key == id
	_refresh_settings()


## The line below the rows: a message, or what the graphics chip is doing. The
## numbers change twice a second, so they can be read.
func settings_note(text: String) -> void:
	if text != "" or not tab in ["Grafik", "Akku"]:
		_note.text = text
	elif Time.get_ticks_msec() >= _note_until:
		_note_until = Time.get_ticks_msec() + 500
		_note.text = main.graphics_info()


func _row_name(parent: Node3D, row: int, text: String) -> void:
	var l := _text(parent, text, 60, Fx.TEXT, Vector3(-1.38, ROWS[row], 0), 0.0018)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT


## A row with minus, slider, plus and the value. span: [low, high, step].
func _slider(parent: Node3D, row: int, text: String, span: Array, read: Callable, write: Callable, show: Callable) -> PanelSlider:
	var y: float = ROWS[row]
	_row_name(parent, row, text)
	var s := PanelSlider.new()
	s.low = span[0]
	s.high = span[1]
	s.step = span[2]
	s.size = Vector2(1.14, 0.16)
	s.setup("", Fx.GOOD)
	s.position = Vector3(0.3, y, 0.03)
	s.changed.connect(func(v: float):
		write.call(v)
		_refresh_settings())
	s.dropped.connect(func(): _change(func(): pass))
	parent.add_child(s)
	buttons.append(s)
	_plus_minus(parent, -0.42, 1.02, y, func(d: int): _change(func(): write.call(clampf(read.call() + d * s.step, s.low, s.high))))
	var label := _text(parent, "", 54, Fx.TEXT, Vector3(1.29, y, 0), 0.0018)
	_updaters.append(func():
		s.value = read.call()
		label.text = show.call(read.call()))
	return s


## A row of buttons of which one is chosen. options: [[text, value], …].
func _choices(parent: Node3D, row: int, text: String, options: Array, read: Callable, write: Callable) -> void:
	_row_name(parent, row, text)
	var w := 1.92 / options.size()
	for i in options.size():
		var value: Variant = options[i][1]
		var b := _chip(parent, options[i][0], Vector2(w - 0.05, 0.17), Fx.WARN, Vector2(-0.52 + (i + 0.5) * w, ROWS[row]), func(): _change(func(): write.call(value)))
		_updaters.append(func(): b.selected = read.call() == value)


## A row of on/off buttons. options: [[text, name of the setting], …].
## Without a name they get the whole width.
func _switches(parent: Node3D, row: int, text: String, options: Array) -> void:
	_row_name(parent, row, text)
	var left := -1.38 if text == "" else -0.52
	var w := (1.4 - left) / options.size()
	for i in options.size():
		var key: String = options[i][1]
		var b := _chip(parent, "", Vector2(w - 0.05, 0.17), Fx.WARN, Vector2(left + (i + 0.5) * w, ROWS[row]), func(): _change(func(): main.settings.set(key, not main.settings.get(key))))
		_updaters.append(func():
			b.selected = main.settings.get(key)
			b.set_text("%s: %s" % [tr(options[i][0]), tr("An") if b.selected else tr("Aus")]))


## A minus button at x0 and a plus button at x1.
func _plus_minus(board: Node3D, x0: float, x1: float, y: float, change: Callable) -> void:
	_chip(board, "−", Vector2(0.17, 0.16), Fx.LEFT, Vector2(x0, y), func(): change.call(-1))
	_chip(board, "+", Vector2(0.17, 0.16), Fx.LEFT, Vector2(x1, y), func(): change.call(1))


func _change(what: Callable) -> void:
	what.call()
	main.apply_power()
	main.settings.save()
	main.settings.apply_audio()
	_refresh_settings()


func _refresh_settings() -> void:
	for u: Callable in _updaters:
		u.call()


# ---------------------------------------------------------------- looks

const LOOKS := [["glove", "HANDSCHUHE", -1.2], ["orb", "ORBS", 0.0], ["obstacle", "HINDERNISSE", 1.2]]


static func _look_options(what: String) -> Dictionary:
	return {"glove": Skins.GLOVES, "orb": Skins.ORBS, "obstacle": Skins.OBSTACLES}[what]


func _build_look() -> void:
	var p := _page("look")
	_look_panel = _board(p, Vector2(3.8, 1.9), VIOLET, 0, 1.17, 2.7)
	look_chips.clear()
	_previews.clear()
	for i in LOOKS.size():
		var what: String = LOOKS[i][0]
		var x: float = LOOKS[i][2]
		_text(_look_panel, LOOKS[i][1], 52, Fx.MUTED, Vector3(x, 0.81, 0), 0.0018)
		look_chips[what] = {}
		var options := _look_options(what)
		var y := -0.06
		for id: String in options:
			look_chips[what][id] = _chip(_look_panel, options[id], Vector2(1.0, 0.16), Fx.LEFT, Vector2(x, y), func(): _choose_look(what, id))
			y -= 0.19
		# The same by punching: one step further per punch.
		_button(p, ["Handschuhe", "Orbs", "Hindernisse"][i], VIOLET, -42 + i * 28, LOW, func():
			var ids := options.keys()
			_choose_look(what, ids[(ids.find(main.settings.get(what)) + 1) % ids.size()]))
	_lean_label = _text(_look_panel, "", 40, Fx.MUTED, Vector3(LOOKS[0][2], -0.83, 0), 0.0016)
	_plus_minus(_look_panel, LOOKS[0][2] - 0.42, LOOKS[0][2] + 0.42, -0.83, func(d: int):
		main.settings.glove_lean = clampi(main.settings.glove_lean + d * 5, -90, 90)
		_apply_look())
	_fit_label = _text(_look_panel, "Stehen die Handschuhe schief?", 40, Fx.MUTED, Vector3(LOOKS[1][2], -0.61, 0), 0.0016)
	_chip(_look_panel, "Fäuste ausrichten", Vector2(1.0, 0.16), Fx.GOOD, Vector2(LOOKS[1][2], -0.83), func(): main.align_fists())
	_button(p, "Zurück", Fx.MUTED, 42, LOW, func(): main.open_page("main"), "", "back")


func fit_note(text: String) -> void:
	_fit_label.text = text


func refresh_lean() -> void:
	_lean_label.text = tr("Winkel %d°") % main.settings.glove_lean


func _choose_look(what: String, id: String) -> void:
	main.settings.set(what, id)
	_apply_look()


func _apply_look() -> void:
	main.settings.save()
	main.apply_look()
	_refresh_look()


func _refresh_look() -> void:
	var set: Settings = main.settings
	for what: String in look_chips:
		for id: String in look_chips[what]:
			look_chips[what][id].selected = id == set.get(what)
	refresh_lean()
	_show_preview("glove", _glove_preview())
	_show_preview("orb", _orb_preview())
	_show_preview("obstacle", _obstacle_preview("slant"))
	_preview_time = 0.0


## Puts a small model above the choices.
func _show_preview(what: String, n: Node3D) -> void:
	if is_instance_valid(_previews.get(what)):
		_previews[what].queue_free()
	_previews[what] = n
	_look_panel.add_child(n)


func _glove_preview() -> Node3D:
	var n := Skins.model("glove_" + Skins.glove, Fx.RIGHT, "glove")
	n.position = Vector3(LOOKS[0][2], 0.42, 0.3)
	n.rotation_degrees = Vector3(18, 215, 0)
	n.scale = Vector3.ONE * 2.4
	return n


func _orb_preview() -> Node3D:
	var n := Node3D.new()
	n.position = Vector3(LOOKS[1][2], 0.42, 0.2)
	for i in 2:
		var t := Target.new()
		t.setup(["L", "R"][i], ["jab", "hook"][i], 0.0)
		t.position.x = [-0.3, 0.12][i]
		n.add_child(t)
	n.scale = Vector3.ONE * 1.1
	return n


func _obstacle_preview(type: String) -> Node3D:
	var o := Obstacle.new()
	o.setup(type, "L", 0.0, 1.4)
	o.position = Vector3(LOOKS[2][2], 0.1, 0.12)
	o.scale = Vector3.ONE * 0.25
	return o


func _process(delta: float) -> void:
	if page != "look" or _previews.is_empty():
		return
	_preview_time += delta
	_previews["glove"].rotate_y(delta * 0.7)
	# Shows each kind of obstacle in turn.
	var type: String = ["slant", "bar", "wall"][int(_preview_time / 2.5) % 3]
	if _previews["obstacle"].type != type:
		_show_preview("obstacle", _obstacle_preview(type))


# ---------------------------------------------------------------- pause

func _build_pause() -> void:
	var p := _page("pause")
	var title := _text(p, "PAUSE", 200, Color.WHITE, Vector3(0, main.player_height * 1.2, -2.6), 0.0026)
	title.font = bold_font(10)
	_button(p, "Weiter", Fx.GOOD, -32, 0.8, func(): main.resume())
	_button(p, "Block\nüberspringen", Fx.LEFT, 0, 0.8, func(): main.skip_block())
	_button(p, "Training\nbeenden", Fx.BAD, 32, 0.8, func(): main.end_session_early(), "", "back")


## Before a workout, if the eyes are at another height than last time.
func _build_player() -> void:
	var p := _page("player")
	var board := _board(p, Vector2(3.0, 0.95), Fx.LEFT, 0, 1.1, 2.6)
	var title := _text(board, "SPIELT JEMAND ANDERES?", 90, Fx.TEXT, Vector3(0, 0.24, 0), 0.0018)
	title.font = bold_font(6)
	_text(board, "Deine Größe passt nicht zum letzten Mal.\nBitte gerade stehen und auswählen.", 60, Fx.MUTED, Vector3(0, -0.14, 0), 0.0018)
	_button(p, "Jemand\nanderes", Fx.LEFT, -17, 0.72, func(): main.answer_player(true))
	_button(p, "Ich bin's\nnoch", Fx.GOOD, 17, 0.72, func(): main.answer_player(false))


# ---------------------------------------------------------------- results

func _build_results() -> void:
	var p := _page("results")
	_results_panel = _board(p, Vector2(3.5, 1.5), VIOLET, 0, 1.3, 2.7)
	_button(p, "Nochmal", Fx.RIGHT, -17, 0.72, func(): main.repeat_session())
	_button(p, "Menü", Fx.LEFT, 17, 0.72, func(): main.open_page("main"), "", "back")


## t: totals of the session. best_before: record before this session.
## tip: see Technique.tip().
func fill_results(kind: String, t: Dictionary, best_before: int, tip := "") -> void:
	var store: StatsStore = main.store
	_clear(_results_panel)
	var rank := StatsStore.rank(t)
	var color: Color = {"S": Fx.WARN, "A": Fx.GOOD, "B": Fx.LEFT, "C": Fx.RIGHT, "D": Fx.MUTED}[rank]
	var big := _text(_results_panel, rank, 420, color, Vector3(-1.32, 0.02, 0), 0.0019)
	big.font = bold_font()
	var halo := Fx.halo(color, 1.5, 0.4)
	halo.position = Vector3(-1.32, 0.02, -0.05)
	_results_panel.add_child(halo)
	_text(_results_panel, "RANG", 44, Fx.MUTED, Vector3(-1.32, 0.52, 0), 0.0018)
	_text(_results_panel, Lang.parts(kind), 64, Fx.TEXT, Vector3(0.38, 0.6, 0), 0.0018)

	var hits: int = t["perfect"] + t["good"] + t["ok"]
	var dodged: int = t["dodges"] + t.get("guards_ok", 0) + t.get("poses_ok", 0)
	var to_dodge: int = t["obstacles"] + t.get("guards", 0) + t.get("poses", 0)
	var tiles := [
		[points(t["score"]), "NEUER REKORD!" if t["score"] > best_before else "Punkte"],
		["%d %%" % roundi(100.0 * hits / maxf(1.0, t["punches"])), tr("%d von %d getroffen") % [hits, t["punches"]]],
		[str(t["max_combo"]), "beste Combo"],
		["%d km/h" % roundi(float(t.get("top_speed", 0.0)) * 3.6), "härtester Schlag"],
		["%d / %d" % [dodged, to_dodge], "ausgewichen"] if to_dodge > 0 or t.get("combos", 0) == 0 else
			["%d / %d" % [t["combos_ok"], t["combos"]], "saubere Kombis"],
		["%d kcal" % int(t["kcal"]), tr("in %s (geschätzt)") % Game._fmt(t["seconds"])],
	]
	for i in tiles.size():
		var pos := Vector3(-0.52 + (i % 3) * 0.9, 0.32 - (i / 3) * 0.44, 0)
		var special: bool = tiles[i][1] == "NEUER REKORD!"
		_text(_results_panel, tiles[i][0], 92, Fx.WARN if special else Color.WHITE, pos, 0.0018)
		_text(_results_panel, tiles[i][1], 50, Fx.WARN if special else Fx.MUTED, pos + Vector3(0, -0.14, 0), 0.0018)
	if tip != "":
		# One thing to take along; days in a row and the week are in the main menu.
		_text(_results_panel, tip, 56, Fx.GOOD, Vector3(0.38, -0.51, 0), 0.0018)
		return
	_text(_results_panel, tr("%d %s in Folge  ·  Woche: %d / %d Min") % [store.streak(), tr("Tag") if store.streak() == 1 else tr("Tage"),
		int(store.week_minutes()), store.weekly_goal_min], 50, Fx.TEXT, Vector3(0.38, -0.57, 0), 0.0018)


## 684300 → "684.300"
static func points(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = ("," if Lang.english() else ".") + s.right(3) + out
		s = s.left(-3)
	return s + out
