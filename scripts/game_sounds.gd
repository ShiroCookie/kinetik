class_name GameSounds
extends Node
## Sound effects during a song.
##
## Every sound is its own voice with its own pitch and volume. (With a plain
## AudioStreamPlayer a new pitch also bends the notes that are still ringing.)
##
## A hit is a dry punch without a clear note, heard at once, plus a quiet tone
## from the chord for clean hits. The tone waits for the beat: punches are often
## a little early, and notes off the beat sound wrong even if they are in tune.

const LATE := 0.07
## Chord tone per eighth note of the bar.
const PATTERN := [0, 2, 1, 2, 0, 2, 1, 2]
const PATH := "res://sfx/%s.wav"

var _voices := {}
var _samples := {}
var _chords: Array = [[45, [57, 60, 64]]]
var _beat := 0.5
var _latency := 0.0
var _last_punch := 0
## Notes waiting for their moment: [song time, midi note, volume in dB, bus].
var _waiting: Array = []


func setup(track: Dictionary, latency: float) -> void:
	_chords = track.get("chords", _chords)
	_beat = 60.0 / float(track["bpm"])
	_latency = latency
	for id: String in ["punch_1", "punch_2", "punch_3", "punch_4", "punch_soft", "tone", "guard", "bump", "tick", "go",
			"finale_rise", "finale_hit_1", "finale_hit_2", "finale_boom", "finale_chord",
			"power_burst", "power_crack", "swish"]:
		_samples[id] = load(PATH % id)
	for bus: StringName in [&"Sfx", &"SfxL", &"SfxR"]:
		var p := AudioStreamPlayer.new()
		var stream := AudioStreamPolyphonic.new()
		stream.polyphony = 24
		p.stream = stream
		p.bus = bus
		add_child(p)
		p.play()
		_voices[bus] = p.get_stream_playback()


## Call every frame: plays the waiting notes on time.
func update(song_time: float) -> void:
	for n in _waiting.duplicate():
		if song_time >= float(n[0]) - _latency:
			_waiting.erase(n)
			_play("tone", n[2], pow(2.0, (int(n[1]) - 72) / 12.0), n[3])


func hit(rating: String, side: String, speed: float, song_time: float, hit_time: float) -> void:
	var bus: StringName = &"SfxL" if side == "L" else &"SfxR"
	# Harder punches are louder, within limits.
	var force := clampf((speed - 1.5) / 5.0, 0.0, 1.0)
	if rating == "ok":
		_play("punch_soft", -6.0, randf_range(0.95, 1.05), bus)
		return
	# Never the same version twice in a row.
	_last_punch = (_last_punch + randi_range(1, 3)) % 4
	_play("punch_%d" % (_last_punch + 1), lerpf(-7.0, -2.0, force), randf_range(0.96, 1.05), bus)
	if song_time - hit_time > LATE:
		return
	var eighth := roundi(fposmod(hit_time, _beat * 4.0) / (_beat / 2.0)) % 8
	var note := int(_chord_at(hit_time)[1][PATTERN[eighth]]) + 12
	_waiting.append([hit_time, note, -15.0 if rating == "perfect" else -19.0, bus])


## One quiet note of the current chord on the next sixteenth.
func note(song_time: float, step: int, db: float, side: String) -> void:
	var length := _beat / 4.0
	var t := ceilf(song_time / length) * length
	_waiting.append([t, int(_chord_at(t)[1][step % 3]) + 12, db, &"SfxL" if side == "L" else &"SfxR"])


## Notes running up the current chord on the next sixteenths.
func arpeggio(song_time: float, count: int) -> void:
	var step := _beat / 4.0
	var start := (floorf(song_time / step) + 1.0) * step
	for i in count:
		var t := start + i * step
		_waiting.append([t, int(_chord_at(t)[1][i % 3]) + 12 + 12 * (i / 3), -11.0, &"Sfx"])


## The sample is an A3 (MIDI 57) chord; it follows the current root.
func guard(song_time: float) -> void:
	_play("guard", -5.0, pow(2.0, (int(_chord_at(song_time)[0]) + 12 - 57) / 12.0))


func bump() -> void:
	_play("bump", -4.0)


## The samples are in A; they move to the key of the song.
func countdown(go: bool) -> void:
	var shift := posmod(int(_chords[0][0]) - 9, 12)
	if shift > 6:
		shift -= 12
	_play("go" if go else "tick", -8.0, pow(2.0, shift / 12.0))


## A hard punch at an armoured target: it bursts or only cracks.
func power(burst: bool, side: String) -> void:
	_play("power_burst" if burst else "power_crack", -1.0 if burst else -5.0, randf_range(0.97, 1.03), &"SfxL" if side == "L" else &"SfxR")


## The head slips under the rope.
func swish() -> void:
	_play("swish", -7.0, randf_range(0.94, 1.06))


## The big orb comes. It lands after so many seconds.
func finale_rise(seconds: float) -> void:
	_play("finale_rise", 2.0, 2.0 / seconds)


func finale_land() -> void:
	_play("finale_boom", -13.0, 1.5)


## progress: 0..1. The crack gets brighter, and a tone on the next sixteenth
## climbs up the chord.
func finale_hit(progress: float, side: String, speed: float, song_time: float) -> void:
	var bus: StringName = &"SfxL" if side == "L" else &"SfxR"
	_last_punch = (_last_punch + 1) % 4
	_play("finale_hit_%d" % (_last_punch % 2 + 1), lerpf(-5.0, 0.0, clampf((speed - 1.5) / 5.0, 0.0, 1.0)), lerpf(0.92, 1.2, progress), bus)
	var step := _beat / 4.0
	var t := (floorf(song_time / step) + 1.0) * step
	var i := int(progress * 8.0)
	_waiting.append([t, int(_chord_at(t)[1][i % 3]) + 12 * (i / 3), -12.0, bus])


## The bass hit of the burst, with a chord on the current root on top.
func finale_burst(song_time: float) -> void:
	var shift := posmod(int(_chord_at(song_time)[0]) - 45, 12)
	if shift > 6:
		shift -= 12
	_play("finale_boom", 0.0)
	_play("finale_chord", -5.0, pow(2.0, shift / 12.0))


## Sounds that are still ringing wait as well.
func set_paused(p: bool) -> void:
	for player: AudioStreamPlayer in get_children():
		player.stream_paused = p


## The small tolerance keeps a hit on the first beat in its own bar.
func _chord_at(t: float) -> Array:
	return _chords[int((maxf(t, 0.0) + 0.01) / (_beat * 4.0)) % _chords.size()]


func _play(id: String, db: float, pitch := 1.0, bus: StringName = &"Sfx") -> void:
	(_voices[bus] as AudioStreamPlaybackPolyphonic).play_stream(_samples[id], 0.0, db, pitch)
