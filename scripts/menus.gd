class_name Menus
extends Node3D
## All menu pages: main menu, free play, settings, looks, pause and results.
## Pages only show things and report choices; sessions are run by main.gd.
##
## Round buttons are close enough to punch. Flat ones (PanelButton) sit on the
## boards behind them and are chosen with the controller's beam.

const WORKOUT_MINUTES := [10, 20, 30]
const FREE_MODES := ["rhythmus", "ausweichen", "mix", "posen"]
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

var _settings_panel: Node3D
var _level_chips := {}
var _adaptive_chip: PanelButton
var _poses_chip: PanelButton
var _foveation_chip: PanelButton
var _resolution_chip: PanelButton
var _smoothing_chip: PanelButton
var _refresh_chip: PanelButton
var graphics_label: Label3D
var height_slider: PanelSlider
## Flat buttons of the look page: {"glove": {id: button}, "orb": …, "obstacle": …}.
var look_chips := {}
var _look_panel: Node3D
var _lean_label: Label3D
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

	for i in WORKOUT_MINUTES.size():
		var m: int = WORKOUT_MINUTES[i]
		_button(p, "Workout\n%d Min" % m, Fx.RIGHT, -32.0 + i * 32.0, TOP, func(): main.start_workout(m), str(m))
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
	update_button = _button(p, "Update\ninstallieren", Fx.WARN, 60, TOP, func(): main.start_update())
	update_button.visible = false

	_stats_panel = Node3D.new()
	_place(_stats_panel, -62, 0.66, 2.1)
	p.add_child(_stats_panel)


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
	var c: Dictionary = main.challenge()
	var best: int = main.store.best_on(main.CHALLENGE, StatsStore.today())
	_hint.text = "Heutige Challenge: %s\n%s" % [c["name"],
		"%s · %s" % [c["track"]["title"], c["text"]] if best == 0 else "Geschafft! Bestwert heute: %s" % points(best)]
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
	var days_text := "Tag" if store.streak() == 1 else "Tage"
	_text(_stats_panel, "STATISTIK", 52, Fx.MUTED, Vector3(0, 0.78, 0))
	_text(_stats_panel, "%d %s in Folge" % [store.streak(), days_text], 84, Fx.TEXT, Vector3(0, 0.66, 0))
	var line := "%d Trainings · %d kcal" % [store.sessions.size(), int(store.total_kcal())]
	if store.best_speed() > 0.0:
		line += "\nHärtester Schlag: %d km/h" % roundi(store.best_speed() * 3.6)
	_text(_stats_panel, line, 48, Fx.MUTED, Vector3(0, 0.51, 0))

	# Weekly goal progress bar.
	_text(_stats_panel, "Diese Woche: %d / %d Min" % [int(week), goal], 48, Fx.TEXT, Vector3(0, 0.36, 0))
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
		"Bestwert %s" % points(best) if best > 0 else "noch nicht gespielt"], 56, Fx.TEXT, Vector3(0, 0.12, 0), 0.0018)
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
	_free_mode_button.set_text("Modus:\n%s" % MapGen.MODE_NAMES[FREE_MODES[free_mode]])
	_free_level_button.set_text("Stufe:\n%s" % Settings.LEVEL_NAMES[free_level])
	main.preview(t, FREE_MODES[free_mode])


# ---------------------------------------------------------------- settings

## Rows of the settings board from top to bottom.
const ROWS := [0.75, 0.555, 0.36, 0.165, -0.03, -0.225, -0.42, -0.615]


