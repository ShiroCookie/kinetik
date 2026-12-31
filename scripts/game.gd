class_name Game
extends Node3D
## Plays one track: spawns targets and obstacles from the beat map,
## checks hits and dodges, keeps score and shows the HUD.

signal finished(stats: Dictionary)

## Seconds a target is visible before it must be hit.
## Seconds in which a shortened song fades out.
const FADE := 5.0
const APPROACH := 1.8
const SPAWN_Z := -16.0
## Where targets are when they should be hit (in front of the player).
const HIT_Z := -0.55
const LEAD_IN := 3.0
## So far exercises and finale follow a player who walks away from the middle.
const DRIFT := 0.4
## Extra points for a clean punch right on the beat.
const BEAT_POINTS := 50

var main: Node  # main.gd
var map: Dictionary = {}
var events: Array = []
var next_idx := 0
var song_time := -LEAD_IN
var length := 0.0
var targets: Array[Target] = []
var obstacles: Array[Obstacle] = []
var guards: Array[Guard] = []
var poses: Array[PoseWall] = []
## The rope to weave under, see Extras.
var weave: Weave
var music: AudioStreamPlayer
var hud: Hud
var next_label: Label3D
var big: Label3D
var done := false
var block_info := ""
var paused := false
var sounds: GameSounds
## The big orb at the end, null in the warm-up and cool-down.
var finale: Finale
## Only in the warm-up and the cool-down.
var calm: Calm

## Seconds a target needs to arrive (shorter in the "Blitz" challenge).
var approach := APPROACH
## Current intensity; changes while playing if `adaptive` is on.
var level := 2
var adaptive := false
var _maps := {}
var _base_level := 2
var _next_check := 0.0
var _good_checks := 0
var mode := ""
## The combination practised now, and how many punches each one still needs.
var _combo_id := -1
var _groups := {}
var combo_label: Label3D
var _told_end := false
var _seen := 0
var _hit := 0
var _count := 99
var _boost := 0.0
var _latency := 0.0
var _stream: AudioStreamSynchronized
## How the punches land, see Technique. focus: the punch to practise, "" = none.
var technique := Technique.new()
var focus := ""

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
	"poses": 0,
	"poses_ok": 0,
	"combos": 0,
	"combos_ok": 0,
	"finales_ok": 0,
	"finale_hits": 0,
	"powers": 0,
	"powers_ok": 0,
	"weaves": 0,
	"weaves_ok": 0,
	"top_speed": 0.0,
	"kcal": 0.0,
	"seconds": 0.0,
}


## track: an entry of music/tracks.json. info: a line shown before the start,
## e.g. "Block 2 / 6". lead_in: seconds of countdown before the music.
## options: "adaptive" (bool), "without" (see MapGen.generate()),
## "modifier" (see MapGen.MODIFIERS), "seed", "grand" (bool): a bigger finale,
## "focus": a punch of Technique.NAMES to practise.
func start(p_main: Node, track: Dictionary, p_mode: String, intensity: int, info := "", lead_in := LEAD_IN, options := {}) -> void:
	main = p_main
	mode = p_mode
	map = track
	block_info = info
	song_time = -lead_in
	var modifier: String = options.get("modifier", "")
	if modifier == "blitz":
		approach = 1.25
	elif mode in ["warmup", "cooldown"]:
		# Slow, and to be seen for a long time.
		approach = 3.0
	adaptive = options.get("adaptive", false) and mode not in ["warmup", "cooldown"]
	level = intensity
	_base_level = intensity
	var seed: int = options.get("seed", 42 if main.autotest else randi())
	for i in range(maxi(1, level - 1), mini(4, level + 1) + 1) if adaptive else [level]:
		_maps[i] = MapGen.generate(track, mode, i, seed, modifier, options.get("without", []))
	if mode not in ["warmup", "cooldown"]:
		finale = Finale.new()
		add_child(finale)
		finale.setup(self, track, options.get("grand", false))
		for i: int in _maps:
			_maps[i] = finale.trim(_maps[i])
	if options.get("focus", "") != "":
		for i: int in _maps:
			var more := Technique.practise(_maps[i], options["focus"])
			if more != _maps[i]:
				_maps[i] = more
				focus = options["focus"]
	events = _maps[level]
	length = float(track["length"])
	stats["title"] = "%s · %s" % [track["title"], tr(MapGen.MODE_NAMES[mode])]

	music = AudioStreamPlayer.new()
	_stream = make_stream(track)
	music.stream = _stream
	music.bus = &"Music"
	add_child(music)
	_latency = AudioServer.get_output_latency()
	sounds = GameSounds.new()
	add_child(sounds)
	sounds.setup(track, _latency)

	var h: float = main.player_height
	hud = Hud.new()
	add_child(hud)
	hud.setup(stats["title"], h)
	next_label = Fx.label("", 60, Fx.TEXT, 0.0024)
	next_label.position = Vector3(0, h * 1.25, -3.0)
	add_child(next_label)
	combo_label = Fx.label("", 90, Fx.WARN, 0.0026)
	combo_label.position = Vector3(0, h * 1.32, -3.4)
	add_child(combo_label)
	big = Fx.label("", 160, Fx.TEXT, 0.003)
	big.position = Vector3(0, h * 0.95, -3.0)
	add_child(big)
	weave = Weave.new()
	add_child(weave)
	weave.setup(self)
	var first := FirstLook.new()
	add_child(first)
	first.setup(mode, h)
	if mode in ["warmup", "cooldown"]:
		calm = Calm.new()
		add_child(calm)
		calm.setup(self)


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


