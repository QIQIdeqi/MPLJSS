extends SceneTree

const VIEW := preload("res://scripts/hd_village_view.gd")
const GROUP := preload("res://scripts/projected_scenery/mesh_occluder.gd")

var failures := 0

func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS ", msg)
	else:
		failures += 1
		printerr("FAIL ", msg)

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene := load("res://scenes/village.tscn") as PackedScene
	var village := scene.instantiate()
	root.add_child(village)
	await process_frame
	await process_frame

	if village.village_view == null:
		village.village_view = VIEW.new()
		village.add_child(village.village_view)
		village.village_view.attach(village)
	village.village_view.set_process(false)
	var hd: Node3D = village.village_view.world_view
	if hd.scenery.full_layout.layout.has("height_bands"):
		_check_high_gate(hd)
	else:
		_check_reference(hd, village)
	_check_facing(hd, village)
	village.queue_free()
	await process_frame
	await process_frame
	print("HOUSE3D_OCCLUSION_SMOKE_DONE failures=", failures)
	quit(0 if failures == 0 else 1)


func _check_high_gate(hd) -> void:
	var art = hd.scenery.voxel_village
	for id in ["SouthEast1", "SouthEast2", "SouthEast3", "NorthHut"]:
		var anchor := art.landmarks.get(id) as Node3D
		if not anchor:
			_check(false, "missing house " + id)
			continue
		var groups: Array = art.projection.mesh_groups.filter(func(g): return g.anchor == anchor)
		var card := anchor.get_parent().get_node_or_null("Card") as Sprite3D
		_check(anchor.global_position.is_equal_approx(hd.mapping.anchors[id])
				and anchor.get_parent().has_node("Footprint") and card and not card.is_visible_in_tree(),
				id + " has one exterior at the playable footprint")
		var model := anchor.get_child(0) as MeshInstance3D
		if groups.size() != 1 or not model or not model.is_visible_in_tree():
			_check(false, id + " has one visible voxel group")
			continue
		var group: GROUP = groups[0]
		var bounds := model.get_aabb()
		var mid := bounds.get_center()
		var eye := model.to_global(mid + Vector3.BACK * bounds.size.z * 2.0)
		var front := model.to_global(mid + Vector3.BACK * bounds.size.z)
		var behind := model.to_global(mid - Vector3.BACK * bounds.size.z)
		_check(group.has_voxels() and not group.blocks(eye, [front]) and group.blocks(eye, [behind]),
				id + " blocks the far side but not the road in front")
		var fade = group.group_fade
		fade.update(false, 0.0, true)
		var original := model.material_override
		fade.update_sightline(true, .15)
		var shadow := model.get_node_or_null("StableShadow") as MeshInstance3D
		if not shadow:
			shadow = model.get_node_or_null("Silhouette") as MeshInstance3D
		_check(shadow and shadow.is_visible_in_tree() and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				and model.material_override != original and is_equal_approx(fade.coverage, .25),
				id + " keeps its solid shadow when the house fades")
		for frame in 6:
			fade.update_sightline(false, 1.0 / 60.0)
		_check(is_equal_approx(fade.coverage, .25), id + " stays faded through a short gap")
		for frame in 20:
			fade.update_sightline(false, 1.0 / 60.0)
		_check(is_equal_approx(fade.coverage, 1.0) and model.material_override == original,
				id + " restores its weather material after continuous clearance")


