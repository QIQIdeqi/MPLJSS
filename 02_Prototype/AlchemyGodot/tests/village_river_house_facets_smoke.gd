extends SceneTree

const VOX := preload("res://scripts/hd2d/voxel.gd")
const GROUP := preload("res://scripts/projected_scenery/mesh_occluder.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if ok:
		print("PASS ", message)
	else:
		failures += 1
		push_error("FAIL " + message)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = load("res://scenes/village.tscn").instantiate()
	field.save_path = "user://test_river_house_facets_%d.cfg" % OS.get_process_id()
	root.add_child(field)
	await physics_frame
	var scenery = field.village_view.world_view.scenery
	var art = scenery.voxel_village
	for id: String in ["FishingHut", "RiversideHouse", "SWCornerHouse"]:
		var root_node: Node3D = art.landmarks[id]
		var parent := root_node.get_parent()
		var model := root_node.get_child(0) as MeshInstance3D
		check(model.is_visible_in_tree() and model.mesh.has_meta("solid_cells")
				and model.get_aabb().size.z > 0.2, id + " has a visible solid shell")
		var row: Dictionary = art.full.layout.buildings.filter(func(b): return b.id == id)[0]
		var socket := preload("res://scripts/hd2d/village/landmarks.gd").anchor(row)
		check(not parent.has_node("Card") and model.global_position.is_equal_approx(parent.to_global(socket)),
				id + " has one mesh at its surveyed foot")
		var shapes: Array = model.get_meta("movement_shapes", [])
		check(shapes.size() == 1 and shapes[0].get_parent() == field.get_node("WalkBoundaries/V2Collision") and
				(id != "FishingHut" or parent.get_node_or_null("Landing") is StaticBody3D),
				id + " retains its collision footprint and access")
		var found := false
		for group: GROUP in art.projection.mesh_groups:
			if group.anchor == root_node:
				found = true
				check_fade(group, model, id)
				break
		check(found, id + " has independent group occlusion")
	check_mill(art)
	quit(1 if failures else 0)


func check_fade(group: GROUP, model: MeshInstance3D, id: String) -> void:
	var original := model.material_override
	var casting := model.cast_shadow
	var silhouette := model.get_node_or_null("Silhouette") as MeshInstance3D
	var bounds := model.get_aabb()
	var center := bounds.get_center()
	var eye := model.to_global(center + Vector3.BACK * bounds.size.z)
	var target := model.to_global(center + Vector3.FORWARD * bounds.size.z)
	var blocked := group.blocks(eye, [target])
	check(blocked, id + " intercepts a sightline through the building")
	group.group_fade.update(false, 1.0)
	group.group_fade.update(blocked, 0.05)
	var material := model.material_override as ShaderMaterial
	check(material.shader == VOX.FADE and is_equal_approx(material.get_shader_parameter("card_opacity"), 0.6),
			id + " starts fading on obstruction")
	group.group_fade.update(blocked, 0.05)
	# The fishing hut already owns a permanent silhouette. Every other
	# caster borrows a proxy for the duration of its fade.
	var shadow := silhouette if silhouette else model.get_node_or_null("StableShadow") as MeshInstance3D
	check(material.shader == VOX.FADE and is_equal_approx(material.get_shader_parameter("card_opacity"), 0.25)
			and shadow != null and shadow.is_visible_in_tree()
			and shadow.mesh == model.mesh.get_meta(&"shadow_shell", model.mesh)
			and shadow.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY,
			id + " keeps the original shadow during occlusion")
	group.group_fade.update(false, 0.10)
	check(material.shader == VOX.FADE and is_equal_approx(material.get_shader_parameter("card_opacity"), 0.70),
			id + " recovers smoothly")
	group.group_fade.update(false, 0.10)
	check(model.material_override == original and model.cast_shadow == casting
			and shadow != null and shadow.visible == (silhouette != null)
			and (not silhouette or not model.has_node("StableShadow")),
			id + " restores solid rendering")


func check_mill(art) -> void:
	var wheel := art.full.get_node("Watermill/WatermillFacets/Waterwheel/AxlePlane/Rotor/WheelCarpentry/rotor") as MeshInstance3D
	var support := art.landmarks["Watermill"].get_node("mill_mount") as MeshInstance3D
	var building := art.landmarks["Watermill"].get_node("mill") as MeshInstance3D
	var rim := wheel.global_position + support.global_basis.x.normalized() * 0.35
	var outward := support.global_basis.z.normalized()
	art.projection.update(rim + outward * 0.3, rim - outward * 0.12 - Vector3.UP * (0.7 * 0.84), 0.7, 0.5)
	for part: MeshInstance3D in [wheel, support, building]:
		var material := part.material_override as ShaderMaterial
		check(material.shader == VOX.FADE and is_equal_approx(material.get_shader_parameter("card_opacity"), 0.25),
				"mill group fades together including " + str(part.name))
	var eye := rim + Vector3.UP * 5.0
	var clear := rim + Vector3.UP * 4.0
	art.projection.update(eye, clear, 0.7, 0.15)
	for part: MeshInstance3D in [wheel, support, building]:
		check(part.material_override.shader == VOX.FADE
				and is_equal_approx(part.material_override.get_shader_parameter("card_opacity"), 0.25),
				"a short gap does not flicker the mill " + str(part.name))
	art.projection.update(eye, clear, 0.7, 0.21)
	check(building.material_override == VOX.material() and support.material_override == VOX.material()
			and wheel.material_override == VOX.material(), "mill and wheel restore together")
