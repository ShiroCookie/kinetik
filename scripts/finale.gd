class_name Finale
extends Node3D
## The end of a block: in the last four bars of the song a big orb lands in front
## of the player and wants to be hammered with quick punches of either hand. Every
## hit cracks it a bit more. The last one, or the final beat of the song, makes it
## burst. Nobody can fail here, hits only give extra points.
##
## Everything is built when the block starts and drawn once during the countdown,
## so nothing stutters when the orb appears. It takes about seven draw calls.

## Bars of the song it takes: one to arrive, the rest to punch.
const BARS := 4
## Quiet seconds between the end of the song and the end of the block.
const CALM := 2.0
## Size of the orb, normal and in the last block of a session.
const RADIUS := 0.36
const GRAND_RADIUS := 0.42
## Distance from the head to the front of the orb.
const REACH := 0.44
## Punches per second it takes to burst it, by intensity.
const PACE := [1.7, 2.4, 3.1, 3.8]
const HIT_POINTS := 250
const BURST_POINTS := 5000
const COLOR := Color("ffd27a")
const HIT_SLOTS := 5
const HIT_SPARKS := 16
const BURST_SPARKS := 240
## The spot of light at a hit comes at most this often: no flicker.
const SPOT_GAP := 0.45

var active := false
var landed := false
## Song time of the burst, -1 = not yet.
var burst_at := -1.0
var hits := 0
var need := 1
var _game: Game
var _grand := false
var _begin := 0.0
var _land := 0.0
var _end := 0.0
var _beat := 0.5
var _radius := RADIUS
var _centre := Vector3.ZERO
var _fists := {"L": Fist.new(), "R": Fist.new()}
var _warm := 8
var _clock := 0.0
var _damage := 0.0
var _push := Vector3.ZERO
var _push_speed := Vector3.ZERO
var _bump := 0.0
var _spot := 0.0
var _last_spot := -1.0
var _slot := 0
var _points := 0
var _slots := PackedVector4Array()

var _orb := Node3D.new()
var _shell: ShaderMaterial
var _core: MeshInstance3D
var _ring: MeshInstance3D
var _sparks: MultiMeshInstance3D
var _flash: MeshInstance3D
var _floor_ring: MeshInstance3D
var _wave: MeshInstance3D
var _call: Label3D
var _sum: Label3D

static var _shell_mesh: ArrayMesh


## Decides when the punches of one hand count. After a hit the fist has to come
## back a bit and start again, so shaking it on the surface gives nothing.
class Fist:
	const RADIUS := 0.06
	const MIN_SPEED := 1.5
	const PULL_BACK := 0.12

	var _ready := true
	var _pulled := false
	var _dir := Vector3.ZERO
	var _far := 0.0

	## Call once per frame. centre, radius: the orb. True for a new hit.
	func punch(p: Vector3, velocity: Vector3, centre: Vector3, radius: float) -> bool:
		var touching := p.distance_to(centre) < radius + RADIUS
		if not _ready:
			var way := p.dot(_dir)
			_far = maxf(_far, way)
			_pulled = _pulled or way < _far - PULL_BACK
			# Outside, or at the turning point of a short punch inside the orb.
			_ready = _pulled and (not touching or velocity.dot(_dir) > -0.3)
			return false
		if not touching or velocity.length() < MIN_SPEED or velocity.dot(centre - p) <= 0.0:
			return false
		_ready = false
		_pulled = false
		_dir = velocity.normalized()
		_far = p.dot(_dir)
		return true


func setup(game: Game, track: Dictionary, grand: bool) -> void:
	_game = game
	_grand = grand
	_beat = 60.0 / float(track["bpm"])
	_end = float(track["length"])
	_begin = _end - BARS * 4.0 * _beat
	_land = _begin + 4.0 * _beat
	_radius = GRAND_RADIUS if grand else RADIUS
	_build()
	# Far away and tiny, just to have everything drawn once.
	position = Vector3(0, 1.5, -20)
	scale = Vector3.ONE * 0.01
	_slots[HIT_SLOTS].w = 0.1


## The part of a beat map before the finale.
func trim(events: Array) -> Array:
	return events.filter(func(e): return e["t"] < _begin - 0.01)


