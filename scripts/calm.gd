class_name Calm
extends Node3D
## Runs what only the warm-up and the cool-down have: the names of the exercises,
## the lights to follow (flow.gd) and the breathing ring. Everything follows the
## clock of the game.
##
## The lights are not where the fists are: that is too close to see, and with
## the arms out it is beside the eyes. They are on a board in front of the
## player, larger, together with a figure that moves like the player.

const TYPES := ["exercise", "flow", "breath"]
## Seconds an exercise is announced before it starts.
const ANNOUNCE := 2.4
## Share of the beads for each rating. Generous on purpose.
const PERFECT := 0.6
const GOOD := 0.3
const OK := 0.08
const RING_SMALL := 0.5
const RING_BIG := 1.15
## The board: how far away, how much larger than real, and how high the
## shoulders are shown, as a share of the body height.
const AWAY := 2.4
const LARGER := 1.5
const SHOULDERS := 0.67
## The figure stays so many seconds after the last light.
const LINGER := 1.0
## How fast the exercises follow a player who has moved.
const FOLLOW := 0.7

var game: Game
var flows: Array[Flow] = []
var _cool := false
var _beat := 0.6
## Where the player stands, slowly followed: the lights appear around that place.
var _stand := Vector3.ZERO
var _board: Node3D
var _figure: Figure
var _last_light := -9.0
## How much of the depth of the fists the figure shows, see Flow.shown().
var _depth := Flow.FLAT
## Measures the arms in the countdown of the first warm-up, otherwise null.
var _reach: Reach
## The countdown belongs to the measuring, no other texts there.
var asked := false
var _title: Label3D
var _hint: Label3D
var _next := {}
var _breath := {}
var _breaths: Array[Dictionary] = []
var _ring: Node3D
var _ring_glow: ShaderMaterial
var _ring_label: Label3D
## How full the lungs should be, 0..1.
var _air := 0.0


func setup(p_game: Game) -> void:
	game = p_game
	_cool = game.mode == "cooldown"
	_beat = 60.0 / float(game.map["bpm"])
	var h: float = game.main.player_height
	_title = Fx.label("", 110, Fx.GOOD.lightened(0.45), 0.0026)
	# Higher than the hands of the figure ever get.
	_title.position = Vector3(0, h * 1.72, -3.6)
	_title.outline_size = 26
	add_child(_title)
	_hint = Fx.label("", 60, Fx.TEXT, 0.0026)
	_hint.position = _title.position - Vector3(0, 0.25, 0)
	_hint.outline_size = 18
	add_child(_hint)
	# The names of combinations stand where the hint would be.
	game.combo_label.position = _hint.position + Vector3(0, -0.05, 0)
	game.combo_label.outline_size = 26
	_stand = _body_spot()
	_board = Node3D.new()
	_board.scale = Vector3.ONE * LARGER
	add_child(_board)
	_figure = Figure.new()
	_board.add_child(_figure)
	_place_board()
	if game.mode == "warmup" and game.main.arm_unknown():
		_reach = Reach.new(h)
		asked = true
		_show_exercise({"text": "ARME ZUR SEITE", "hint": "Ganz lang machen und kurz halten"})
	if _cool:
		_build_ring(h)


func _build_ring(h: float) -> void:
	_ring = Node3D.new()
	_ring.position = Vector3(0, h * 0.86, -4.2)
	_ring.visible = false
	add_child(_ring)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.98
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	var mi := Fx.mesh(torus, Fx.flat_mat(Fx.GOOD.lightened(0.45)))
	mi.rotation_degrees.x = 90
	_ring.add_child(mi)
	var glow := Fx.halo(Fx.GOOD, 2.6, 0.2)
	_ring_glow = glow.material_override
	_ring.add_child(glow)
	# Takes turns with the hint.
	_ring_label = Fx.label("", 80, Fx.TEXT, 0.0026)
	_ring_label.position = _hint.position
	add_child(_ring_label)


## Puts the player's shoulders on the board where they are easy to see.
func _place_board() -> void:
	var h: float = game.main.player_height
	_board.position = _stand + Vector3(0, h * (SHOULDERS - LARGER * Reach.SHOULDER.y), -Reach.BEHIND * h - AWAY)


## Below the shoulders, which are a bit behind the eyes.
func _body_spot() -> Vector3:
	return game.stand() + Vector3(0, 0, Reach.BEHIND * game.main.player_height)


## Where the exercises are one frame later. Leaning into a stretch must not move
## the goal.
static func follow(from: Vector3, to: Vector3, running: Array[Flow], now: float, delta: float) -> Vector3:
	if running.any(func(f): return f.leaning(now)):
		return from
	return from.lerp(to, 1.0 - exp(-delta * FOLLOW))


func idle() -> bool:
	return flows.is_empty()


func spawn(e: Dictionary) -> void:
	match String(e["type"]):
		"exercise":
			_next = e
		"breath":
			_breaths.append(e)
		"flow":
			var f := Flow.new()
			f.setup(e, game.main.player_height, game.main.arm_length(), _beat / 4.0)
			f.visible = false
			_board.add_child(f)
			flows.append(f)
			game.stats["punches"] += 1


func update(delta: float) -> void:
	var now := game.song_time
	_stand = follow(_stand, _body_spot(), flows, now, delta)
	_place_board()
	_measure(delta)
	if not _next.is_empty() and now > float(_next["t"]) - ANNOUNCE:
		_show_exercise(_next)
		_next = {}
	_update_ring(now)
	for i in range(flows.size() - 1, -1, -1):
		var f := flows[i]
		f.show_at(now, delta)
		_touch(f, now)
		if f.complete(now) or now > f.end() + Flow.LATE:
			flows.remove_at(i)
			_rate(f)
		if f.visible:
			_last_light = now
	_depth = move_toward(_depth, 1.0 if flows.any(func(f): return f.path == "forward") else Flow.FLAT, delta)
	_figure.update(_reach != null or now - _last_light < LINGER, _stand, game.main.head.global_position, _depth,
		game.main.hands, game.main.player_height, game.main.arm_length(), delta)


