extends CanvasLayer

const BINDINGS := preload("res://scripts/settings/controls.gd")

const WORLD := preload("res://scripts/hd_village.gd")
const MASK_SHADER := preload("res://scripts/cottage_mask.gdshader")

var world_view: WORLD
var village: Node2D
var mask: ColorRect
var mask_material: ShaderMaterial
var coordinates: Label
var reference_view: Transform3D
var reference_size: Vector2
var reference_focal_px: float
var last_foot_position := Vector3.INF

# Synchronous callers (including F6) and covered transitions share the same
# scene recipe. Only the latter may yield; the field owns the suspended view.
func attach(source: Node2D) -> void:
	_install_view(source)
	var boundary := village.get_node("WalkBoundaries/RoadAndRiverbank")
	world_view.setup(village.player, boundary.get_meta("outdoor_road"), village.cottage, village)
	_finish_view()


func attach_sliced(source: Node2D) -> bool:
	if not source._village_staging():
		return false
	var started := Time.get_ticks_usec()
	_install_view(source)
	world_view.prepare_site(village.player, village.cottage, village)
	if not world_view.scenery.full_layout:
		await world_view.scenery.build_sliced(get_tree())
		if not source._village_staging():
			return false
	for step in world_view.setup_steps():
		if Time.get_ticks_usec() - started >= WORLD.V2_SCENERY.SLICE_USEC:
			await get_tree().process_frame
			if not is_inside_tree() or is_queued_for_deletion() or not source._village_staging():
				return false
			started = Time.get_ticks_usec()
		step.call()
	_finish_view()
	return true


func _install_view(source: Node2D) -> void:
	village = source
	layer = -1
	var container := preload("res://scripts/hd2d/world_frame.gd").new()
	container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.stretch = true
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(container)
	var viewport := SubViewport.new()
	viewport.own_world_3d = true
	viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	viewport.handle_input_locally = false
	container.install(viewport)
	world_view = WORLD.new()
	viewport.add_child(world_view)


func _finish_view() -> void:
	preload("res://scripts/hd2d/town_hud.gd").install(village, world_view)
	coordinates = village.get_node("Interface/WorldCoordinates")
	coordinates.hide()
	var layout := world_view.mapping.layout
	reference_size = Vector2(layout.reference_size[0], layout.reference_size[1])
	var eye := WORLD.V2_GAMEPLAY.vec(layout.camera.position)
	var target := WORLD.V2_GAMEPLAY.vec(layout.camera.target)
	reference_view = Transform3D(Basis.IDENTITY, eye).looking_at(target).inverse()
	reference_focal_px = reference_size.y * 0.5 / tan(deg_to_rad(float(layout.camera.fov)) * 0.5)
	update_coordinates()
	mask = ColorRect.new()
	mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mask_material = ShaderMaterial.new()
	mask_material.shader = MASK_SHADER
	mask.material = mask_material
	mask.hide()
	add_child(mask)
	village.get_node("Backdrop").hide()
	village.get_node("Actors/Lilita/Art").hide()

func _process(delta: float) -> void:
	if world_view == null:
		return
	world_view.update_view(delta)
	if village.has_method("refresh_town_quest_direction"):
		village.refresh_town_quest_direction()
	update_coordinates()
	if village.has_method("refresh_town_interaction_prompt"):
		village.refresh_town_interaction_prompt()
	mask.visible = village.cottage.interior_t > 0.0
	if not mask.visible:
		world_view.weather.update_cottage_shelter(PackedVector2Array(), 0.0)
		return
	var hull := world_view.cottage_art.project_hull(world_view.camera)
	var canvas := world_view.get_viewport().get_visible_rect().size
	world_view.weather.update_cottage_shelter(hull, village.cottage.interior_t, canvas)
	mask_material.set_shader_parameter("hull", hull)
	mask_material.set_shader_parameter("hull_size", hull.size())
	mask_material.set_shader_parameter("viewport_size", canvas)
	mask_material.set_shader_parameter("mask_alpha", village.cottage.mask_alpha())
	update_walker_mask()

func update_coordinates() -> void:
	var foot := world_view.walker_card.global_position
	if not coordinates.visible or foot == last_foot_position:
		return
	last_foot_position = foot
	# Project into the fixed art reference, independent of the gameplay camera and window.
	var point := reference_view * foot
	var image_position := "原图范围外"
	if village.village_layout.layout.has("reference_projection"):
		var spec:Dictionary=village.village_layout.layout.reference_projection
		var pixel:=Vector2i(roundi(spec.origin[0]+foot.x*spec.pixels_per_meter[0]),roundi(spec.origin[1]+foot.z*spec.pixels_per_meter[1]))
		image_position="原图 px  %s" % pixel
		if not Rect2i(Vector2i.ZERO,Vector2i(reference_size)).has_point(pixel):image_position+=" · 图外"
	elif point.z < 0.0:
		var pixel := Vector2i((reference_size * 0.5 + Vector2(point.x, -point.y) * (reference_focal_px / -point.z)).round())
		image_position = "原图 px  %s" % pixel
		if not Rect2i(Vector2i.ZERO, Vector2i(reference_size)).has_point(pixel):
			image_position += " · 图外"
	coordinates.text = "莉莉塔脚下  ·  F3\nX %.2f   Z %.2f   Y %.2f\n%s" % [foot.x, foot.z, foot.y, image_position]

func update_walker_mask() -> void:
	var walker := world_view.walker_card
	var preserve: bool = village.cottage.transitioning() and walker.texture != null
	mask_material.set_shader_parameter("preserve_walker", preserve)
	if not preserve:
		return
	var region := walker.region_rect
	var top_left := walker.offset - region.size * 0.5
	top_left.y += region.size.y
	var a := screen_homogeneous(walker, top_left)
	var b := screen_homogeneous(walker, top_left + Vector2(region.size.x, 0))
	var c := screen_homogeneous(walker, top_left - Vector2(0, region.size.y))
	# Camera-space depth supplies the perspective divide for the sprite plane.
	mask_material.set_shader_parameter("screen_to_walker", Basis(b - a, c - a, a).inverse())
	mask_material.set_shader_parameter("walker_texture", walker.texture)
	mask_material.set_shader_parameter("walker_region", Vector4(region.position.x, region.position.y, region.size.x, region.size.y))
	mask_material.set_shader_parameter("walker_flip_h", walker.flip_h)

func screen_homogeneous(walker: Sprite3D, pixel: Vector2) -> Vector3:
	var camera := world_view.camera
	var world_point := walker.to_global(Vector3(pixel.x, pixel.y, 0.0) * walker.pixel_size)
	var screen := camera.unproject_position(world_point)
	var depth := -camera.to_local(world_point).z
	return Vector3(screen.x * depth, screen.y * depth, depth)

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or village.town_panel.visible:
		return
	match event.physical_keycode:
		KEY_F3 when OS.has_feature("editor"):
			coordinates.visible = not coordinates.visible
			update_coordinates()
		KEY_T when OS.has_feature("editor"):
			world_view.preview_next_time()
		KEY_P when OS.has_feature("editor"):
			world_view.toggle_facet_sample()
		KEY_Y when OS.has_feature("editor"):
			world_view.preview_next_weather()
		_ when BINDINGS.pressed(event, "view_angle"):
			if village.cottage.active_building_id.is_empty():
				world_view.street_view = not world_view.street_view
		_:
			return
	get_viewport().set_input_as_handled()