## The floor below the player's head.
func stand() -> Vector3:
	var head: Vector3 = main.head.global_position
	return Vector3(clampf(head.x, -DRIFT, DRIFT), 0, clampf(head.z, -DRIFT, DRIFT))


## Freezes the block (music, targets, clock) until resumed.
func set_paused(p: bool) -> void:
	paused = p
	music.stream_paused = p
	sounds.set_paused(p)
	if finale:
		# The orb is so close that it would cover the menu.
		finale.visible = finale.active and not p
	weave.visible = weave.active and not p
	for n in targets:
		n.process_mode = Node.PROCESS_MODE_DISABLED if p else Node.PROCESS_MODE_INHERIT


func _process(delta: float) -> void:
	if done or paused:
		return
	_advance_clock(delta)
	sounds.update(song_time)
	_beat_pulse()
	if main.autotest and not main.idle_test:
		_autoplay()
		for hand: Hand in main.hands.values():
			hand.track(delta)
	_spawn()
	_update_targets()
	_update_obstacles()
	_update_guards()
	_update_poses()
	weave.update(delta)
	if calm:
		calm.update(delta)
	if finale:
		finale.update(delta)
	if finale == null or not finale.active:
		_adapt()
	else:
		combo_label.text = ""
	_update_boost(delta)
	if map.has("cut"):
		music.volume_db = linear_to_db(clampf((length - song_time) / FADE, 0.001, 1.0))
	_update_kcal(delta)
	if not _told_end and length > 60.0 and not mode in ["warmup", "cooldown"] and song_time > length - 30.0:
		_told_end = true
		main.coach.say("sec30")
	_update_hud()
	if next_idx >= events.size() and targets.is_empty() and obstacles.is_empty() and guards.is_empty() and poses.is_empty() and (calm == null or calm.idle()) and song_time > length + (Finale.CALM if finale else 0.0):
		done = true
		music.stop()
		finished.emit(stats)


func _advance_clock(delta: float) -> void:
	song_time += delta
	if song_time >= 0.0 and not music.playing and song_time < length:
		music.play(song_time)
	# Follow the audio clock so targets stay in sync with the music. The clock
	# moves in small steps, so the difference is evened out gradually: a sudden
	# correction would make all targets jump.
	if music.playing and not main.autotest:
		var audio_t := music.get_playback_position() + AudioServer.get_time_since_last_mix() - _latency
		var error := audio_t - song_time
		if absf(error) > 0.15:
			song_time = audio_t
		else:
			song_time += error * minf(1.0, delta * 2.0)


## Lets the arena flash on every beat.
func _beat_pulse() -> void:
	var beat := 60.0 / float(map["bpm"])
	var p := 0.0
	if song_time >= 0.0 and song_time < length:
		p = exp(-fposmod(song_time, beat) * 9.0)
	if calm:
		p = calm.pulse(p)
	main.arena.set_beat(p, song_time / beat, beat * (HIT_Z - SPAWN_Z) / approach)


