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
var guards: Array[Guard] = []
var music: AudioStreamPlayer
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
var guard_sfx: AudioStreamPlayer
var level_sfx: AudioStreamPlayer
var tick_sfx: AudioStreamPlayer
var go_sfx: AudioStreamPlayer

## Seconds a target needs to arrive (shorter in the "Blitz" challenge).
var approach := APPROACH
## Current intensity; changes while playing if `adaptive` is on.
var level := 2
var adaptive := false
var _maps := {}
var _base_level := 2
var _next_check := 0.0
var _seen := 0
var _hit := 0
var _count := 99
var _boost := 0.0
var _stream: AudioStreamSynchronized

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
	"guards": 0,
	"guards_ok": 0,
	"top_speed": 0.0,
	"kcal": 0.0,
	"seconds": 0.0,
}


## track: an entry of music/tracks.json. info: a line shown before the start,
## e.g. "Block 2 / 6". lead_in: seconds of countdown before the music.
## options: "adaptive" (bool), "modifier" (see MapGen.MODIFIERS), "seed".
func start(p_main: Node, track: Dictionary, mode: String, intensity: int, info := "", lead_in := LEAD_IN, options := {}) -> void:
	main = p_main
	map = track
	block_info = info
	song_time = -lead_in
	var modifier: String = options.get("modifier", "")
	if modifier == "blitz":
		approach = 1.25
	adaptive = options.get("adaptive", false) and mode not in ["warmup", "cooldown"]
	level = intensity
	_base_level = intensity
	var seed: int = options.get("seed", 42 if main.autotest else randi())
	for i in range(maxi(1, level - 1), mini(4, level + 1) + 1) if adaptive else [level]:
		_maps[i] = MapGen.generate(track, mode, i, seed, modifier)
	events = _maps[level]
	length = float(track["length"])
	stats["title"] = "%s · %s" % [track["title"], MapGen.MODE_NAMES[mode]]

	music = AudioStreamPlayer.new()
	_stream = make_stream(track)
	music.stream = _stream
	music.bus = &"Music"
	add_child(music)
	pluck_sfx = _sfx("res://sfx/hit_pluck.wav", -9.0)
	thud_sfx = _sfx("res://sfx/hit_thud.wav", -7.0)
	bump_sfx = _sfx("res://sfx/bump.wav", -2.0)
	guard_sfx = _sfx("res://sfx/guard.wav", -4.0)
	level_sfx = _sfx("res://sfx/level_up.wav", -7.0)
	tick_sfx = _sfx("res://sfx/tick.wav", -8.0)
	go_sfx = _sfx("res://sfx/go.wav", -6.0)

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
	p.bus = &"Sfx"
	add_child(p)
	return p


## The song plus its boost layer (melody and extra percussion), in sync.
static func make_stream(track: Dictionary, boost_db := -60.0) -> AudioStreamSynchronized:
	var st := AudioStreamSynchronized.new()
	st.stream_count = 2
	st.set_sync_stream(0, load(track["audio"]))
	st.set_sync_stream(1, load(track["boost"]))
	st.set_sync_stream_volume(1, boost_db)
	return st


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
	_update_guards()
	_adapt()
	_update_boost(delta)
	_update_kcal(delta)
	_update_hud()
	if next_idx >= events.size() and targets.is_empty() and obstacles.is_empty() and guards.is_empty() and song_time > length:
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
	main.arena.set_beat(p, song_time / beat, beat * (HIT_Z - SPAWN_Z) / approach)


## The melody and extra percussion grow with the multiplier.
func _update_boost(delta: float) -> void:
	var want: float = [0.0, 0.45, 0.75, 1.0][_multiplier() - 1]
	_boost = move_toward(_boost, want, delta * (0.8 if want > _boost else 2.5))
	_stream.set_sync_stream_volume(1, linear_to_db(maxf(_boost, 0.001)))


