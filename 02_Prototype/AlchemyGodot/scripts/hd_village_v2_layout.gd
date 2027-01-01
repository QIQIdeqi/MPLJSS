extends "res://scripts/village_v2_geometry.gd"

## Playable village scenery, in the same world coordinates as the art reference.
## The field owns the player, camera, weather, and all gameplay state.
const FULL_LAYOUT := preload("res://scripts/hd2d/village/high_gate_full.gd")
const SCENERY_PROJECTION := preload("res://scripts/hd2d/village/high_gate_projection.gd")
const GROUND_SNOW := preload("res://shaders/village_v2_ground_snow.gdshader")
const VOXEL_VILLAGE := preload("res://scripts/hd2d/village/scenery.gd")

# Soft CPU target shared by off-tree construction and in-tree binding.
# A single atomic mesh/collision operation may take longer on slower PCs.
const SLICE_USEC := 4500

var authored_plan:Dictionary={}
var full_layout: FULL_LAYOUT
var snow_surface := ShaderMaterial.new()
var snow_receivers: Array[MeshInstance3D] = []
var snow_cover := 0.0
var riverside_facets: Dictionary = {}
var projected_scenery := SCENERY_PROJECTION.new()
var grass_surface := preload("res://scripts/village_v2_grass_surface.gd").new()
const GRASS_FIELD := preload("res://scripts/interactive_grass_field.gd")
var interactive_grass: GRASS_FIELD
var voxel_village: VOXEL_VILLAGE
var riverside_art := preload("res://scripts/hd2d/village/riverside.gd").new()
var riverside := preload("res://scripts/hd2d/village/riverside_layout.gd").new()


func build(retire: Semaphore = null) -> void:
	_begin_layout()
	if full_layout.assemble(self, retire):
		_finish_layout()


# Cold loads use the same recipe as a prepared book, but avoid dispatching
# one texture readback per frame from a new worker while the player waits.
func build_sliced(tree: SceneTree) -> void:
	_begin_layout()
	var start := Time.get_ticks_usec()
	for step in full_layout.assembly_steps(self):
		step.call()
		if Time.get_ticks_usec() - start >= SLICE_USEC:
			await tree.process_frame
			start = Time.get_ticks_usec()
	_finish_layout()


func _begin_layout() -> void:
	full_layout = FULL_LAYOUT.new()
	full_layout.authored_plan=authored_plan
	full_layout.name = "FullVillage"
	add_child(full_layout)


func _finish_layout() -> void:
	riverside.build(full_layout)
	var cottage_footprint := full_layout.get_node("Alchemy/Footprint") as StaticBody3D
	cottage_footprint.collision_layer = 0
	cottage_footprint.collision_mask = 0
	_yard_prop("Granary","Crates",Vector3(-1.44,0,.19),.42,-22)
	_yard_prop("Granary","Barrel",Vector3(-1.64,0,-.13),.34,0)
	_yard_prop("Smithy","Barrel",Vector3(-1.20,0,-.48),.39,0)
	_yard_prop("EastHouse","Bench",Vector3(-.85,0,-.13),.40,-25)




func _yard_prop(yard: String, kind: String, at: Vector3, height: float, yaw: float) -> void:
	var group := full_layout.get_node(yard)
	var prop := Node3D.new()
	prop.name = kind + "3D"
	prop.rotation_degrees.y = yaw
	group.add_child(prop)
	prop.position = at
	var footprint := Vector3(0.55, height, 0.22) if kind == "Bench" else Vector3(height, height, height)
	_solid(prop, "YardPropBody", Vector3.UP * height * 0.5, footprint)


func build_native_landmark(group: Node3D, row: Dictionary) -> bool:
	# Keep the original rotating wheel and bearing as anchors for the voxel mill.
	if row.id != "Watermill":
		return false
	var mill := preload("res://scripts/village_v2_watermill.gd").new()
	mill.name = "WatermillFacets"
	group.rotation_degrees.y=float(row.get("yaw",0))
	group.add_child(mill)
	mill.build_mill(full_layout, float(row.height))
	full_layout.landmark_facets.append(mill)
	var width := float(row.height) * mill.CANVAS.aspect()
	_solid(group, "Footprint", Vector3(0, 0.44, -0.20), Vector3(width * 0.65, 0.88, 0.46))
	_add_contact_shadow(group, width * 0.92, 0.56)
	return true


func bind_outdoor(rig: Node3D) -> void:
	for step in outdoor_steps(rig):
		step.call()


func outdoor_steps(rig: Node3D) -> Array[Callable]:
	return [
		_prepare_landmarks.bind(rig),
		_mount_landmarks.bind(rig),
		_bind_ground,
		_finish_ground,
		_mount_riverside.bind(rig),
		_finish_outdoor.bind(rig),
	]


func _prepare_landmarks(rig: Node3D) -> void:
	# Keep the forge light at the surveyed smithy entrance.
	var smith := full_layout.get_node_or_null("Smithy") as Node3D
	if smith != null:
		rig.add_lamp_at_world(smith.global_position + Vector3(0.15, 0.78, 0.35), 2.05)
	# Gameplay has already registered the immutable terrain and colliders.
	# Only the render triangles beneath the actual flat interior are lowered.
	var room := rig.cottage_art.voxel_room as MeshInstance3D
	var origin := full_layout.to_local(room.global_position)
	var floor := preload("res://scripts/hd_cottage.gd").ROOM_FLOOR
	full_layout.relieve_room_ground(Rect2(Vector2(origin.x,origin.z)+floor.position,floor.size),origin.y-.035)