func _measure(delta: float) -> void:
	if _reach == null:
		return
	var hands: Dictionary = game.main.hands
	var settled := _reach.look(game.main.head.global_position, hands["L"].global_position, hands["R"].global_position, delta)
	if not settled and game.song_time <= -0.5:
		return
	# If nobody did it, the usual length has to do, next time it asks again.
	if _reach.arm > 0.0:
		_show_exercise({"text": "PASST!", "hint": "Die Übungen richten sich jetzt nach deinen Armen"})
		game.sounds.arpeggio(game.song_time, 3)
		game.main.set_arm(_reach.arm)
	_reach = null


func _show_exercise(e: Dictionary) -> void:
	_title.text = e["text"]
	_hint.text = e["hint"]
	if e["hint"] != "":
		# Otherwise the name of a combination stands there.
		game.combo_label.text = ""
	for l: Label3D in [_title, _hint]:
		l.scale = Vector3.ONE * 0.7
		l.modulate.a = 0.0
		var tw := l.create_tween().set_parallel(true)
		tw.tween_property(l, "scale", Vector3.ONE, 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
		tw.tween_property(l, "modulate:a", 1.0, 0.25)
	if game.song_time > 1.0:
		game.sounds.arpeggio(game.song_time, 3)


func _touch(f: Flow, now: float) -> void:
	if f.start - now > Flow.EARLY:
		return
	var hand: Hand = game.main.hands[f.side]
	var before := f.collected
	if game.main.desktop:
		# The mouse points at the board. One for both hands: the other one mirrors it.
		var eye: Vector3 = game.main.head.global_position
		var way: Vector3 = game.main._aim - eye
		var aim := _board.to_local(eye + way * ((_board.position.z - eye.z) / way.z))
		aim.x = absf(aim.x) * signf(f.at(now).x)
		aim.z = f.at(now).z
		f.touch(aim, now)
	else:
		f.touch(hand.global_position - _stand, now)
	if f.collected == before:
		return
	hand.rumble(0.12 if _cool else 0.2, 0.02)
	# A note on every beat in the cool-down, on every half beat in the warm-up.
	var every := 4 if _cool else 2
	if f.length > 0.0 and before / every != f.collected / every:
		game.sounds.note(now, f.collected / every + (0 if f.side == "L" else 1), -24.0, f.side)


func _rate(f: Flow) -> void:
	var share := f.share()
	var rating := "perfect" if share >= PERFECT else "good" if share >= GOOD else "ok" if share >= OK else ""
	f.finish(rating != "")
	if rating == "":
		# No reproach: it just fades.
		game.stats["missed"] += 1
		game.stats["combo"] = 0
		return
	game.stats[rating] += 1
	game._add_combo()
	game.stats["score"] += {"perfect": 300, "good": 200, "ok": 100}[rating] * game._multiplier()
	var where := _board.to_global(f.at(f.end()))
	if f.length > 0.0:
		# Popups move away from the hit, here they are far enough already.
		Fx.popup(game, Vector3(where.x / 1.8, where.y - 0.1, where.z + 1.0), {"perfect": "SCHÖN!", "good": "GUT", "ok": "WEITER SO"}[rating], f.color, 120)
		game.sounds.arpeggio(game.song_time, 3)
	else:
		Fx.shatter(game, where, f.color, Vector3.UP, 0.2)
		game.sounds.note(game.song_time, 2, -13.0, f.side)
	(game.main.hands[f.side] as Hand).rumble(0.4, 0.06)


## Grows while breathing in, shrinks while breathing out.
func _update_ring(now: float) -> void:
	if _ring == null:
		return
	# Breaths arrive early: the running one is finished first.
	if not _breaths.is_empty() and (_breath.is_empty() or now >= _breath["t"] + _breath["in"] + _breath["out"]):
		_breath = _breaths.pop_front()
	var t := now - float(_breath.get("t", INF))
	var b_in: float = _breath.get("in", 4.0)
	var b_out: float = _breath.get("out", 6.0)
	_ring.visible = t > -1.0 and t < b_in + b_out + 0.8
	_ring_label.visible = _ring.visible
	_hint.visible = not _ring.visible or t < 0.0 or t > b_in + b_out
	if not _ring.visible:
		_air = 0.0
		return
	_air = smoothstep(0.0, b_in, t) if t < b_in else 1.0 - smoothstep(b_in, b_in + b_out, t)
	_ring.scale = Vector3.ONE * lerpf(RING_SMALL, RING_BIG, _air) * smoothstep(-1.0, -0.4, t) * (1.0 - smoothstep(0.4, 0.8, t - b_in - b_out))
	_ring_glow.set_shader_parameter("strength", 0.12 + 0.3 * _air)
	_ring_label.text = "" if t < 0.0 else "EINATMEN" if t < b_in else "AUSATMEN" if t < b_in + b_out else ""


## The light of the arena is calmer in the cool-down and breathes with the player.
func pulse(p: float) -> float:
	return maxf(p * 0.35, _air * 0.6) if _cool else p


## Where the autopilot puts this hand, or null if there is nothing to do.
func autoplay_point(side: String) -> Variant:
	for f in flows:
		if f.side == side and game.song_time > f.start - 0.1 and game.song_time < f.end() + 0.1:
			return _stand + f.at(game.song_time)
	return null