## The melody and extra percussion grow with the multiplier.
func _update_boost(delta: float) -> void:
	var want: float = [0.0, 0.45, 0.75, 1.0][_multiplier() - 1]
	if calm:
		# Few targets, so the combo grows slowly.
		want = maxf(want, 0.6)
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
	# Up only after two good checks in a row, down at once.
	_good_checks = _good_checks + 1 if rate >= 0.95 else 0
	if _good_checks >= 2:
		_good_checks = 0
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
	if Extras.weaving_at(events, switch_at, bar):
		switch_at += bar
	var kept := events.filter(func(e): return e["t"] < switch_at)
	events = kept + (_maps[to] as Array).filter(func(e): return e["t"] >= switch_at)
	var up := to > level
	level = to
	main.coach.say("level_up" if up else "level_down")
	_announce("STUFE HOCH" if up else "ETWAS RUHIGER", Fx.WARN if up else Fx.LEFT)
	if up:
		sounds.arpeggio(song_time, 6)
	print("LEVEL ", level)


func _announce(text: String, color: Color) -> void:
	Fx.popup(self, Vector3(0, main.player_height * 1.02, -1.4), text, color, 150)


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
			main.coach.call_out("guard")
			var g := Guard.new()
			g.setup(t, h * 0.93)
			g.position.z = SPAWN_Z
			add_child(g)
			guards.append(g)
		elif e["type"] == "pose":
			stats["poses"] += 1
			if stats["poses"] == 1:
				main.coach.say("pose")
			var p := PoseWall.new()
			p.setup(e["pose"], t, h)
			p.position.z = SPAWN_Z
			add_child(p)
			poses.append(p)
		elif e["type"] == "punch":
			stats["punches"] += 1
			var target: Target = _power_target() if e.has("power") else Target.new()
			target.setup(e["hand"], e["kind"], t)
			target.group = e.get("group", -1)
			if target.group >= 0 and not _groups.has(target.group):
				stats["combos"] += 1
				_groups[target.group] = e["of"]
			target.base = Target.hit_point(e["hand"], e["kind"]) + Vector3(float(e.get("x", 0.0)), h * 0.8 + float(e.get("y", 0.0)), 0)
			add_child(target)
			target.move_to(t - song_time, _speed())
			_link_double(target)
			targets.append(target)
		elif e["type"] == "call":
			_call_combo(e["combo"])
		elif e["type"] == "weave":
			weave.begin(e)
		elif calm and e["type"] in Calm.TYPES:
			calm.spawn(e)
		else:
			stats["obstacles"] += 1
			var o := Obstacle.new()
			o.setup(e["type"], e.get("side", "L"), t, h * 0.8 + float(e.get("y", 0.0)))
			add_child(o)
			obstacles.append(o)


func _power_target() -> PowerTarget:
	stats["powers"] += 1
	if stats["powers"] == 1:
		Extras.explain(self, "KRAFTSCHLAG", "Ausholen und einmal richtig fest", Fx.WARN, approach - 0.2)
	var target := PowerTarget.new()
	target.need = PowerTarget.NEED[level - 1]
	return target


func _call_combo(id: int) -> void:
	if id == _combo_id:
		return
	_combo_id = id
	combo_label.text = MapGen.COMBOS[id][0]
	main.coach.call_out("combo_%d" % id)


## A combination is clean if every punch had the right hand and direction.
func _count_combo(target: Target, rating: String) -> void:
	if target.group < 0 or rating == "ok":
		return
	_groups[target.group] -= 1
	if _groups[target.group] == 0:
		stats["combos_ok"] += 1
		stats["score"] += 400 * _multiplier()
		Fx.popup(self, target.global_position + Vector3(0, 0.2, 0), "KOMBI!", Fx.GOOD, 100)
		sounds.arpeggio(song_time, 3)


## Connects two straight targets that must be hit at the same time.
func _link_double(target: Target) -> void:
	if targets.is_empty() or target.is_directional():
		return
	var other: Target = targets[-1]
	if other.hand != target.hand and not other.is_directional() and absf(other.hit_time - target.hit_time) < 0.01:
		target.link_to(other.base - target.base)


## Metres per second at which everything comes closer.
func _speed() -> float:
	return (HIT_Z - SPAWN_Z) / approach


func _z_at(hit_time: float, hit_z: float) -> float:
	var speed := (hit_z - SPAWN_Z) / approach
	return hit_z - (hit_time - song_time) * speed


func _update_targets() -> void:
	for target in targets.duplicate():
		target.move_to(target.hit_time - song_time, _speed())
		if target.resolved:
			continue
		var hit := false
		for hand in main.hands.values():
			if (target as PowerTarget).try_hit(self, hand) if target is PowerTarget else _try_hit(target, hand):
				hit = true
				break
		if hit:
			targets.erase(target)
		elif song_time - target.hit_time > 0.3:
			_miss(target)


