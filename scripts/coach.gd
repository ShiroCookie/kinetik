class_name Coach
extends AudioStreamPlayer
## The voice that announces blocks, combos and milestones. The files come from
## tools/make_voice.py.

const PATH := "res://voice/%s/%s.ogg"
const LANGUAGES := ["en", "de"]
const LINES := ["warmup", "rhythmus", "ausweichen", "mix", "posen", "kombi", "cooldown", "half", "sec30", "level_up",
	"level_down", "guard", "pose", "streak_50", "streak_100", "done", "record"]

## "" = silent.
var language := "en"
var _waiting: Array[String] = []


func _ready() -> void:
	bus = &"Voice"
	finished.connect(_next)


## Says it after what is being said now.
func say(id: String) -> void:
	if language == "":
		return
	if _waiting.size() < 2:
		_waiting.append(id)
	if not playing:
		_next()


## Says it now, because later would be too late.
func call_out(id: String) -> void:
	hush()
	say(id)


func hush() -> void:
	_waiting.clear()
	stop()


func _next() -> void:
	if not _waiting.is_empty():
		stream = load(PATH % [language, _waiting.pop_front()])
		play()