## Every 4 bars: raises or lowers the intensity to match the hit rate.
func _adapt() -> void:
	if not adaptive or song_time < _next_check:
		return
	var bar := 240.0 / float(map["bpm"])
	_next_check = (floorf(maxf(song_time, 0.0) / bar) + 4.0) * bar
	if _seen < 6:
		return
	var rate := float(_hit) / _seen
	_seen = 0
	_hit = 0
	if rate >= 0.95:
		_set_level(level + 1)
	elif rate < 0.65:
		_set_level(level - 1)


func _set_level(to: int) -> void:
	if not _maps.has(to):
		return
	# Everything up to the next bar line that is not in the air yet stays as
	# it is, from there on the other map takes over.
	var bar := 240.0 / float(map["bpm"])
	var switch_at := ceilf((song_time + approach) / bar + 0.01) * bar - 0.001
	var kept := events.filter(func(e): return e["t"] < switch_at)
	events = kept + (_maps[to] as Array).filter(func(e): return e["t"] >= switch_at)
	var up := to > level
	level = to
	_announce("STUFE HOCH" if up else "ETWAS RUHIGER", Fx.WARN if up else Fx.LEFT)
	if up:
		level_sfx.play()
	print("LEVEL ", level)


func _announce(text: String, color: Color) -> void:
	Fx.popup(self, Vector3(0, main.player_height * 1.02, -1.4), text, color, 150)


func _chord() -> Array:
	var chords: Array = map.get("chords", [])
	var bar := int(maxf(song_time, 0.0) * float(map["bpm"]) / 240.0)
	return [45, [57, 60, 64]] if chords.is_empty() else chords[bar % chords.size()]


## Three quick notes up the current chord.
func _arpeggio() -> void:
	var notes: Array = _chord()[1]
	for i in notes.size():
		get_tree().create_timer(0.05 + i * 0.07).timeout.connect(func():
			if is_instance_valid(pluck_sfx):
				pluck_sfx.pitch_scale = pow(2.0, (int(notes[i]) + 24 - 72) / 12.0)
				pluck_sfx.play())


func _play_hit_sound(rating: String) -> void:
	if rating != "ok":
		var chord: Array = _chord()[1]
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
		if t - approach > song_time:
			break
		next_idx += 1
		var h: float = main.player_height
		if e["type"] == "guard":
			stats["guards"] += 1
			var g := Guard.new()
			g.setup(t, h * 0.93)
			g.position.z = SPAWN_Z
			add_child(g)
			guards.append(g)
		elif e["type"] == "punch":
			stats["punches"] += 1
			var target := Target.new()
			target.setup(e["hand"], e["kind"], t)
			var x := -0.22 if e["hand"] == "L" else 0.22
			if e["kind"] == "hook":
				x *= 1.5
			x += float(e.get("x", 0.0))
			target.set_meta("base", Vector3(x, h * 0.8 + float(e.get("y", 0.0)), 0))
			add_child(target)
			_link_double(target)
			targets.append(target)
		else:
			stats["obstacles"] += 1
			var o := Obstacle.new()
			o.setup(e["type"], e.get("side", "L"), t, h * 0.8)
			add_child(o)
			obstacles.append(o)


## Connects two straight targets that must be hit at the same time.
func _link_double(target: Target) -> void:
	if targets.is_empty() or target.is_directional():
		return
	var other: Target = targets[-1]
	if other.hand != target.hand and not other.is_directional() and absf(other.hit_time - target.hit_time) < 0.01:
		target.link_to((other.get_meta("base") as Vector3) - (target.get_meta("base") as Vector3))


