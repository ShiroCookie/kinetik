class_name Settings
extends RefCounted
## The player's settings, kept in user://kinetik_settings.json.

const PATH := "user://kinetik_settings.json"
const LEVEL_NAMES := ["", "Leicht", "Normal", "Schwer", "Extrem"]
const LENGTHS := [[5, 10, 15], [10, 20, 30], [20, 30, 45]]
const MIN_WEIGHT := 40
const MAX_WEIGHT := 160
## Pixels per eye the displays of the Steam Frame have.
const DISPLAY := 2160
## To choose from: SteamVR's choice, then 80, 100, 120 and 140 % of the displays.
## 80 % is SteamVR's own default for the Steam Frame, its compositor scales the
## picture up. More than 100 % is supersampling, which smooths everything.
const RESOLUTIONS := [0, 1728, 2160, 2592, 3024]
const SMOOTHING := [2, 4]
const FOVEATION_NAMES := ["Aus", "Leicht", "Mittel", "Stark"]
## Looks against battery life, each sets all of these at once. On a PC, SteamVR
## knows the right resolution for the headset.
static var PRESETS := {
	"Schön": {"resolution": _full(), "smoothing": 4, "foveation": 0, "refresh": 90},
	"Ausgewogen": {"resolution": _full(), "smoothing": 2, "foveation": 0, "refresh": 72},
	"Sparsam": {"resolution": 1728, "smoothing": 2, "foveation": 2, "refresh": 72},
}

## Volumes from 0 (off) to 10.
var music := 8
var sfx := 8
## Base level for training: 1 easy, 2 normal, 3 hard. (4 is only reached by adapting.)
var level := 2
## Raise or lower the level while playing, depending on the hit rate.
var adaptive := true
## Body height in metres, 0 = never measured.
var height := 0.0
## Shoulder to fist in metres, 0 = never measured.
var arm := 0.0
## Body weight in kilograms, for the calories.
var weight := 75
## What a training contains. Without dodging only the arms work.
var dodging := true
var squats := true
var guards := true
## Hard punches at armoured targets and weaving under a rope, see Extras.
var power := true
var weave := true
## Length of the three trainings on the main page, see LENGTHS.
var lengths := 1
## Combination blocks in the trainings.
var combos := true
## Start with a warm-up, end with a cool-down.
var warmup := true
var cooldown := true
## Mix a bit more of the weakest punch into the maps, see Technique.
var focus := true
## Language of the texts and of the announcements ("" = none).
var language := "de"
var coach := "en"
var voice := 8
## Looks, see Skins.
var glove := "armor"
var orb := "core"
var obstacle := "gate"
## Surroundings, see Arena.WORLDS.
var world := "mix"
## Degrees the glove is turned on the controller.
var glove_lean := 15
## How the gloves sit on the controllers, measured: {"grip_L": [x, y, z, w], …}.
var fit := {}
## Mix pose walls into the dodging parts of a training.
## Off unless asked for: poses are hard. Saved under a new name, so the old
## default does not keep them on.
var poses := false
## Foveated rendering, 0 (off) to 3 (strong): fewer details away from the point
## you look at.
var foveation := 0
## Pixels per eye (width), 0 = what SteamVR suggests.
var resolution := 0
## Samples per pixel for the edges of models (MSAA). Measured on the
## Steam Frame: 5.5 to 5.9 ms with 4, 3 to 4 ms with 2.
var smoothing := 2
## Wanted refresh rate in Hz.
var refresh := 72 if OS.has_feature("arm64") else 90
## Drawing in tiles, see DriverTune: on, known to work, time of the normal mode
## while a test is running, and the times of the last test.
var tiles := false
var tiles_sure := false
var tiles_test := 0.0
var tiles_result: Array = []
## Eye height of the player when last measured, 0 = never. Not the same as height,
## which may be corrected by hand.
var eye := 0.0
## Others who play here: [{"eye", "height", "arm", "weight"}], see swap_body().
var bodies: Array = []
## Eyes this close belong to the same person: shoes and posture change a bit.
const SAME_EYE := 0.05
const MOST_BODIES := 6
var path := PATH


