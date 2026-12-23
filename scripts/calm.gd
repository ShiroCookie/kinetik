class_name Calm
extends Node3D
## Runs what only the warm-up and the cool-down have: the names of the exercises,
## the lights to follow (flow.gd) and the breathing ring. Everything follows the
## clock of the game.

const TYPES := ["exercise", "flow", "breath"]
## Seconds an exercise is announced before it starts.
const ANNOUNCE := 1.6
## Share of the beads for each rating. Generous on purpose.
const PERFECT := 0.6
const GOOD := 0.3
const OK := 0.08
const RING_SMALL := 0.3
const RING_BIG := 0.78

var game: Game
var flows: Array[Flow] = []
var _cool := false
var _beat := 0.6
## Where the player stands, slowly followed: the lights appear around that place.
var _stand := Vector3.ZERO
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
	_title.position = Vector3(0, h * 1.44, -3.6)
	_title.outline_size = 26
	add_child(_title)
	_hint = Fx.label("", 60, Fx.TEXT, 0.0026)
	_hint.position = Vector3(0, h * 1.44 - 0.25, -3.6)
	_hint.outline_size = 18
	add_child(_hint)
	# The names of combinations stand where the hint would be.
	game.combo_label.position = _hint.position + Vector3(0, -0.05, 0)
	game.combo_label.outline_size = 26
	_stand = _head_spot()
	if _cool:
		_build_ring(h)


func _build_ring(h: float) -> void:
	_ring = Node3D.new()
	_ring.position = Vector3(0, h * 0.9, -2.8)
	_ring.visible = false
	add_child(_ring)
	var torus := TorusMesh.new()
	torus.inner_radius = 0.97
	torus.outer_radius = 1.0
	torus.rings = 48
	torus.ring_segments = 6
	var mi := Fx.mesh(torus, Fx.flat_mat(Fx.GOOD.lightened(0.45)))
	mi.rotation_degrees.x = 90
	_ring.add_child(mi)
	var glow := Fx.halo(Fx.GOOD, 2.6, 0.2)
	_ring_glow = glow.material_override
	_ring.add_child(glow)
	_ring_label = Fx.label("", 64, Fx.TEXT, 0.0022)
	_ring_label.position = _ring.position + Vector3(0, 0, 0.02)
	add_child(_ring_label)


func _head_spot() -> Vector3:
	var head: Vector3 = game.main.head.global_position
	return Vector3(clampf(head.x, -0.4, 0.4), 0, clampf(head.z, -0.4, 0.4))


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
			f.setup(e, game.main.player_height, _beat / 4.0)
			f.position = _stand
			f.visible = false
			add_child(f)
			flows.append(f)
			game.stats["punches"] += 1


func update(delta: float) -> void:
	var now := game.song_time
	_stand = _stand.lerp(_head_spot(), 1.0 - exp(-delta * 0.7))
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
		# One mouse for both hands: the other one mirrors it.
		var aim: Vector3 = game.main._aim
		aim.x = absf(aim.x) * signf(f.at(now).x)
		f.touch(aim - f.position, now)
	else:
		f.touch(hand.global_position - f.position, now)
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
	var where: Vector3 = f.position + f.at(f.end())
	if f.length > 0.0:
		Fx.popup(game, where, {"perfect": "SCHÖN!", "good": "GUT", "ok": "WEITER SO"}[rating], f.color)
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
			return f.position + f.at(game.song_time)
	return null
