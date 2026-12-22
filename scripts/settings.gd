class_name Settings
extends RefCounted
## The player's settings, kept in user://kinetik_settings.json.

const PATH := "user://kinetik_settings.json"
const LEVEL_NAMES := ["", "Leicht", "Normal", "Schwer", "Extrem"]
const FOVEATION_NAMES := ["Aus", "Leicht", "Mittel", "Stark"]

## Volumes from 0 (off) to 10.
var music := 8
var sfx := 8
## Base level for training: 1 easy, 2 normal, 3 hard. (4 is only reached by adapting.)
var level := 2
## Raise or lower the level while playing, depending on the hit rate.
var adaptive := true
## Body height in metres, 0 = never measured.
var height := 0.0
## Looks, see Skins.
var glove := "armor"
var orb := "core"
var obstacle := "gate"
## Degrees the glove is turned on the controller.
var glove_lean := 15
## Mix pose walls into the dodging parts of a training.
var poses := true
## Foveated rendering, 0 (off) to 3 (strong): fewer details away from the point
## you look at.
var foveation := 0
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
		glove = _choice(d, "glove", glove, Skins.GLOVES)
		orb = _choice(d, "orb", orb, Skins.ORBS)
		obstacle = _choice(d, "obstacle", obstacle, Skins.OBSTACLES)
		glove_lean = clampi(int(d.get("glove_lean", glove_lean)), -90, 90)
		poses = bool(d.get("poses", poses))
		foveation = clampi(int(d.get("foveation", foveation)), 0, 3)


## A saved choice, or the default if it no longer exists.
static func _choice(d: Dictionary, key: String, default: String, options: Dictionary) -> String:
	var id := str(d.get(key, default))
	return id if options.has(id) else default


func apply_look() -> void:
	Skins.glove = glove
	Skins.orb = orb
	Skins.obstacle = obstacle


func save() -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"music": music, "sfx": sfx, "level": level, "adaptive": adaptive, "height": height,
			"glove": glove, "orb": orb, "obstacle": obstacle, "glove_lean": glove_lean, "poses": poses, "foveation": foveation}, " "))


## Creates the audio buses once: Music and Sfx, both through a limiter so loud
## moments never distort.
static func setup_buses() -> void:
	if AudioServer.get_bus_index("Sfx") >= 0:
		return
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	for bus_name: String in ["Music", "Sfx"]:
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
	for entry: Array in [["Music", music, -4.0], ["Sfx", sfx, 0.0]]:
		var i := AudioServer.get_bus_index(entry[0])
		AudioServer.set_bus_mute(i, entry[1] == 0)
		# 3 dB per step; 8 is the default loudness.
		AudioServer.set_bus_volume_db(i, (int(entry[1]) - 8) * 3.0 + float(entry[2]))
