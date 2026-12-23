class_name Skins
## Everything about looks the player can choose: gloves, orbs and obstacles.
##
## Adding a new one:
##  glove or orb: a model models/glove_<id>.obj or models/orb_<id>.obj (see
##                tools/make_models.py, any 3D program works too) plus a line
##                below. The material names in the file refer to FINISH.
##  obstacle:     a line below plus a _build_<id>() function in obstacle.gd.

const GLOVES := {
	"armor": "Neon-Rüstung",
	"boxing": "Boxhandschuh",
	"mma": "MMA-Handschuh",
	"wraps": "Bandagen",
}
const ORBS := {
	"core": "Energiekern",
	"pad": "Schlagpolster",
}
const OBSTACLES := {
	"gate": "Neon-Tor",
	"laser": "Lasergitter",
	"pose": "Posen-Wand",
}

## Surfaces. team: share of the hand's colour (blue or orange) in the colour.
const FINISH := {
	"leather": {"color": "000000", "team": 0.88, "gloss": 0.62},
	"cloth": {"color": "2a2f3a", "team": 0.86, "gloss": 0.0, "rim": 0.25},
	"dark": {"color": "232a3c", "team": 0.0, "gloss": 0.35},
	"strap": {"color": "c9d0de", "team": 0.0, "gloss": 0.3},
	"skin": {"color": "39415a", "team": 0.0, "gloss": 0.2},
	"rubber": {"color": "1c2130", "team": 0.0, "gloss": 0.5},
	"metal": {"color": "000000", "team": 0.92, "gloss": 0.75, "metal": 0.5},
	"metal2": {"color": "4d5875", "team": 0.0, "gloss": 0.75, "metal": 0.7},
	"mark": {"color": "f4f7ff", "team": 0.0, "glow": 0.95},
	"glow": {"color": "ffffff", "team": 0.85, "glow": 1.5},
}

## The current choice, set by Settings.apply_look().
static var glove := "armor"
static var orb := "core"
static var obstacle := "gate"

static var _gear: Shader = preload("res://shaders/gear.gdshader")
static var _plasma: Shader = preload("res://shaders/plasma.gdshader")
static var _materials := {}


## The material for one surface. Shared by everything of the same colour and
## group: gloves have their own group, because they glow with the combo.
static func finish(id: String, team := Color.WHITE, group := "") -> ShaderMaterial:
	var key := "%s %s %s" % [id, team.to_html(), group]
	if not _materials.has(key):
		var m := ShaderMaterial.new()
		if id == "core":
			m.shader = _plasma
			m.set_shader_parameter("color", team)
		else:
			var f: Dictionary = FINISH[id]
			m.shader = _gear
			m.set_shader_parameter("color", Color(f["color"]).lerp(team, f["team"]))
			for p: String in ["gloss", "metal", "glow", "rim"]:
				if f.has(p):
					m.set_shader_parameter(p, f[p])
		_materials[key] = m
	return _materials[key]


## Every model stays loaded. Otherwise it is thrown away with the last orb and
## read again for the next one, which takes 9 ms: a visible hitch.
static var _models := {}


static func _model(id: String) -> Mesh:
	if not _models.has(id):
		_models[id] = load("res://models/%s.obj" % id)
	return _models[id]


## Loads what the chosen look needs before a song starts.
static func warm_up() -> void:
	for id: String in ["orb_" + orb, "glove_" + glove]:
		_model(id)
	# One of each, so that materials and shaders are ready as well.
	for team: Color in [Fx.LEFT, Fx.RIGHT]:
		model("orb_" + orb, team).free()
		guide(team).free()
		Fx.halo(team, 1.0).free()


## A model with its materials, see finish().
static func model(id: String, team: Color, group := "") -> MeshInstance3D:
	var mesh := _model(id)
	var mi := Fx.mesh(mesh, null)
	for i in mesh.get_surface_count():
		mi.set_surface_override_material(i, finish(mesh.surface_get_name(i), team, group))
	return mi


## A box in one of the finishes.
static func box(size: Vector3, id: String, pos: Vector3, team := Color.WHITE) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return Fx.mesh(b, finish(id, team), pos)


static var _cone: CylinderMesh
static var _ring: TorusMesh


## One piece of the trail that shows the way of the fist into an orb. It points
## to -Z, into the orb.
static func guide(team: Color) -> MeshInstance3D:
	if orb == "pad":
		if _cone == null:
			_cone = CylinderMesh.new()
			_cone.top_radius = 0.0
			_cone.bottom_radius = 0.034
			_cone.height = 0.055
			_cone.radial_segments = 14
			_cone.rings = 1
		var mi := Fx.mesh(_cone, finish("mark"))
		mi.rotation_degrees.x = -90
		return mi
	if _ring == null:
		_ring = TorusMesh.new()
		_ring.inner_radius = 0.056
		_ring.outer_radius = 0.067
		_ring.rings = 24
		_ring.ring_segments = 6
	var mi := Fx.mesh(_ring, finish("glow", team))
	mi.rotation_degrees.x = 90
	return mi