func _mount_landmarks(rig: Node3D) -> void:
	voxel_village = VOXEL_VILLAGE.new()
	voxel_village.mount(full_layout, rig, projected_scenery, riverside_facets)


func _finish_ground() -> void:
	grass_surface.setup(full_layout)
	voxel_village.finish_dressing(grass_surface)


func _mount_riverside(rig: Node3D) -> void:
	riverside_art.mount(riverside, projected_scenery, rig, grass_surface)


func _finish_outdoor(rig: Node3D) -> void:
	# A cancelled prebuild never binds to the world. Do not allocate an
	# unattached grass node until there is a viewport and an owner for it.
	interactive_grass = GRASS_FIELD.new()
	interactive_grass.name = "InteractiveGrass"
	add_child(interactive_grass)
	var meadow := preload("res://levels/village_grass.tres")
	interactive_grass.configure(grass_surface.bounds, grass_surface.height_at, 1796136,
			meadow.grass_density, meadow.grass_height)
	if DisplayServer.get_name() != "headless":
		var river := full_layout.get_node("River") as MeshInstance3D
		var reflection := preload("res://scripts/village_v2_dock_reflection.gd").new()
		reflection.name = "DockReflection"
		river.add_child(reflection)
		reflection.setup.call_deferred(full_layout, river, rig.camera)


func _bind_ground() -> void:
	# Carry the calibration geometry over to the playable map, then give the
	# three ground types their painted tiles and different rates of snow retention.
	var materials: Dictionary[Texture2D, ShaderMaterial] = {}
	var grass := _mipped_tile(preload("res://art/grass.png"))
	var earth := _mipped_tile(preload("res://art/dirt.png"))
	var stone := _mipped_tile(preload("res://art/cobblestone.png"))
	materials[_load_block1_tex("tile_grass.png")] = _terrain_material(VOXEL_VILLAGE.TERRAIN, grass, 0.39, 0.90, 0)
	materials[_load_block1_tex("tile_dirt_road.png")] = _terrain_material(VOXEL_VILLAGE.TERRAIN, earth, 0.43, 0.55, 1)
	materials[_load_block1_tex("tile_stone_bank.png")] = _terrain_material(VOXEL_VILLAGE.TERRAIN, stone, 0.92, 0.64, 2)
	preload("res://scripts/hd2d/village/road_pigment.gd").bind(full_layout, materials.values(), voxel_village.landmarks)
	var dirt_edge := _terrain_material(VOXEL_VILLAGE.FRINGE, earth, 0.43, 0.55, 1)
	snow_surface.shader = GROUND_SNOW
	# Draw ground snow before the transparent cutaway and effects.
	snow_surface.render_priority = -10
	for child in full_layout.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if voxel_village.bind_structure(mesh):
			continue
		if mesh.has_meta("village_fishing_deck_top"):
			mesh.set_instance_shader_parameter("snow_retention", 0.48)
			snow_receivers.append(mesh)
			continue
		var farm_bed := mesh.name == &"FarmFurrowBed"
		if not farm_bed and (mesh.get_parent() != full_layout or not mesh.mesh is ArrayMesh or mesh.name == &"River"):
			continue
		var original := mesh.material_override as StandardMaterial3D
		if original != null and materials.has(original.albedo_texture):
			mesh.material_override = dirt_edge if original.vertex_color_use_as_albedo else materials[original.albedo_texture]
		else:
			# Raised furrows and bridge decks retain their planting bands / plank UVs.
			mesh.set_instance_shader_parameter("snow_retention", 0.46 if farm_bed else 0.56)
			snow_receivers.append(mesh)


func _terrain_material(shader: Shader, tile: Texture2D, tiles_per_unit: float, retention: float, surface_id: int) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("surface_id", surface_id)
	material.set_shader_parameter("ground_tile", tile)
	material.set_shader_parameter("tiles_per_unit", tiles_per_unit)
	material.set_shader_parameter("snow_retention", retention)
	return material


# These three immutable source tiles are also used by the 2D game. Cache
# only the mipmapped variants so returning does not stall for GPU readbacks.
static var _mipped_tiles: Dictionary[Texture2D, Texture2D] = {}


func _mipped_tile(texture: Texture2D) -> Texture2D:
	if _mipped_tiles.has(texture):
		return _mipped_tiles[texture]
	var image := texture.get_image()
	if image.has_mipmaps():
		_mipped_tiles[texture] = texture
		return texture
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	_mipped_tiles[texture] = ImageTexture.create_from_image(image)
	return _mipped_tiles[texture]


func update_occlusion(eye: Vector3, feet: Vector3, delta: float) -> void:
	var rig := get_parent()
	var height: float = 0.73 * rig.walker_card.scale.y
	projected_scenery.room_focus.clear()
	if rig.cottage_state.interior_t > 0.0:
		var room := rig.cottage_art.voxel_room as MeshInstance3D
		projected_scenery.room_center=room.global_position
		var floor := preload("res://scripts/hd_cottage.gd").ROOM_FLOOR
		for x in [floor.position.x+.10, floor.get_center().x, floor.end.x-.10]:
			for z in [floor.position.y+.10, floor.get_center().y, floor.end.y-.10]:
				for y in [.15,.80]:
					projected_scenery.room_focus.append(room.to_global(Vector3(x,y,z)))
	projected_scenery.update(eye, feet, height, delta)


func set_snow_cover(amount: float) -> void:
	if is_equal_approx(amount, snow_cover):
		return
	if (amount > 0.0) != (snow_cover > 0.0):
		for mesh in snow_receivers:
			mesh.material_overlay = snow_surface if amount > 0.0 else null
	snow_cover = amount
	snow_surface.set_shader_parameter("snow_cover", amount)