func _z_at(hit_time: float, hit_z: float) -> float:
	var speed := (hit_z - SPAWN_Z) / approach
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
	_add_combo()
	_seen += 1
	_hit += 1
	stats[rating] += 1
	stats["score"] += points * _multiplier()
	var texts := {"perfect": "PERFEKT", "good": "GUT", "ok": "OK"}
	var colors := {"perfect": target.color, "good": Fx.GOOD, "ok": Fx.MUTED}
	var text: String = texts[rating]
	# A new hardest punch of this block gets its speed shown.
	if spd > float(stats["top_speed"]):
		if stats["max_combo"] > 8 and spd > 3.0:
			text += "\n%d km/h" % roundi(spd * 3.6)
		stats["top_speed"] = spd
	Fx.popup(self, target.global_position, text, colors[rating])
	Fx.shatter(self, target.global_position, target.color, hand.velocity, clampf(spd / 5.0, 0.2, 1.0))
	hand.rumble(0.9 if rating == "perfect" else 0.5, 0.07)
	_play_hit_sound(rating)
	target.vanish(true)
	return true


func _miss(target: Target) -> void:
	stats["missed"] += 1
	_seen += 1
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


func _update_guards() -> void:
	var head: Vector3 = main.head.global_position
	for g in guards.duplicate():
		g.position.z = _z_at(g.hit_time, head.z - 0.4)
		if g.resolved:
			continue
		var dt: float = song_time - g.hit_time
		if absf(dt) <= Guard.WINDOW and Guard.is_guarding(head, main.hands.values()):
			g.resolved = true
			stats["guards_ok"] += 1
			_add_combo()
			stats["score"] += 250 * _multiplier()
			Fx.popup(self, head + Vector3(0, 0.05, -0.8), "GEBLOCKT", Fx.GOOD)
			for hand: Hand in main.hands.values():
				Fx.shatter(self, hand.global_position + Vector3(0, 0, -0.25), Fx.GOOD, Vector3(0, 0.3, -1), 0.4)
				hand.rumble(0.8, 0.12)
			# The sample is an A3 (MIDI 57) chord; follow the current root.
			var root := int(_chord()[0]) + 12
			guard_sfx.pitch_scale = pow(2.0, (root - 57) / 12.0)
			guard_sfx.play()
		elif dt > Guard.WINDOW:
			g.resolved = true
			stats["combo"] = 0
			bump_sfx.play()
			for hand: Hand in main.hands.values():
				hand.rumble(1.0, 0.2)
			Fx.popup(self, head + Vector3(0, 0.05, -0.8), "FÄUSTE HOCH!", Fx.BAD)
		if g.resolved:
			guards.erase(g)
			g.queue_free()


## One more in a row: bigger multiplier, milestones.
func _add_combo() -> void:
	var before := _multiplier()
	stats["combo"] += 1
	var combo: int = stats["combo"]
	stats["max_combo"] = maxi(stats["max_combo"], combo)
	if _multiplier() > before:
		_announce("×%d" % _multiplier(), [Fx.MUTED, Fx.LEFT, Fx.GOOD, Fx.WARN][_multiplier() - 1])
		_arpeggio()
	elif combo in [50, 100] or combo % 200 == 0:
		_announce("%der COMBO!" % combo, Fx.WARN)
		main.arena.cheer()
		level_sfx.play()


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
			"%s  ·  %d kcal  ·  %d FPS" % [Settings.LEVEL_NAMES[level], int(stats["kcal"]), Engine.get_frames_per_second()])
	for hand in main.hands.values():
		hand.set_charge((_multiplier() - 1) / 3.0)
	next_label.visible = song_time < 0.0
	if song_time < 0.0:
		var n := ceili(-song_time)
		big.text = str(n)
		if n != _count and n <= 3:
			tick_sfx.play()
		_count = n
		if block_info != "":
			next_label.text = "%s\nAls Nächstes: %s" % [block_info, stats["title"]]
	elif song_time < 0.8:
		big.text = "LOS!"
		if _count != 0:
			_count = 0
			go_sfx.play()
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
		for g in guards:
			if absf(g.hit_time - song_time) < 0.1:
				hand.global_position = Guard.fist_position(head.global_position, hand.side)
		for target in targets:
			if target.hand == hand.side and absf(target.hit_time - song_time) < 0.03:
				hand.global_position = target.global_position
				hand.forced_velocity = target.wanted_direction() * 3.5
				break