func _build() -> void:
	add_child(_orb)
	_shell = ShaderMaterial.new()
	_shell.shader = preload("res://shaders/finale_orb.gdshader")
	_shell.set_shader_parameter("left", Fx.LEFT)
	_shell.set_shader_parameter("right", Fx.RIGHT)
	_shell.set_shader_parameter("hot", COLOR)
	if _shell_mesh == null:
		_shell_mesh = _build_shell()
	var shell := Fx.mesh(_shell_mesh, _shell)
	shell.custom_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	_orb.add_child(shell)
	var ball := SphereMesh.new()
	ball.radius = 0.93
	ball.height = 1.86
	ball.radial_segments = 32
	ball.rings = 16
	_core = Fx.mesh(ball, Fx.flat_mat(COLOR))
	_orb.add_child(_core)
	var quad := QuadMesh.new()
	quad.size = Vector2(4, 4)
	var ring := ShaderMaterial.new()
	ring.shader = preload("res://shaders/finale_ring.gdshader")
	ring.set_shader_parameter("color", COLOR)
	_ring = Fx.mesh(quad, ring)
	_orb.add_child(_ring)

	_build_sparks()
	_flash = Fx.halo(COLOR, 3.0, 0.5)
	add_child(_flash)
	var band := _build_band()
	_floor_ring = Fx.mesh(band, Fx.trail_mat())
	add_child(_floor_ring)
	_wave = Fx.mesh(band, Fx.trail_mat())
	_wave.rotation_degrees.x = 90
	add_child(_wave)

	_call = Fx.label("HAU DRAUF!", 90, Color.WHITE, 0.0018)
	add_child(_call)
	_sum = Fx.label("RUNDE GESCHAFFT!", 130, Color.WHITE, 0.0024)
	add_child(_sum)


func _build_sparks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = QuadMesh.new()
	mm.instance_count = HIT_SLOTS * HIT_SPARKS + BURST_SPARKS
	for i in mm.instance_count:
		var slot := mini(i / HIT_SPARKS, HIT_SLOTS)
		var v := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		if slot == HIT_SLOTS:
			# To the sides, up and away from the player.
			v = Vector3(v.x, v.y * 0.8 + 0.25, -absf(v.z) + 0.2).normalized() * rng.randf_range(3.0, 11.0)
		else:
			v *= rng.randf_range(1.5, 4.0)
		mm.set_instance_transform(i, Transform3D())
		mm.set_instance_color(i, [COLOR, Color.WHITE, Fx.LEFT, Fx.RIGHT][i % 4])
		mm.set_instance_custom_data(i, Color(v.x, v.y, v.z, slot + rng.randf() * 0.98))
	_sparks = MultiMeshInstance3D.new()
	_sparks.multimesh = mm
	_sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sparks.custom_aabb = AABB(Vector3.ONE * -8.0, Vector3.ONE * 16.0)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/sparks.gdshader")
	_sparks.material_override = mat
	add_child(_sparks)
	_slots.resize(HIT_SLOTS + 1)
	_slots.fill(Vector4(0, 0, 1, -1))


## A ball of 80 chunks, each made of 16 triangles. For what is stored in the
## corners see finale_orb.gdshader.
static func _build_shell() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	# The 12 corners of an icosahedron.
	var g := (1.0 + sqrt(5.0)) / 2.0
	var corners: Array[Vector3] = []
	for s: float in [-1.0, 1.0]:
		for r: float in [-1.0, 1.0]:
			corners.append_array([Vector3(s, r * g, 0), Vector3(0, s, r * g), Vector3(r * g, 0, s)])
	# Shifts the corners of the chunks a bit, so the cracks look less regular.
	var moved := {}
	var move := func(v: Vector3) -> Vector3:
		var key := v.normalized().snappedf(0.01)
		if not moved.has(key):
			moved[key] = (key + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.11).normalized()
		return moved[key]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in 12:
		for j in range(i + 1, 12):
			for k in range(j + 1, 12):
				var a := corners[i]
				var b := corners[j]
				var c := corners[k]
				if maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) > 2.1:
					continue
				for t: Array in [[a, a + b, a + c], [b, b + a, b + c], [c, c + a, c + b], [a + b, b + c, c + a]]:
					_add_chunk(st, move.call(t[0]), move.call(t[1]), move.call(t[2]), rng.randf())
	return st.commit()


