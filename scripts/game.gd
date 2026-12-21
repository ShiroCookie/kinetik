class_name Game
extends Node3D
## Plays one track: spawns targets and obstacles from the beat map,
## checks hits and dodges, keeps score and shows the HUD.

signal finished(stats: Dictionary)

## Seconds a target is visible before it must be hit.
const APPROACH := 1.8
const SPAWN_Z := -16.0
## Where targets are when they should be hit (in front of the player).
const HIT_Z := -0.55
const LEAD_IN := 3.0

var main: Node  # main.gd
var map: Dictionary = {}
var events: Array = []
var next_idx := 0
var song_time := -LEAD_IN
var length := 0.0
var targets: Array[Target] = []
var obstacles: Array[Obstacle] = []
var music: AudioStreamPlayer
var hit_sfx: AudioStreamPlayer
var bump_sfx: AudioStreamPlayer
var hud: Hud
var next_label: Label3D
var big: Label3D
var done := false
var block_info := ""
var paused := false
## Plays chord tones of the current bar on hits, so hits fit the music.
var pluck_sfx: AudioStreamPlayer
var thud_sfx: AudioStreamPlayer
var _pluck_step := 0

var stats := {
	"title": "",
	"score": 0,
	"combo": 0,
	"max_combo": 0,
	"perfect": 0,
	"good": 0,
	"ok": 0,
	"missed": 0,
	"punches": 0,
	"squats": 0,
	"dodges": 0,
	"bumps": 0,
	"obstacles": 0,
	"kcal": 0.0,
	"seconds": 0.0,
}


## track: an entry of music/tracks.json. info: a line shown before the start,
## e.g. "Block 2 / 6". lead_in: seconds of countdown before the music.
func start(p_main: Node, track: Dictionary, mode: String, intensity: int, info := "", lead_in := LEAD_IN) -> void:
	main = p_main
	map = track
	block_info = info
	song_time = -lead_in
	events = MapGen.generate(track, mode, intensity, randi() if not main.autotest else 42)
	length = float(track["length"])
	stats["title"] = "%s · %s" % [track["title"], MapGen.MODE_NAMES[mode]]
	for e in events:
		if e["type"] == "punch":
			stats["punches"] += 1
		else:
			stats["obstacles"] += 1

	music = AudioStreamPlayer.new()
	music.stream = load(map["audio"])
	music.bus = &"Music"
	add_child(music)
	pluck_sfx = _sfx("res://sfx/hit_pluck.wav", -9.0)
	thud_sfx = _sfx("res://sfx/hit_thud.wav", -7.0)
	bump_sfx = _sfx("res://sfx/bump.wav", -2.0)

	var h: float = main.player_height
	hud = Hud.new()
	add_child(hud)
	hud.setup(stats["title"], h)
	next_label = Fx.label("", 60, Fx.TEXT, 0.0024)
	next_label.position = Vector3(0, h * 1.25, -3.0)
	add_child(next_label)
	big = Fx.label("", 160, Fx.TEXT, 0.003)
	big.position = Vector3(0, h * 0.95, -3.0)
	add_child(big)