func _check_reference(hd, village) -> void:
	var house: HdVillageHouse3D = hd.get_node_or_null("GreyfordV2/FullVillage/SouthEast1/House3D")
	_check(house != null, "SouthEast1 native house exists")
	if not house:
		return
	_check(house.get_node_or_null("Body") != null, "Body child exists")
	_check(house.get_node_or_null("Eave") == null, "Porch awning disabled on plain rural house")
	_check(house.get_node_or_null("EaveContactShadow") == null, "EaveContactShadow skipped when awning disabled")
	_check(house.get_node_or_null("Base") != null, "Base child exists")
	_check(house.get_node_or_null("ShadowProxy") != null, "ShadowProxy child exists")
	_check(house.body_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Body cast_shadow OFF")
	_check(house.base_mesh.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Base cast_shadow OFF")
	_check(house.shadow_proxy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, "ShadowProxy SHADOWS_ONLY")
	_check(house.part_boxes.size() == 2, "No residual Eave occlusion box when awning disabled")

	var cam: Camera3D = hd.camera
	var body_h: float = 0.73 * hd.walker_card.scale.y
	var front: Vector3 = house.global_position + Vector3(0, 0, 1.35)
	var behind: Vector3 = house.to_global(Vector3(0, 0, -0.45)) + Vector3(0, 0, -1.20)

	# 1. Road in front of SouthEast1: building is behind player -> no occlusion
	village.player.position = hd.mapping.to_pixel(front)
	hd.update_view(0.0)
	_check(not house.is_occluding_target(cam.global_position, hd.walker_card.global_position, body_h),
		"Southwest road in front of SouthEast1 does not trigger occlusion")
	_check(is_equal_approx(house.current_opacity, 1.0), "Opacity stays 1.0 in front of SouthEast1")

	# 2. Behind SouthEast1 -> occluding, converges to 0.25
	village.player.position = hd.mapping.to_pixel(behind)
	hd.update_view(0.0)
	_check(house.is_occluding_target(cam.global_position, hd.walker_card.global_position, body_h),
		"Behind SouthEast1 triggers occlusion")
	for _i in 30:
		hd.update_view(0.05)
	_check(absf(house.current_opacity - 0.25) < 0.01, "Opacity converges to 0.25 behind house")
	for part: MeshInstance3D in [house.body_mesh, house.base_mesh]:
		var op: float = float(part.get_instance_shader_parameter("card_opacity"))
		_check(absf(op - 0.25) < 0.01, "%s card_opacity synced to 0.25" % part.name)

	# 3. Finite segment check: house behind target along ray should NOT hit
	var feet_front := front
	var eye_front := feet_front + Vector3(0.0, 1.2, 2.5)
	_check(not house.is_occluding_target(eye_front, feet_front, body_h),
		"Finite segment does not hit house behind target")

	# 4. Leave occlusion zone -> recovers smoothly to 1.0
	village.player.position = hd.mapping.to_pixel(front)
	for _i in 40:
		hd.update_view(0.05)
	_check(absf(house.current_opacity - 1.0) < 0.01, "Opacity recovers to 1.0 after leaving")

	# 5. Verify all 4 SouthHomes 3D houses aligned to approved schematic layout
	var expected_houses := ["SouthEast1", "SouthEast2", "SouthEast3", "NorthHut"]
	for hname: String in expected_houses:
		var hnode: HdVillageHouse3D = hd.get_node_or_null("GreyfordV2/FullVillage/" + hname + "/House3D")
		_check(hnode != null, hname + " exists")
		if hnode != null:
			_check(hnode.global_position.is_equal_approx(hd.mapping.anchors[hname]), hname + " uses the reference front doorstep")
			_check(hnode.house_material in hd.scenery.snowy_materials, hname + " is bound to the production snow cycle")
			_check(hnode.get_parent().get_node_or_null("Card") == null, hname + " has one exterior")
			_check(hnode.shadow_proxy.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY, hname + " ShadowProxy SHADOWS_ONLY")
			_check(hnode.eave_mesh == null and hnode.eave_contact_shadow == null, hname + " plain rural house has no awning/shadow")
			var base_aabb: AABB = hnode.part_boxes[1]["aabb"]
			_check(base_aabb.size.y > 0.15 and base_aabb.size.y < 0.85, hname + " rotated stone base grounded cleanly: " + str(snappedf(base_aabb.size.y, 0.01)))


func _check_facing(hd, village) -> void:
	# NPC facing hysteresis follows the villager on the V2 plaza.
	var npc: Vector2 = village.town_dialogue_at(&"V02").location
	village.player.position = npc + Vector2.LEFT * 40.0
	hd.update_view(0.0)
	var v_card: Sprite3D = hd.town_markers[&"V02"]
	_check(v_card.flip_h == true, "Villager faces left when player stands west within R")
	village.player.position = npc + Vector2.RIGHT * 40.0
	hd.update_view(0.0)
	_check(v_card.flip_h == false, "Villager faces right when player stands east within R")