static func _add_chunk(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, rnd: float) -> void:
	# Seen from outside the corners go clockwise.
	if (b - a).cross(c - a).dot(a) > 0.0:
		var swap := b
		b = c
		c = swap
	var mid := (a + b + c).normalized()
	const N := 4
	var add := func(u: int, v: int) -> void:
		var x := float(u) / N
		var y := float(v) / N
		var p := (a * (1.0 - x - y) + b * x + c * y).normalized()
		st.set_normal(p)
		st.set_uv(Vector2(x, y))
		st.set_custom(0, Color(mid.x, mid.y, mid.z, rnd))
		st.add_vertex(p)
	for u in N:
		for v in N - u:
			add.call(u, v)
			add.call(u + 1, v)
			add.call(u, v + 1)
			if u + v < N - 1:
				add.call(u + 1, v)
				add.call(u + 1, v + 1)
				add.call(u, v + 1)


## A flat ring with soft edges and radius 1.
static func _build_band() -> ArrayMesh:
	const N := 72
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for band: Array in [[0.78, 0.95, 0.0, 1.0], [0.95, 1.0, 1.0, 0.0]]:
		for i in N + 1:
			var dir := Vector3(sin(i * TAU / N), 0, cos(i * TAU / N))
			for e in 2:
				st.set_color(Color(1, 1, 1, band[2 + e]))
				st.add_vertex(dir * float(band[e]))
	return st.commit()


## Called by the running block every frame.
func update(delta: float) -> void:
	if _warm > 0:
		_warm -= 1
		if _warm == 0:
			position = Vector3.ZERO
			scale = Vector3.ONE
			_slots[HIT_SLOTS].w = -1.0
			visible = false
		return
	var t := _game.song_time
	if t < _begin:
		return
	if not active:
		_start()
	_clock += delta
	if t < _land:
		_fly((t - _begin) / (_land - _begin))
	elif burst_at < 0.0:
		if not landed:
			_touch_down()
		for hand: Hand in _game.main.hands.values():
			if burst_at < 0.0 and _fists[hand.side].punch(hand.global_position, hand.velocity, _centre, _size()):
				_hit(hand)
		if burst_at < 0.0 and t >= _end:
			_burst()
	_animate(delta)


func _start() -> void:
	active = true
	visible = true
	for n: Node3D in [_flash, _floor_ring, _wave, _call, _sum]:
		n.visible = false
	_fly(0.0)
	_game._announce("FINALE!", COLOR)
	_game.sounds.finale_rise(_land - _game.song_time)


## Comes down from the sky and gets slower and slower, x: 0..1.
func _fly(x: float) -> void:
	var head: Vector3 = _game.main.head.global_position
	# In front of the chest, wherever the player stands now.
	_centre = Vector3(clampf(head.x, -0.4, 0.4), _game.main.player_height * 0.77, clampf(head.z, -0.4, 0.4) - REACH - _radius)
	_orb.position = _centre + Vector3(0, 7, -40) * pow(1.0 - x, 3.0)


func _touch_down() -> void:
	landed = true
	_orb.position = _centre
	_sparks.position = _centre
	need = maxi(4, ceili(PACE[_game.level - 1] * (_end - _land) * (1.15 if _grand else 1.0)))
	_bump = 0.12
	_call.position = _centre + Vector3(0, _radius + 0.42, -0.8)
	_call.visible = true
	_show_left()
	_game.sounds.finale_land()
	for hand: Hand in _game.main.hands.values():
		hand.rumble(0.4, 0.2)


## The visible radius: it swells the more it cracks.
func _size() -> float:
	return _radius * (1.0 + 0.1 * _damage)


func _show_left() -> void:
	_call.text = tr("HAU DRAUF!") + "  %d" % (need - hits)


func _hit(hand: Hand) -> void:
	hits += 1
	_add_points(HIT_POINTS)
	_game.stats["finale_hits"] += 1
	var speed := hand.velocity.length()
	var dir := hand.velocity.normalized()
	var side := (hand.global_position - _centre).normalized()
	_push_speed += dir * clampf(speed * 0.35, 0.6, 1.8)
	_bump += 0.03
	var at := side * _size()
	_slots[_slot] = Vector4(at.x, at.y, at.z, 0.0)
	_slot = (_slot + 1) % HIT_SLOTS
	if _clock - _last_spot > SPOT_GAP:
		_last_spot = _clock
		_spot = 1.0
		_shell.set_shader_parameter("impact", Vector4(side.x, side.y, side.z, 1.0))
	hand.rumble(lerpf(0.7, 1.0, float(hits) / need), 0.07)
	_game.sounds.finale_hit(float(hits) / need, hand.side, speed, _game.song_time)
	_show_left()
	if hits >= need:
		_burst()


func _add_points(points: int) -> void:
	_points += points
	_game.stats["score"] += points


