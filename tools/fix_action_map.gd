extends SceneTree
## Removes bindings that make runtimes reject whole controller profiles:
## grip_surface/pose (palm pose) is only valid with OpenXR 1.1 or
## XR_EXT_palm_pose. If a runtime lacks it, xrSuggestInteractionProfileBindings
## fails for the entire profile and no controller gets any input.
## Run: godot --headless -s tools/fix_action_map.gd

const MAP := "res://openxr_action_map.tres"


func _init() -> void:
	var map: OpenXRActionMap = load(MAP)
	var removed := 0
	for p in map.interaction_profiles:
		var keep: Array[OpenXRIPBinding] = []
		for b in p.bindings:
			if b.binding_path.contains("/input/grip_surface/") or b.action.resource_name == "palm_pose":
				removed += 1
			else:
				keep.append(b)
		p.bindings = keep
	# Steam Frame: the system button belongs to SteamVR; use Menu (right)
	# and View (left) for the game's menu/pause action instead.
	for p in map.interaction_profiles:
		if p.interaction_profile_path != "/interaction_profiles/valve/frame_controller_valve":
			continue
		for b in p.bindings:
			if b.action.resource_name == "menu_button" and b.binding_path.ends_with("/input/system/click"):
				b.binding_path = b.binding_path.replace("/input/system/click",
					"/input/view/click" if b.binding_path.begins_with("/user/hand/left") else "/input/menu/click")
	for set in map.action_sets:
		for a in set.actions.duplicate():
			if a.resource_name == "palm_pose":
				set.remove_action(a)
	var err := ResourceSaver.save(map, MAP)
	print("%d Bindungen entfernt, gespeichert (Fehlercode %d)" % [removed, err])
	quit()
