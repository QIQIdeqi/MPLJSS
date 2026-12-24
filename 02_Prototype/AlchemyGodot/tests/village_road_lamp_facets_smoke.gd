extends SceneTree
const VOX := preload("res://scripts/hd2d/voxel.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = load("res://scenes/village.tscn").instantiate()
	field.save_path = "user://road_lamp_test_%d.cfg" % OS.get_process_id()
	root.add_child(field)
	await process_frame
	var rig = field.village_view.world_view
	var scenery: Node3D = rig.scenery.full_layout
	var lamps: Array[Sprite3D] = []
	for card: Sprite3D in scenery.find_children("*", "Sprite3D", true, false):
		if card.get_meta(&"village_art_role", "") == "RoadLamp":
			lamps.append(card)
	check(lamps.size() == 7, "all seven roadside fixtures retain their surveyed anchors")
	var known := 0
	var matched := 0
	for group in rig.scenery.projected_scenery.mesh_groups:
		var model := group.anchor.get_node_or_null("lantern") as MeshInstance3D
		if model == null or not model.is_visible_in_tree():
			continue
		var found := false
		for i in lamps.size():
			var lamp := lamps[i]
			if not lamp.global_position.is_equal_approx(model.global_position):
				continue
			found = not lamp.is_visible_in_tree()
			if i % 2 == 0:
				var target := lamp.global_position + Vector3.UP * 0.63
				for light: OmniLight3D in rig.local_lights:
					if light.global_position.is_equal_approx(target):
						known += 1
			break
		check(found, "a single lantern replaces its marker at the same foot")
		group.group_fade.update(true, 1.0)
		var material := model.material_override as ShaderMaterial
		check(material.shader == VOX.FADE and is_equal_approx(material.get_shader_parameter("card_opacity"), 0.25),
				"the post and glass fade as a single object")
		group.group_fade.update(false, 1.0)
		check(model.material_override == VOX.material(), "the lantern recovers its opaque material")
		matched += 1
	check(matched == 7 and known == 4, "seven lanterns share the four original light anchors")
	var colors: PackedColorArray = VOX.mesh("common/lantern").surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var emissive := 0
	for color in colors:
		if color.a > 0.9:
			emissive += 1
	check(emissive > 0 and emissive < colors.size(), "lantern glass and timber use different emission tags")
	quit(1 if failures else 0)
