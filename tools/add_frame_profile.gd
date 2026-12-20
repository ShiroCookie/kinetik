extends SceneTree
## Adds the Steam Frame controller profile to the OpenXR action map by
## copying the Valve Index bindings and keeping the paths the Frame has.
## Run: godot --headless -s tools/add_frame_profile.gd

const MAP := "res://openxr_action_map.tres"
const FRAME := "/interaction_profiles/valve/frame_controller_valve"
const INDEX := "/interaction_profiles/valve/index_controller"

# Inputs the Frame controller offers (from Godot's openxr_valve_controller_extension.cpp).
const BOTH := ["input/grip/pose", "input/aim/pose", "input/system/click", "input/system/touch",
	"input/trigger/value", "input/trigger/touch", "input/trigger/click",
	"input/squeeze/value", "input/squeeze/touch", "input/squeeze/click",
	"input/thumbstick", "input/thumbstick/click", "input/thumbstick/touch", "output/haptic"]
const RIGHT_ONLY := ["input/a/click", "input/a/touch", "input/b/click", "input/b/touch", "input/menu/click", "input/menu/touch"]
const LEFT_ONLY := ["input/view/click", "input/view/touch"]


func _init() -> void:
	var map: OpenXRActionMap = load(MAP)
	for p in map.interaction_profiles:
		if p.interaction_profile_path == FRAME:
			print("Frame-Profil ist schon vorhanden")
			quit()
			return
	var index: OpenXRInteractionProfile
	for p in map.interaction_profiles:
		if p.interaction_profile_path == INDEX:
			index = p
	var frame := OpenXRInteractionProfile.new()
	frame.interaction_profile_path = FRAME
	var valid := {}
	for side in ["left", "right"]:
		for s in BOTH:
			valid["/user/hand/%s/%s" % [side, s]] = true
	for s in RIGHT_ONLY:
		valid["/user/hand/right/" + s] = true
	for s in LEFT_ONLY:
		valid["/user/hand/left/" + s] = true
	var bindings: Array[OpenXRIPBinding] = []
	for b in index.bindings:
		var path: String = b.binding_path.replace("/input/squeeze/force", "/input/squeeze/value")
		# Index has A/B on both hands; on the Frame the left hand has the view button instead.
		if path.begins_with("/user/hand/left/input/a/") or path.begins_with("/user/hand/left/input/b/"):
			continue
		if not valid.has(path):
			print("übersprungen: ", path)
			continue
		var nb := OpenXRIPBinding.new()
		nb.action = b.action
		nb.binding_path = path
		bindings.append(nb)
	frame.bindings = bindings
	map.add_interaction_profile(frame)
	var err := ResourceSaver.save(map, MAP)
	print("Frame-Profil mit %d Bindungen gespeichert (Fehlercode %d)" % [bindings.size(), err])
	quit()