func _try_hit(target: Target, hand: Hand) -> bool:
	var hit: Dictionary
	if main.desktop:
		# A mouse click always punches in the right direction.
		if hand.global_position.distance_to(target.global_position) > Strike.ASSIST:
			return false
		hit = {"rating": "perfect" if hand.side == target.hand else "ok", "hint": "ANDERE HAND"}
	else:
		if hand.since_hit < Strike.REST:
			return false
		hit = Strike.judge(target, hand)
	if hit.is_empty():
		return false
	hand.since_hit = 0.0
	var spd := hand.speed()
	var rating: String = hit["rating"]
	var points := {"perfect": 300, "good": 200, "ok": 100}[rating] as int
	_add_combo()
	_seen += 1
	_hit += 1
	stats[rating] += 1
	stats["score"] += points * _multiplier()
	var texts := {"perfect": "PERFEKT", "good": "GUT", "ok": hit["hint"]}
	var colors := {"perfect": target.color, "good": Fx.GOOD, "ok": Fx.MUTED}
	var text: String = tr(texts[rating])
	var on_beat := technique.hit(target.hand, target.kind, rating != "ok", hand.side == target.hand, song_time - target.hit_time, spd)
	if on_beat and calm == null:
		stats["score"] += BEAT_POINTS * _multiplier()
		sounds.note(song_time, 2, -21.0, hand.side)
		if technique.praise_now(song_time):
			text += "\n" + tr("IM TAKT")
	# A new hardest punch of this block gets its speed shown.
	if spd > float(stats["top_speed"]):
		if stats["max_combo"] > 8 and spd > 3.0 and not "\n" in text:
			text += "\n%d km/h" % roundi(spd * 3.6)
		stats["top_speed"] = spd
	Fx.popup(self, target.global_position, text, colors[rating])
	Fx.shatter(self, target.global_position, target.color, hand.velocity, clampf(spd / 5.0, 0.2, 1.0))
	hand.rumble(0.9 if rating == "perfect" else 0.5, 0.07)
	sounds.hit(rating, hand.side, spd, song_time, target.hit_time)
	_count_combo(target, rating)
	target.vanish(true)
	return true


func _miss(target: Target) -> void:
	technique.miss(target.hand, target.kind)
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
				sounds.bump()
				for hand in main.hands.values():
					hand.rumble(1.0, 0.25)
				Fx.popup(self, head + Vector3(0, 0.1, -0.8), "AUTSCH", Fx.BAD)
			else:
				stats["dodges"] += 1
				if o.type != "wall":
					stats["squats"] += 1
					# Lifting the body by about 40 cm.
					stats["kcal"] += 0.3 * _weight_factor()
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
			sounds.guard(song_time)
		elif dt > Guard.WINDOW:
			g.resolved = true
			stats["combo"] = 0
			sounds.bump()
			for hand: Hand in main.hands.values():
				hand.rumble(1.0, 0.2)
			Fx.popup(self, head + Vector3(0, 0.05, -0.8), "FÄUSTE HOCH!", Fx.BAD)
		if g.resolved:
			guards.erase(g)
			g.queue_free()


func _update_poses() -> void:
	var head: Vector3 = main.head.global_position
	for p in poses.duplicate():
		p.position.z = _z_at(p.hit_time, head.z - 0.3)
		var dt: float = song_time - p.hit_time
		if not p.resolved and dt > -1.0:
			p.show_fit(head, main.hands)
			if dt >= -PoseWall.EARLY and dt <= PoseWall.LATE and p.problem(head, main.hands) == "":
				p.matched = true
			if p.matched and dt >= 0.0:
				_pose_done(p, head)
			elif dt > PoseWall.LATE:
				_pose_missed(p, head)
		if p.position.z > head.z + 2.5:
			poses.erase(p)
			p.queue_free()


func _pose_done(p: PoseWall, head: Vector3) -> void:
	p.resolved = true
	p.dissolve()
	stats["poses_ok"] += 1
	_add_combo()
	stats["score"] += 350 * _multiplier()
	Fx.popup(self, head + Vector3(0, 0.1, -1.0), "STARKE POSE!", Fx.GOOD)
	for hand: Hand in main.hands.values():
		Fx.shatter(self, hand.global_position, Fx.GOOD, Vector3(0, 0.3, -1), 0.4)
		hand.rumble(0.8, 0.12)
	sounds.guard(song_time)
	sounds.arpeggio(song_time, 3)


