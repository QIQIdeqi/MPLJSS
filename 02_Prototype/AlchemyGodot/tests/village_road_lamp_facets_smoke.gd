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
	if scenery.layout.has("height_bands"):
		_check_high_gate(rig)
	else:
		_check_reference(rig, scenery)
	var colors: PackedColorArray = VOX.mesh("common/lantern").surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var emissive := 0
	for color in colors:
		if color.a > 0.9:
			emissive += 1
	check(emissive > 0 and emissive < colors.size(), "lantern glass and timber use different emission tags")
	quit(1 if failures else 0)


func _check_high_gate(rig) -> void:
	var layout = rig.scenery.full_layout
	var expected := {}
	for row: Dictionary in layout.layout.props:
		if row.model == "common/lantern":
			# Doorway lights are authored without separate footprints.
			expected[layout.vec(row.at)] = Vector2(row.foot[0], row.foot[1]) != Vector2.ZERO
	check(expected.size() == 12, "twelve roadside lantern anchors in High Gate")
	var sockets := 0
	var lit := 0
	for owner: Node3D in rig.scenery.riverside.pieces:
		var id: String = owner.get_meta("design")
		var part := owner.get_node_or_null(id.get_file()) as MeshInstance3D
		if part and part.mesh.has_meta("sconce"):
			var target := part.to_global(part.mesh.get_meta("sconce"))
			sockets += 1
			for lamp: OmniLight3D in rig.local_lights:
				if lamp.global_position.is_equal_approx(target):
					lit += 1
					break
		if id != "common/lantern":
			continue
		check(expected.has(owner.position) and owner.has_node("Footprint") == expected[owner.position] and part
				and part.is_visible_in_tree() and part.mesh == VOX.mesh(id), "lit post at the surveyed foot")
		expected.erase(owner.position)
		var groups: Array = rig.scenery.projected_scenery.mesh_groups.filter(func(g): return g.anchor == owner)
		if not part or groups.size() != 1:
			check(false, "a lantern has exactly one fade group")
			continue
		var opaque := part.material_override as ShaderMaterial
		check(opaque != VOX.material() and opaque.shader == VOX.OPAQUE, "the switch controls only this lamp's material")
		var fade = groups[0].group_fade
		fade.update_sightline(true, .15)
		check(part.material_override.shader == VOX.FADE
				and is_equal_approx(part.material_override.get_shader_parameter("card_opacity"), .25),
				"the post and glass fade together")
		fade.update_sightline(false, .4)
		check(part.material_override == opaque, "the lantern recovers its own opaque material")
	check(expected.is_empty(), "every roadside lantern mounted exactly once")
	check(sockets == 32 and lit == sockets, "all market light sockets are lit at their model positions")


func _check_reference(rig, scenery) -> void:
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