func _sfx(path: String, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = load(path)
	p.volume_db = db
	p.max_polyphony = 6
	add_child(p)
	return p


## Ends this block now (skip or quit); what was played still counts.
func abort() -> void:
	if done:
		return
	done = true
	music.stop()
	finished.emit(stats)


## Freezes the block (music, targets, clock) until resumed.
func set_paused(p: bool) -> void:
	paused = p
	music.stream_paused = p
	for n in targets:
		n.process_mode = Node.PROCESS_MODE_DISABLED if p else Node.PROCESS_MODE_INHERIT


func _process(delta: float) -> void:
	if done or paused:
		return
	_advance_clock(delta)
	_beat_pulse()
	if main.autotest and not main.idle_test:
		_autoplay()
	_spawn()
	_update_targets()
	_update_obstacles()
	_update_kcal(delta)
	_update_hud()
	if next_idx >= events.size() and targets.is_empty() and obstacles.is_empty() and song_time > length:
		done = true
		music.stop()
		finished.emit(stats)


func _advance_clock(delta: float) -> void:
	song_time += delta
	if song_time >= 0.0 and not music.playing and song_time < length:
		music.play(song_time)
	# Follow the audio clock so targets stay in sync with the music.
	if music.playing and not main.autotest:
		var audio_t := music.get_playback_position() + AudioServer.get_time_since_last_mix() - AudioServer.get_output_latency()
		if absf(audio_t - song_time) > 0.03:
			song_time = lerpf(song_time, audio_t, 0.5)


## Lets the arena flash on every beat.
func _beat_pulse() -> void:
	var beat := 60.0 / float(map["bpm"])
	var p := 0.0
	if song_time >= 0.0 and song_time < length:
		p = exp(-fposmod(song_time, beat) * 9.0)
	main.arena.set_beat(p, song_time / beat, beat * (HIT_Z - SPAWN_Z) / APPROACH)


func _play_hit_sound(rating: String) -> void:
	var beat := 60.0 / float(map["bpm"])
	var bar := int(floorf(maxf(song_time, 0.0) / (beat * 4.0)))
	var chords: Array = map.get("chords", [])
	if rating != "ok" and not chords.is_empty():
		var chord: Array = chords[bar % chords.size()][1]
		var note: int = int(chord[_pluck_step % chord.size()]) + 12
		_pluck_step += 1
		# The pluck sample is a C5 (MIDI 72).
		pluck_sfx.pitch_scale = pow(2.0, (note - 72) / 12.0)
		pluck_sfx.volume_db = -8.0 if rating == "perfect" else -12.0
		pluck_sfx.play()
	thud_sfx.play()


func _spawn() -> void:
	while next_idx < events.size():
		var e: Dictionary = events[next_idx]
		var t := float(e["t"])
		if t - APPROACH > song_time:
			break
		next_idx += 1
		var h: float = main.player_height
		if e["type"] == "punch":
			var target := Target.new()
			target.setup(e["hand"], e["kind"], t)
			var x := -0.22 if e["hand"] == "L" else 0.22
			if e["kind"] == "hook":
				x *= 1.5
			x += float(e.get("x", 0.0))
			target.set_meta("base", Vector3(x, h * 0.8 + float(e.get("y", 0.0)), 0))
			add_child(target)
			targets.append(target)
		else:
			var o := Obstacle.new()
			o.setup(e["type"], e.get("side", "L"), t, h * 0.8)
			add_child(o)
			obstacles.append(o)


func _z_at(hit_time: float, hit_z: float) -> float:
	var speed := (hit_z - SPAWN_Z) / APPROACH
	return hit_z - (hit_time - song_time) * speed


func _update_targets() -> void:
	for target in targets.duplicate():
		var base: Vector3 = target.get_meta("base")
		target.position = Vector3(base.x, base.y, _z_at(song_time + target.flight_time(target.hit_time - song_time), HIT_Z)) \
				+ target.approach_offset(target.hit_time - song_time)
		if target.resolved:
			continue
		var hit := false
		for hand in main.hands.values():
			if _try_hit(target, hand):
				hit = true
				break
		if hit:
			targets.erase(target)
		elif song_time - target.hit_time > 0.3:
			_miss(target)


func _try_hit(target: Target, hand: Hand) -> bool:
	if hand.global_position.distance_to(target.global_position) > target.reach():
		return false
	var spd := hand.speed()
	if spd < 1.0 and not main.desktop:
		return false
	var right_hand: bool = hand.side == target.hand
	var dir_ok: bool = main.desktop or hand.velocity.normalized().dot(target.wanted_direction()) > 0.45
	var rating := "ok"
	if right_hand and dir_ok:
		rating = "perfect" if (spd > 2.2 or main.desktop) else "good"
	var points := {"perfect": 300, "good": 200, "ok": 100}[rating] as int
	stats["combo"] += 1
	stats["max_combo"] = maxi(stats["max_combo"], stats["combo"])
	stats[rating] += 1
	stats["score"] += points * _multiplier()
	var texts := {"perfect": "PERFEKT", "good": "GUT", "ok": "OK"}
	var colors := {"perfect": target.color, "good": Fx.GOOD, "ok": Fx.MUTED}
	Fx.popup(self, target.global_position, texts[rating], colors[rating])
	Fx.shatter(self, target.global_position, target.color, hand.velocity, clampf(spd / 5.0, 0.2, 1.0))
	hand.rumble(0.9 if rating == "perfect" else 0.5, 0.07)
	_play_hit_sound(rating)
	target.vanish(true)
	return true


func _miss(target: Target) -> void:
	stats["missed"] += 1
	stats["combo"] = 0
	targets.erase(target)
	target.vanish()


func _update_obstacles() -> void:
	var head: Vector3 = main.head.global_position
	for o in obstacles.duplicate():
		o.position.z = _z_at(o.hit_time, head.z)
		if not o.resolved and song_time >= o.hit_time:
			o.resolved = true
			if o.collides(head):
				stats["bumps"] += 1
				stats["combo"] = 0
				bump_sfx.play()
				for hand in main.hands.values():
					hand.rumble(1.0, 0.25)
				Fx.popup(self, head + Vector3(0, 0.1, -0.8), "AUTSCH", Fx.BAD)
			else:
				stats["dodges"] += 1
				if o.type != "wall":
					stats["squats"] += 1
				stats["score"] += 150 * _multiplier()
				Fx.popup(self, head + Vector3(0, 0.25, -1.0), "AUSGEWICHEN", Fx.GOOD)
		if o.position.z > head.z + 2.5:
			obstacles.erase(o)
			o.queue_free()


func _multiplier() -> int:
	return mini(4, 1 + int(stats["combo"]) / 8)


## Very rough estimate: base metabolic effort plus a share from hand speed.
func _update_kcal(delta: float) -> void:
	if song_time < 0.0:
		return
	stats["seconds"] += delta
	var hand_speed := 0.0
	for hand in main.hands.values():
		hand_speed += minf(hand.speed(), 6.0)
	var kcal_per_min := 4.0 + hand_speed * 0.9
	stats["kcal"] += kcal_per_min * delta / 60.0


func _update_hud() -> void:
	var t := maxf(song_time, 0.0)
	hud.refresh(stats["score"], _multiplier(), stats["combo"], _fmt(maxf(length - t, 0.0)), t / length,
			"%d kcal  ·  %d FPS" % [int(stats["kcal"]), Engine.get_frames_per_second()])
	for hand in main.hands.values():
		hand.set_charge((_multiplier() - 1) / 3.0)
	next_label.visible = song_time < 0.0
	if song_time < 0.0:
		big.text = str(ceili(-song_time))
		if block_info != "":
			next_label.text = "%s\nAls Nächstes: %s" % [block_info, stats["title"]]
	elif song_time < 0.8:
		big.text = "LOS!"
	else:
		big.text = ""


static func _fmt(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


## Autotest: moves the hands onto the targets and ducks under bars by itself.
func _autoplay() -> void:
	var head: Node3D = main.head
	var h: float = main.player_height
	var want_head := Vector3(0, h * 0.93, 0)
	for o in obstacles:
		if absf(o.hit_time - song_time) < 0.35:
			want_head = o.safe_head(want_head)
	head.position = want_head
	for hand in main.hands.values():
		hand.forced_velocity = Vector3.ZERO
		var rest := Vector3(-0.2 if hand.side == "L" else 0.2, h * 0.75, -0.25)
		hand.position = rest
		for target in targets:
			if target.hand == hand.side and absf(target.hit_time - song_time) < 0.03:
				hand.global_position = target.global_position
				hand.forced_velocity = target.wanted_direction() * 3.5
				break