func _pose_missed(p: PoseWall, head: Vector3) -> void:
	p.resolved = true
	stats["combo"] = 0
	sounds.bump()
	for hand: Hand in main.hands.values():
		hand.rumble(1.0, 0.2)
	Fx.popup(self, head + Vector3(0, 0.05, -0.8), p.problem(head, main.hands), Fx.BAD)


## One more in a row: bigger multiplier, milestones.
func _add_combo() -> void:
	var before := _multiplier()
	stats["combo"] += 1
	var combo: int = stats["combo"]
	stats["max_combo"] = maxi(stats["max_combo"], combo)
	if _multiplier() > before:
		_announce("×%d" % _multiplier(), [Fx.MUTED, Fx.LEFT, Fx.GOOD, Fx.WARN][_multiplier() - 1])
		sounds.arpeggio(song_time, 3)
	elif combo in [50, 100] or combo % 200 == 0:
		_announce(tr("%der COMBO!") % combo, Fx.WARN)
		main.arena.cheer()
		if combo in [50, 100]:
			main.coach.say("streak_%d" % combo)
		sounds.arpeggio(song_time, 6)


func _multiplier() -> int:
	return mini(4, 1 + int(stats["combo"]) / 8)


## Calories grow with the body weight, the numbers below are for 75 kg.
func _weight_factor() -> float:
	return main.settings.weight / 75.0


## Rough estimate: base metabolic effort plus a share from hand speed.
func _update_kcal(delta: float) -> void:
	if song_time < 0.0:
		return
	stats["seconds"] += delta
	var hand_speed := 0.0
	for hand in main.hands.values():
		hand_speed += minf(hand.velocity.length(), 6.0)
	var kcal_per_min := 4.0 + hand_speed * 0.9
	stats["kcal"] += kcal_per_min * _weight_factor() * delta / 60.0


func _update_hud() -> void:
	var t := maxf(song_time, 0.0)
	hud.refresh(stats["score"], _multiplier(), stats["combo"], _fmt(maxf(length - t, 0.0)), t / length,
			"%s  ·  %d kcal  ·  %d FPS" % [tr(Settings.LEVEL_NAMES[level]), int(stats["kcal"]), Engine.get_frames_per_second()])
	for hand in main.hands.values():
		hand.set_charge((_multiplier() - 1) / 3.0)
	next_label.visible = song_time < 0.0 and not (calm and calm.asked)
	if song_time < 0.0:
		var n := ceili(-song_time)
		# In a longer countdown only the end matters.
		big.text = str(n) if n <= 3 or calm == null else ""
		if n != _count and n <= 3:
			sounds.countdown(false)
		_count = n
		var lines: PackedStringArray = []
		if block_info != "":
			lines.append(tr("%s\nAls Nächstes: %s") % [block_info, stats["title"]])
		if focus != "":
			lines.append(tr("Fokus: %s") % tr(Technique.NAMES[focus]))
		next_label.text = "\n".join(lines)
	elif song_time < 0.8:
		big.text = "LOS!"
		if _count != 0:
			_count = 0
			sounds.countdown(true)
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
	for p in poses:
		if absf(p.hit_time - song_time) < 0.15:
			want_head = p.safe_head(want_head.z)
	want_head = weave.safe_head(want_head)
	head.position = want_head
	for hand: Hand in main.hands.values():
		var rest := Vector3(-0.2 if hand.side == "L" else 0.2, h * 0.75, -0.25)
		hand.position = rest
		if finale and finale.autoplay(hand):
			continue
		for g in guards:
			if absf(g.hit_time - song_time) < 0.1:
				hand.global_position = Guard.fist_position(head.global_position, hand.side)
		for p in poses:
			if absf(p.hit_time - song_time) < 0.15:
				hand.position = p.safe_fist(hand.side, -0.3)
		var light: Variant = calm.autoplay_point(hand.side) if calm else null
		if light != null:
			hand.global_position = light
		# Real punches: draw the fist back for a moment, then through the target.
		for target in targets:
			var dt := target.hit_time - song_time
			if target.hand != hand.side or dt > 0.2 or dt < -0.05:
				continue
			var start := target.base - target.wanted_direction() * 0.45
			hand.position = start.lerp(target.base, 1.0 - dt / target.swing) if dt < target.swing else rest.lerp(start, (0.2 - dt) / (0.2 - target.swing))
			break