func load_file(p_path := PATH) -> void:
	path = p_path
	if not FileAccess.file_exists(path):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if d is Dictionary:
		music = clampi(int(d.get("music", music)), 0, 10)
		sfx = clampi(int(d.get("sfx", sfx)), 0, 10)
		level = clampi(int(d.get("level", level)), 1, 3)
		adaptive = bool(d.get("adaptive", adaptive))
		height = float(d.get("height", 0.0))
		# The old entry "arm" was measured too short, so everybody measures again.
		arm = float(d.get("arm_length", 0.0))
		weight = clampi(int(d.get("weight", weight)), MIN_WEIGHT, MAX_WEIGHT)
		dodging = bool(d.get("dodging", dodging))
		squats = bool(d.get("squats", squats))
		guards = bool(d.get("guards", guards))
		power = bool(d.get("power", power))
		weave = bool(d.get("weave", weave))
		lengths = clampi(int(d.get("lengths", lengths)), 0, LENGTHS.size() - 1)
		eye = float(d.get("eye", 0.0))
		var others: Variant = d.get("bodies", [])
		if others is Array:
			bodies = others.filter(func(b): return b is Dictionary and b.has_all(["eye", "height", "arm", "weight"]))
		combos = bool(d.get("combos", combos))
		warmup = bool(d.get("warmup", warmup))
		cooldown = bool(d.get("cooldown", cooldown))
		focus = bool(d.get("focus", focus))
		language = _choice(d, "language", language, Lang.NAMES)
		coach = _choice(d, "coach", coach, {"": 0, "en": 0, "de": 0})
		voice = clampi(int(d.get("voice", voice)), 0, 10)
		world = _choice(d, "world", world, Arena.WORLDS)
		glove = _choice(d, "glove", glove, Skins.GLOVES)
		orb = _choice(d, "orb", orb, Skins.ORBS)
		obstacle = _choice(d, "obstacle", obstacle, Skins.OBSTACLES)
		glove_lean = clampi(int(d.get("glove_lean", glove_lean)), -90, 90)
		var saved: Variant = d.get("fit", {})
		fit = saved if saved is Dictionary else {}
		poses = bool(d.get("poses_wanted", poses))
		foveation = clampi(int(d.get("foveation", foveation)), 0, 3)
		resolution = int(d.get("resolution", 0))
		if not resolution in RESOLUTIONS:
			resolution = 0
		# Older versions saved 4 as "smoothing" for everyone, chosen or not. That
		# entry no longer counts, so everybody starts with 2 once.
		smoothing = 4 if int(d.get("msaa", smoothing)) == 4 else 2
		tiles = bool(d.get("tiles", false))
		tiles_sure = bool(d.get("tiles_sure", false))
		tiles_test = float(d.get("tiles_test", 0.0))
		tiles_result = d.get("tiles_result", []) if d.get("tiles_result") is Array else []
		refresh = 90 if int(d.get("refresh", refresh)) > 72 else 72


static func _full() -> int:
	return DISPLAY if OS.has_feature("arm64") else 0


## The preset all values belong to, "" = own mix.
func preset() -> String:
	for id: String in PRESETS:
		if PRESETS[id].keys().all(func(key): return get(key) == PRESETS[id][key]):
			return id
	return ""


func use_preset(id: String) -> void:
	for key: String in PRESETS[id]:
		set(key, PRESETS[id][key])


## A saved choice, or the default if it no longer exists.
static func _choice(d: Dictionary, key: String, default: String, options: Dictionary) -> String:
	var id := str(d.get(key, default))
	return id if options.has(id) else default


## What to leave out of the beat maps, see MapGen.generate().
func without() -> Array[String]:
	var out: Array[String] = []
	for part: String in ["dodging", "squats", "guards", "poses", "power", "weave"]:
		if not get(part):
			out.append(part)
	return out


func apply_look() -> void:
	Skins.glove = glove
	Skins.orb = orb
	Skins.obstacle = obstacle
	Skins.warm_up()


