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
var hud: Label3D
var big: Label3D
var done := false
var block_info := ""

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
	add_child(music)
	hit_sfx = _sfx("res://sfx/hit.wav", -6.0)
	bump_sfx = _sfx("res://sfx/bump.wav", 0.0)

	var h: float = main.player_height
	hud = Fx.label("", 56, Fx.TEXT, 0.0022)
	hud.position = Vector3(0, h * 1.12, -3.0)
	add_child(hud)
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


func _process(delta: float) -> void:
	if done:
		return
	_advance_clock(delta)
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
		target.position = Vector3(base.x, base.y, _z_at(target.hit_time, HIT_Z))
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
	if hand.global_position.distance_to(target.global_position) > 0.22:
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
	Fx.burst(self, target.global_position, target.color, 32 if rating == "perfect" else 16)
	hand.rumble(0.9 if rating == "perfect" else 0.5, 0.07)
	hit_sfx.play()
	target.vanish()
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
				if o.type == "bar":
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
	hud.text = "%s   %d Punkte   ×%d\nCombo %d   %s / %s   %d kcal   %d FPS" % [
		stats["title"], stats["score"], _multiplier(), stats["combo"],
		_fmt(t), _fmt(length), int(stats["kcal"]), Engine.get_frames_per_second()]
	if song_time < 0.0:
		big.text = str(ceili(-song_time))
		if block_info != "":
			hud.text = "%s\nAls Nächstes: %s" % [block_info, stats["title"]]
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
			if o.type == "bar":
				want_head.y = o.bar_bottom - 0.2
			else:
				want_head.x = 0.3 if o.side == "L" else -0.3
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
