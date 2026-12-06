extends SceneTree
const LAMP := preload("res://scripts/village_v2_road_lamp.gd")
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
	var lamps: Array[Node3D] = []
	for model in rig.scenery.full_layout.landmark_facets:
		if model is LAMP:
			lamps.append(model)
	if lamps.is_empty():
		quit(2)
		return
	check(lamps.size() == 7, "all seven decorative roadside fixtures use authored meshes")
	var known := 0
	for idx in lamps.size():
		var lamp = lamps[idx]
		check(not lamp.original_card.visible and lamp.position.is_equal_approx(lamp.original_card.position),
				"road lamp %d replaces the card at its exact foot" % idx)
		if idx % 2 == 0:
			var target: Vector3 = lamp.original_card.global_position + Vector3.UP * 0.63
			for light: OmniLight3D in rig.local_lights:
				if light.global_position.is_equal_approx(target):
					known += 1
		var names := {}
		for layer: Dictionary in lamp.layers:
			names[layer.node.name] = layer
		var depth: AABB = names.LanternGlassLeft.node.get_aabb()
		check(depth.size.z > 0.02 and names.LanternGlassRight.node.get_aabb().size.z > 0.02,
				"road lamp %d has planar glass sides at different depths" % idx)
		check(names.PostLeft.normal.dot(names.PostRight.normal) < 0.95,
				"road lamp %d keeps a straight split corner down the post" % idx)
		check(not lamp.structure_ink.get_shader_parameter("emits_glass") and
				lamp.panes_ink.get_shader_parameter("emits_glass") and
				names.LanternGlassLeft.node.material_override == lamp.panes_ink and
				names.PostRight.node.material_override == lamp.structure_ink,
				"road lamp %d only the colored panes emit light" % idx)
		lamp.object_fade.update(true, 1.0)
		check(is_equal_approx(lamp.structure_ink.get_shader_parameter("card_opacity"), 0.25) and
				is_equal_approx(lamp.panes_ink.get_shader_parameter("card_opacity"), 0.25),
				"road lamp %d shades stone, timber and glass as one object" % idx)
	check(known == 4, "the four original roadside light anchors stay exactly in place")
	quit(1 if failures else 0)