## Somebody else plays: keeps the values of the last player and brings back those
## of the new one. Returns false if nobody knows them yet.
func swap_body(now: float) -> bool:
	var known := bodies.filter(func(b): return absf(b["eye"] - now) <= SAME_EYE)
	known.sort_custom(func(a, b): return absf(a["eye"] - now) < absf(b["eye"] - now))
	if not known.is_empty():
		bodies.erase(known[0])
	bodies.append({"eye": eye, "height": height, "arm": arm, "weight": weight})
	while bodies.size() > MOST_BODIES:
		bodies.pop_front()
	eye = now
	arm = 0.0
	if known.is_empty():
		return false
	height = float(known[0]["height"])
	arm = float(known[0]["arm"])
	weight = int(known[0]["weight"])
	return true


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"music": music, "sfx": sfx, "level": level, "adaptive": adaptive, "height": height, "arm_length": arm,
			"weight": weight, "dodging": dodging, "squats": squats, "guards": guards, "power": power, "weave": weave, "lengths": lengths,
			"eye": eye, "bodies": bodies, "combos": combos, "warmup": warmup, "cooldown": cooldown, "focus": focus, "world": world, "language": language, "coach": coach, "voice": voice,
			"glove": glove, "orb": orb, "obstacle": obstacle, "glove_lean": glove_lean, "fit": fit, "poses_wanted": poses, "foveation": foveation,
			"resolution": resolution, "msaa": smoothing, "refresh": refresh,
			"tiles": tiles, "tiles_sure": tiles_sure, "tiles_test": tiles_test, "tiles_result": tiles_result}, " "))


## Creates the audio buses once: Music and Sfx, both through a limiter so loud
## moments never distort.
static func setup_buses() -> void:
	if AudioServer.get_bus_index("Sfx") >= 0:
		return
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for bus_name: String in ["Music", "Sfx", "Voice"]:
		var i := AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, bus_name)
		AudioServer.set_bus_send(i, "Master")
	# Hits come from the side of the fist, but only slightly.
	for side: Array in [["SfxL", -0.35], ["SfxR", 0.35]]:
		var i := AudioServer.bus_count
		AudioServer.add_bus(i)
		AudioServer.set_bus_name(i, side[0])
		AudioServer.set_bus_send(i, "Sfx")
		var pan := AudioEffectPanner.new()
		pan.pan = side[1]
		AudioServer.add_bus_effect(i, pan)


func apply_audio() -> void:
	for entry: Array in [["Music", music, -4.0], ["Sfx", sfx, 0.0], ["Voice", voice, 0.0]]:
		var i := AudioServer.get_bus_index(entry[0])
		AudioServer.set_bus_mute(i, entry[1] == 0)
		# 3 dB per step; 8 is the default loudness.
		AudioServer.set_bus_volume_db(i, (int(entry[1]) - 8) * 3.0 + float(entry[2]))


## SteamVR on the Steam Frame does not let games change the refresh rate. It
## reads the wish from vrpreferences.json next to the game when it starts.
## Other entries in the file stay as they are. Returns false if it can't be written.
static func write_steamvr_wish(folder: String, hz: int) -> bool:
	var file := folder.path_join("vrpreferences.json")
	var all := {}
	if FileAccess.file_exists(file):
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(file))
		if old is Dictionary:
			all = old
	elif hz == 72:
		return true  # SteamVR's default, nothing to wish for
	if not all.get("steam_frame") is Dictionary:
		all["steam_frame"] = {}
	if int(all["steam_frame"].get("preferMinRefreshRate", 0)) == hz:
		return true
	all["steam_frame"]["preferMinRefreshRate"] = hz
	var f := FileAccess.open(file, FileAccess.WRITE)
	if f == null:
		return false
	# Godot reads all numbers as 2160.0, SteamVR expects whole ones.
	f.store_string(RegEx.create_from_string("(\\d)\\.0\\b").sub(JSON.stringify(all, "  "), "$1", true))
	return true