func _build_settings() -> void:
	var p := _page("settings")
	# Texts and bars are redrawn after every change, the buttons stay.
	_settings_panel = _board(p, Vector2(3.0, 2.15), Fx.GOOD, 0, 1.17, 2.6)
	var fixed := Node3D.new()
	_place(fixed, 0, 1.17, 2.6)
	p.add_child(fixed)
	var set: Settings = main.settings
	var changes := [
		func(d: int): set.music = clampi(set.music + d, 0, 10),
		func(d: int): set.sfx = clampi(set.sfx + d, 0, 10),
		func(d: int): main.store.set_goal(main.store.weekly_goal_min + d * 15)]
	for i in changes.size():
		_plus_minus(fixed, -0.42, 1.02, ROWS[i], func(d: int): _change(func(): changes[i].call(d)))
	height_slider = PanelSlider.new()
	height_slider.low = main.MIN_HEIGHT
	height_slider.high = main.MAX_HEIGHT
	height_slider.size = Vector2(1.14, 0.16)
	height_slider.setup("", Fx.GOOD)
	height_slider.position = Vector3(0.3, ROWS[3], 0.03)
	height_slider.changed.connect(func(v: float):
		main.set_height(v)
		_refresh_settings())
	height_slider.dropped.connect(func(): _change(func(): pass))
	fixed.add_child(height_slider)
	buttons.append(height_slider)
	_plus_minus(fixed, -0.42, 1.02, ROWS[3], func(d: int): _change(func(): main.set_height(main.player_height + d * 0.01)))
	_level_chips.clear()
	for l in [1, 2, 3]:
		_level_chips[l] = _chip(fixed, Settings.LEVEL_NAMES[l], Vector2(0.52, 0.16), Fx.WARN, Vector2(-0.24 + (l - 1) * 0.57, ROWS[4]), func(): _change(func():
			set.level = l
			free_level = l))
	_adaptive_chip = _chip(fixed, "", Vector2(0.8, 0.16), Fx.WARN, Vector2(-0.10, ROWS[5]), func(): _change(func(): set.adaptive = not set.adaptive))
	_poses_chip = _chip(fixed, "", Vector2(0.8, 0.16), Fx.WARN, Vector2(0.76, ROWS[5]), func(): _change(func(): set.poses = not set.poses))
	_foveation_chip = _chip(fixed, "", Vector2(0.72, 0.16), Fx.WARN, Vector2(-0.14, ROWS[6]), func(): _change(func():
		set.foveation = (set.foveation + 1) % Settings.FOVEATION_NAMES.size()
		main.apply_foveation()))
	_resolution_chip = _chip(fixed, "", Vector2(0.66, 0.16), Fx.WARN, Vector2(0.59, ROWS[6]), func(): _change(func():
		set.resolution = Settings.RESOLUTIONS[(Settings.RESOLUTIONS.find(set.resolution) + 1) % Settings.RESOLUTIONS.size()]
		main.apply_resolution()))
	_refresh_chip = _chip(fixed, "", Vector2(0.4, 0.16), Fx.WARN, Vector2(1.16, ROWS[6]), func(): _change(func():
		set.refresh = 72 if set.refresh > 72 else 90
		main.apply_refresh()))
	_smoothing_chip = _chip(fixed, "", Vector2(1.0, 0.16), Fx.WARN, Vector2(0.0, ROWS[7]), func(): _change(func():
		set.smoothing = 2 if set.smoothing > 2 else 4
		main.apply_smoothing()))
	graphics_label = _text(fixed, "", 46, Fx.TEXT, Vector3(0, -0.81, 0), 0.0018)
	_button(p, "Größe\nmessen", VIOLET, -28, LOW, func(): main.calibrate())
	_button(p, "Aussehen", Fx.LEFT, 0, LOW, func(): main.open_page("look"))
	_button(p, "Zurück", Fx.MUTED, 28, LOW, func(): main.open_page("main"), "", "back")


## A minus button at x0 and a plus button at x1.
func _plus_minus(board: Node3D, x0: float, x1: float, y: float, change: Callable) -> void:
	_chip(board, "−", Vector2(0.17, 0.16), Fx.LEFT, Vector2(x0, y), func(): change.call(-1))
	_chip(board, "+", Vector2(0.17, 0.16), Fx.LEFT, Vector2(x1, y), func(): change.call(1))


func _change(what: Callable) -> void:
	what.call()
	main.settings.save()
	main.settings.apply_audio()
	_refresh_settings()


