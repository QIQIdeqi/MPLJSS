extends SubViewport

# The reflection pass sees only riverside artwork. The water cannot sample itself.
const REFLECTION_LAYER := 1 << 17
const MIRROR := Vector3(1, -1, 1)
const WATER_Y := -0.13

var source_camera: Camera3D
var mirror_camera := Camera3D.new()
var capture_light := Environment.new()
var river_material := ShaderMaterial.new()
var wharf: Vector3

func setup(layout: Node3D, river: MeshInstance3D, camera: Camera3D) -> void:
	source_camera = camera
	wharf = layout.get_node("FishingHut").global_position
	world_3d = layout.get_world_3d()
	transparent_bg = true
	positional_shadow_atlas_size = 0
	canvas_cull_mask = 0
	gui_disable_input = true
	capture_light.background_mode = Environment.BG_COLOR
	capture_light.background_color = Color.BLACK
	capture_light.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	mirror_camera.environment = capture_light
	mirror_camera.cull_mask = REFLECTION_LAYER
	add_child(mirror_camera)
	mirror_camera.current = true

	var dock_groups := []
	for group_name in ["FishingHut", "FishingBankGarden", "FishingBankRocks", "Watermill", "RiversideHouse"]:
		var group := layout.get_node_or_null(NodePath(group_name))
		if group != null:
			dock_groups.append(group)
	for item: GeometryInstance3D in layout.find_children("*", "GeometryInstance3D", true, false):
		if item.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY or item.name == &"ContactShadow":
			continue
		var bank_object: bool = dock_groups.any(func(group: Node): return group.is_ancestor_of(item))
		if not bank_object:
			var center := item.to_global(item.get_aabb().get_center())
			var part := String(item.name)
			var bridge_part := part.begins_with("Handrail") or part.begins_with("TreadJoint") or part == "SouthBridge"
			bridge_part = bridge_part or String(item.get_parent().name).begins_with("BridgePost")
			if center.distance_squared_to(wharf) > 31.0 or not (item is Sprite3D or item.get_parent().has_meta("projected_world_card") or bridge_part):
				continue
		item.layers |= REFLECTION_LAYER
	for light: Light3D in layout.get_parent().get_parent().find_children("*", "Light3D", true, false):
		light.layers |= REFLECTION_LAYER

	river_material.shader = preload("res://shaders/village_v2_reflecting_water.gdshader")
	river_material.set_shader_parameter("bank_reflection", get_texture())
	river.material_override = river_material
	process_priority = 10
	_process(0.0)

func _process(_delta: float) -> void:
	if source_camera == null:
		return
	# The opposite shore is outside both playable lenses at this distance.
	var nearby := source_camera.global_position.distance_squared_to(wharf) < 16.0 * 16.0
	render_target_update_mode = SubViewport.UPDATE_ALWAYS if nearby else SubViewport.UPDATE_DISABLED
	river_material.set_shader_parameter("near_dock", nearby)
	if not nearby:
		return
	var view_size := source_camera.get_viewport().get_visible_rect().size
	size = Vector2i((view_size * minf(0.375, 640.0 / maxf(1.0, view_size.x))).round()).max(Vector2i(2,2))
	var main := source_camera.global_transform
	var eye := main.origin * MIRROR + Vector3.UP * (2.0 * WATER_Y)
	# Reflect position and view direction. Flipping local up retains a right-handed
	# camera; the water shader compensates in screen Y at the point of reflection.
	mirror_camera.global_transform = Transform3D(Basis(main.basis.x * MIRROR,
		-main.basis.y * MIRROR, main.basis.z * MIRROR), eye)
	mirror_camera.fov = source_camera.fov
	mirror_camera.keep_aspect = source_camera.keep_aspect
	mirror_camera.near = source_camera.near
	mirror_camera.far = source_camera.far
	var lighting := world_3d.environment
	capture_light.ambient_light_color = lighting.ambient_light_color
	capture_light.ambient_light_energy = lighting.ambient_light_energy