func _burst() -> void:
	burst_at = _game.song_time
	if hits >= need:
		_game.stats["finales_ok"] += 1
		_add_points(BURST_POINTS * (2 if _grand else 1))
	_slots[HIT_SLOTS] = Vector4(0, 0, 0, 0)
	_core.visible = false
	_ring.visible = false
	_call.visible = false
	for n: Node3D in [_flash, _floor_ring, _wave, _sum]:
		n.visible = true
	_flash.position = _centre + Vector3(0, 0, -1.4)
	_floor_ring.position = Vector3(_centre.x, 0.03, _centre.z)
	_wave.position = _centre + Vector3(0, 0, -0.6)
	_sum.position = Vector3(0, _game.main.player_height * 1.22, -3.0)
	_sum.text = tr("RUNDE GESCHAFFT!") + ("\n+%d" % _points if _points > 0 else "")
	_game.main.arena.cheer()
	if _grand:
		_game.main.arena.fireworks(5)
	_game.sounds.finale_burst(burst_at)
	for hand: Hand in _game.main.hands.values():
		hand.rumble(1.0, 0.5)


func _animate(delta: float) -> void:
	_shell.set_shader_parameter("clock", _clock)
	for i in _slots.size():
		if _slots[i].w >= 0.0:
			_slots[i].w += delta
	(_sparks.material_override as ShaderMaterial).set_shader_parameter("slots", _slots)
	if burst_at >= 0.0:
		_animate_burst(_game.song_time - burst_at)
		return
	var want := float(hits) / need
	_damage = move_toward(_damage, want, delta * maxf(0.3, (want - _damage) * 12.0))
	# A stiff spring: steps longer than this would make it explode.
	var step := minf(delta, 0.02)
	_push_speed -= (_push * 320.0 + _push_speed * 18.0) * step
	_push += _push_speed * step
	_bump *= exp(-delta * 9.0)
	_spot = maxf(0.0, _spot - delta * 4.0)
	_orb.position = _centre + _push if landed else _orb.position
	_orb.scale = Vector3.ONE * _size() * (1.0 + _bump + 0.02 * exp(-fposmod(_game.song_time, _beat) * 9.0))
	_orb.rotation.y = 0.12 * sin(_clock * 0.9)
	_shell.set_shader_parameter("damage", _damage)
	var impact: Vector4 = _shell.get_shader_parameter("impact") if _last_spot >= 0.0 else Vector4(0, 0, 1, 0)
	impact.w = _spot
	_shell.set_shader_parameter("impact", impact)
	var ring := _ring.material_override as ShaderMaterial
	ring.set_shader_parameter("strength", 0.3 + 0.5 * _damage)
	ring.set_shader_parameter("fill", _damage)
	ring.set_shader_parameter("ring", 1.0 if landed else 0.0)


## age: seconds since the burst.
func _animate_burst(age: float) -> void:
	_shell.set_shader_parameter("burst", age)
	# One flash that fades, coloured and not over the whole view.
	(_flash.material_override as ShaderMaterial).set_shader_parameter("strength", 0.9 * pow(maxf(0.0, 1.0 - age / 0.5), 2.0))
	_flash.visible = age < 0.5
	_spread(_floor_ring, 16.0, age / 1.3)
	_spread(_wave, 5.0, age / 0.7)
	_sum.scale = Vector3.ONE * (0.6 + 0.4 * ease(minf(1.0, age / 0.25), 0.3))
	_sum.modulate.a = clampf((_end + CALM - burst_at - age) / 0.4, 0.0, 1.0)
	_sum.outline_modulate.a = _sum.modulate.a * 0.9
	_orb.visible = age < 1.2


## A ring that grows and fades, x: 0..1.
func _spread(ring: MeshInstance3D, size: float, x: float) -> void:
	ring.visible = x < 1.0
	ring.scale = Vector3.ONE * lerpf(0.4, size, ease(minf(x, 1.0), 0.45))
	(ring.material_override as StandardMaterial3D).albedo_color = Color(COLOR, 0.8 * pow(maxf(0.0, 1.0 - x), 1.5))


## Autotest: both fists hammer in turns. False while there is nothing to hit.
func autoplay(hand: Hand) -> bool:
	if not landed or burst_at >= 0.0:
		return false
	var side := -1.0 if hand.side == "L" else 1.0
	hand.position = _centre + Vector3(side * 0.1, 0, _size() + 0.02 + 0.15 * cos(_clock * TAU * 3.0 + (PI if side > 0.0 else 0.0)))
	return true