func _refresh_settings() -> void:
	var set: Settings = main.settings
	_clear(_settings_panel)
	_text(_settings_panel, "EINSTELLUNGEN", 52, Fx.MUTED, Vector3(0, 0.93, 0), 0.0018)
	var rows := [["Musik", set.music / 10.0, "%d" % set.music], ["Effekte", set.sfx / 10.0, "%d" % set.sfx],
		["Wochenziel", main.store.weekly_goal_min / 300.0, "%d Min" % main.store.weekly_goal_min], ["Körpergröße"], ["Stufe"], ["Training"], ["Grafik"]]
	for i in rows.size():
		var y: float = ROWS[i]
		var name_l := _text(_settings_panel, rows[i][0], 60, Fx.TEXT, Vector3(-1.38, y, 0), 0.0018)
		name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		if rows[i].size() == 1:
			continue
		_bar(_settings_panel, Vector2(1.1, 0.06), Color("2a2440"), Vector3(0.3, y, 0))
		var f := clampf(rows[i][1], 0.005, 1.0)
		_bar(_settings_panel, Vector2(1.1 * f, 0.06), Fx.LEFT if i < 2 else Fx.RIGHT, Vector3(0.3 - 0.55 * (1.0 - f), y, 0.004))
		_text(_settings_panel, rows[i][2], 54, Fx.TEXT, Vector3(1.29, y, 0), 0.0018)
	height_slider.value = main.player_height
	_text(_settings_panel, "%.2f m" % main.player_height, 54, Fx.TEXT, Vector3(1.29, ROWS[3], 0), 0.0018)
	_text(_settings_panel, "Auf ein Feld zeigen und den Abzug drücken, Regler dabei ziehen", 46, Fx.MUTED, Vector3(0, -0.97, 0), 0.0018)
	for l: int in _level_chips:
		_level_chips[l].selected = l == set.level
	_adaptive_chip.selected = set.adaptive
	_adaptive_chip.set_text("Passt sich an: %s" % ("An" if set.adaptive else "Aus"))
	_foveation_chip.selected = set.foveation > 0
	_foveation_chip.set_text("Foveated: %s" % Settings.FOVEATION_NAMES[set.foveation])
	_resolution_chip.selected = set.resolution > 0
	_resolution_chip.set_text("Pixel: %s" % ("%d %%" % roundi(100.0 * set.resolution / Settings.DISPLAY) if set.resolution > 0 else "Standard"))
	_smoothing_chip.selected = set.smoothing > 2
	_smoothing_chip.set_text("Kantenglättung: %d×" % set.smoothing)
	_refresh_chip.selected = set.refresh > 72
	_refresh_chip.set_text("%d Hz" % set.refresh)
	_poses_chip.selected = set.poses
	_poses_chip.set_text("Posen: %s" % ("An" if set.poses else "Aus"))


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
	_button(p, "Zurück", Fx.MUTED, 42, LOW, func(): main.open_page("main"), "", "back")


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
	_lean_label.text = "Winkel %d°" % set.glove_lean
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


# ---------------------------------------------------------------- results

func _build_results() -> void:
	var p := _page("results")
	_results_panel = _board(p, Vector2(3.5, 1.5), VIOLET, 0, 1.3, 2.7)
	_button(p, "Nochmal", Fx.RIGHT, -17, 0.72, func(): main.repeat_session())
	_button(p, "Menü", Fx.LEFT, 17, 0.72, func(): main.open_page("main"), "", "back")


## t: totals of the session. best_before: record before this session.
func fill_results(kind: String, t: Dictionary, best_before: int) -> void:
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
	_text(_results_panel, kind, 64, Fx.TEXT, Vector3(0.38, 0.6, 0), 0.0018)

	var hits: int = t["perfect"] + t["good"] + t["ok"]
	var dodged: int = t["dodges"] + t.get("guards_ok", 0) + t.get("poses_ok", 0)
	var to_dodge: int = t["obstacles"] + t.get("guards", 0) + t.get("poses", 0)
	var tiles := [
		[points(t["score"]), "NEUER REKORD!" if t["score"] > best_before else "Punkte"],
		["%d %%" % roundi(100.0 * hits / maxf(1.0, t["punches"])), "%d von %d getroffen" % [hits, t["punches"]]],
		[str(t["max_combo"]), "beste Combo"],
		["%d km/h" % roundi(float(t.get("top_speed", 0.0)) * 3.6), "härtester Schlag"],
		["%d / %d" % [dodged, to_dodge], "ausgewichen"],
		["%d kcal" % int(t["kcal"]), "in %s (geschätzt)" % Game._fmt(t["seconds"])],
	]
	for i in tiles.size():
		var pos := Vector3(-0.52 + (i % 3) * 0.9, 0.32 - (i / 3) * 0.44, 0)
		var special: bool = tiles[i][1] == "NEUER REKORD!"
		_text(_results_panel, tiles[i][0], 92, Fx.WARN if special else Color.WHITE, pos, 0.0018)
		_text(_results_panel, tiles[i][1], 50, Fx.WARN if special else Fx.MUTED, pos + Vector3(0, -0.14, 0), 0.0018)
	_text(_results_panel, "%d %s in Folge  ·  Woche: %d / %d Min" % [store.streak(), "Tag" if store.streak() == 1 else "Tage",
		int(store.week_minutes()), store.weekly_goal_min], 50, Fx.TEXT, Vector3(0.38, -0.57, 0), 0.0018)


## 684300 → "684.300"
static func points(n: int) -> String:
	var s := str(n)
	var out := ""
	while s.length() > 3:
		out = "." + s.right(3) + out
		s = s.left(-3)
	return s + out
