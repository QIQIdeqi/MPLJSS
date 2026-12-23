extends "res://scripts/village_v2_geometry.gd"

## Playable village scenery, in the same world coordinates as the art reference.
## The field owns the player, camera, weather, and all gameplay state.
const FULL_LAYOUT := preload("res://scripts/village_v2_full_layout.gd")
const BUILDING := preload("res://scripts/hd_village_building.gd")
const WELL := preload("res://scripts/hd_village_well3d.gd")
const WAREHOUSE := preload("res://scripts/hd_village_warehouse3d.gd")
const WORKSHOP := preload("res://scripts/hd_village_workshop3d.gd")
const PROPS := preload("res://scripts/hd_village_props3d.gd")
const HOUSE := preload("res://scripts/hd_village_house3d.gd")
const SCENERY_PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const PAINTED_HOUSE := preload("res://scripts/village_v2_painted_house.gd")
const PAINTED_ART := preload("res://scripts/projected_scenery/village_art_profiles.gd")
const HOMES := {
	"SouthEast1": {"yaw": -48.7, "depth": 0.60, "width": 0.84, "tint": Color.WHITE},
	"SouthEast2": {"yaw": 41.3, "depth": 0.62, "width": 0.78, "tint": Color(0.97, 0.99, 0.95)},
	"SouthEast3": {"yaw": 52.0, "depth": 0.55, "width": 0.86, "tint": Color(1.03, 0.99, 0.93)},
	"NorthHut": {"yaw": 45.0, "depth": 0.64, "width": 1.0, "tint": Color(1.04, 0.96, 0.91)},
}
const GROUND_SNOW := preload("res://shaders/village_v2_ground_snow.gdshader")
const TERRAIN := preload("res://shaders/village_v2_terrain.gdshader")
const TERRAIN_FRINGE := preload("res://shaders/village_v2_terrain_fringe.gdshader")
const ART_DIRECTION := preload("res://scripts/hd2d/art_direction.gd")
const VOXEL_VILLAGE := preload("res://scripts/hd2d/village/scenery.gd")

var full_layout: FULL_LAYOUT
var snowy_materials: Array[ShaderMaterial] = []
var snow_surface := ShaderMaterial.new()
var snow_receivers: Array[MeshInstance3D] = []
var snow_cover := 0.0
var well: WELL
var warehouse: WAREHOUSE
var workshop: WORKSHOP
var houses: Array[HOUSE] = []
var riverside_facets: Dictionary = {}
var projected_scenery := SCENERY_PROJECTION.new()
var grass_surface := preload("res://scripts/village_v2_grass_surface.gd").new()
const GRASS_FIELD := preload("res://scripts/interactive_grass_field.gd")
var interactive_grass: GRASS_FIELD
var voxel_village: VOXEL_VILLAGE
var riverside_art := preload("res://scripts/hd2d/village/riverside.gd").new()
var riverside := preload("res://scripts/hd2d/village/riverside_layout.gd").new()


func build() -> void:
	full_layout = FULL_LAYOUT.new()
	full_layout.name = "FullVillage"
	add_child(full_layout)
	full_layout.build(self)
	# Restore the documented game position before sampling any footprints.
	# The independent V2 calibration scene still uses the image anchor.
	full_layout.get_node("SWCornerHouse").position = preload("res://scripts/village_v2_gameplay_runtime.gd").SOUTHWEST_DOOR
	preload("res://scripts/village_v2_alchemy_garden.gd").build(full_layout)
	_place_fishing_bank_rocks()
	riverside.build(full_layout)
	# This is the one enterable house. The live doorway and interior control
	# movement here, including the short walk behind the front wall.
	var cottage_footprint := full_layout.get_node("Alchemy/Footprint") as StaticBody3D
	cottage_footprint.collision_layer = 0
	cottage_footprint.collision_mask = 0
	# Stack deliveries against the storage walls and keep the smith's open
	# working front and the path to the gate clear.
	_yard_prop("Granary", "Crates", Vector3(-1.44, 0, 0.19), 0.42, -22.0)
	_yard_prop("Granary", "Barrel", Vector3(-1.64, 0, -0.13), 0.34, 0.0)
	_yard_prop("Smithy", "Barrel", Vector3(-1.20, 0, -0.48), 0.39, 0.0)
	_yard_prop("EastHouse", "Bench", Vector3(-0.85, 0, -0.13), 0.40, -25.0)


func _place_fishing_bank_rocks() -> void:
	var shore := Node3D.new()
	shore.name = "FishingBankRocks"
	full_layout.add_child(shore)
	var stone_art := preload("res://art/village_hd/BankRocks.png")
	var clusters := [Vector2(-6.92, 0.35), Vector2(-6.63, 0.33), Vector2(-6.38, 0.28),
		Vector2(-5.87, 0.32), Vector2(-5.52, 0.40), Vector2(-5.18, 0.31),
		Vector2(-4.82, 0.40), Vector2(-4.51, 0.29), Vector2(-4.22, 0.36),
		Vector2(-1.63, 0.33), Vector2(-1.32, 0.38), Vector2(-0.94, 0.27)]
	for i in clusters.size():
		var at: Vector2 = clusters[i]
		var foot := Vector3(at.x, -0.17, full_layout.north_bank_z(at.x) + 0.13)
		var rock := _make_sprite_128(shore, "BankStones%d" % (i + 1), stone_art, foot, true)
		rock.scale = Vector3(1.36, 0.78, 1.0) * at.y / (416.0 * rock.pixel_size)
		rock.flip_h = i % 3 == 1


func _yard_prop(yard: String, kind: String, at: Vector3, height: float, yaw: float) -> void:
	var group := full_layout.get_node(yard)
	var prop := PROPS.build_prop(kind, Vector2.ZERO, height, snowy_materials, yaw)
	group.add_child(prop)
	prop.position = at
	var footprint := Vector3(0.55, height, 0.22) if kind == "Bench" else Vector3(height, height, height)
	_solid(prop, "YardPropBody", Vector3.UP * height * 0.5, footprint)


func build_native_landmark(group: Node3D, row: Dictionary) -> bool:
	# ponytail: only Watermill native facets; Well stays CardDepth this round (review2).
	if row.id != "Watermill":
		return false
	var mill := preload("res://scripts/village_v2_watermill.gd").new()
	mill.name = "WatermillFacets"
	group.add_child(mill)
	mill.build_mill(full_layout, float(row.height))
	full_layout.landmark_facets.append(mill)
	var width := float(row.height) * mill.CANVAS.aspect()
	_solid(group, "Footprint", Vector3(0, 0.44, -0.20), Vector3(width * 0.65, 0.88, 0.46))
	_add_contact_shadow(group, width * 0.92, 0.56)
	return true


func bind_outdoor(rig: Node3D) -> void:
	rig.well_3d = well
	rig.warehouse_3d = warehouse
	rig.workshop_3d = workshop
	# Forge pool: painted smith has no Workshop3D light anchor; park a lamp at the smithy feet.
	var smith := full_layout.get_node_or_null("Smithy") as Node3D
	if workshop != null:
		rig.add_lamp_at_world(workshop.get_light_world_position(), 2.05)
	elif smith != null:
		rig.add_lamp_at_world(smith.global_position + Vector3(0.15, 0.78, 0.35), 2.05)
	# Both versions use the same off-tree prebuild, foot colliders, floor
	# samples and action markers. Only the presentation is selected here.
	if ART_DIRECTION.enabled():
		voxel_village = VOXEL_VILLAGE.new()
		voxel_village.mount(full_layout, rig, projected_scenery, riverside_facets)
	else:
		_bind_illustrations(rig)
	_bind_ground()
	grass_surface.setup(full_layout)
	if voxel_village:
		voxel_village.finish_dressing(grass_surface)
	riverside_art.mount(riverside, projected_scenery, rig, grass_surface)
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


func _bind_illustrations(rig: Node3D) -> void:
	# These cards share the original village's alpha-aware foreground and roof snow.
	var card_materials: Dictionary[Texture2D, ShaderMaterial] = {}
	for row: Dictionary in full_layout.layout.buildings:
		var card := full_layout.get_node_or_null("%s/Card" % row.id) as Sprite3D
		if card == null or row.id in ["Runegate", "Alchemy"]:
			continue
		if PAINTED_ART.PAINTED_ROOF_MASKS.has(row.id):
			_bind_card(card, 9, card_materials)
			card_materials[card.texture].set_shader_parameter("snow_mask_texture", PAINTED_ART.PAINTED_ROOF_MASKS[row.id])
		else:
			_bind_card(card, 6 if row.id == "Well" else 4, card_materials)
		if PAINTED_ART.PAINTED_HOUSE_FACETS.has(row.id):
			var shell := PAINTED_HOUSE.new()
			shell.name = "PaintedFacets"
			card.get_parent().add_child(shell)
			var asset: String = row.asset.trim_prefix("full_restoration/").trim_suffix(".png")
			if shell.build_from_card(card, asset, PAINTED_ART.PAINTED_HOUSE_FACETS[row.id], PAINTED_ART.PAINTED_ROOF_MASKS[row.id], full_layout):
				card.hide()
				if row.id in ["FishingHut", "RiversideHouse"]:
					riverside_facets[row.id] = shell
				full_layout.landmark_facets.append(shell)
			else:
				shell.queue_free()
	var roadside_index := 0
	for child in full_layout.find_children("*", "Sprite3D", true, false):
		var card := child as Sprite3D
		if card.name == &"Pine" or String(card.get_parent().name).begins_with("YoungFir") or card.has_meta("village_fishing_canopy") or card.has_meta("village_alchemy_canopy"):
			_bind_card(card, 0, card_materials)
		elif card.get_meta("village_art_role", "") == "RoadLamp":
			# The light is a child of the production rig, driven by its shared TOD.
			# Four spaced street pools leave room in the eight-light budget for
			# the forge, alchemy door, gate and well.
			if roadside_index % 2 == 0:
				rig.add_lamp_at_world(card.global_position + Vector3.UP * 0.63, 2.35)
			roadside_index += 1
			var lamp := preload("res://scripts/village_v2_road_lamp.gd").new()
			lamp.name = "RoadLampFacets"
			card.get_parent().add_child(lamp, true)
			if lamp.build_from_card(card):
				card.hide()
				full_layout.landmark_facets.append(lamp)
			else:
				lamp.queue_free()

	# Include every world prop card in the playable scenery tree. Flat horizon
	# art and shadow decals remain planes; authored houses were handled above.
	for item in full_layout.find_children("*", "Sprite3D", true, false):
		var card := item as Sprite3D
		if card.name in [&"ContactShadow", &"ForestRidge", &"MountainRidge"] or not card.visible:
			continue
		var parent_name := String(card.get_parent().name)
		# Alchemy + Runegate: not blanket snowy_materials (gate portal must stay teal).
		if parent_name == "Alchemy" or parent_name == "Runegate" or absf(card.rotation_degrees.x) > 70.0:
			continue
		var role := String(card.get_meta("village_art_role", card.name)) + " " + parent_name
		var piece := projected_scenery.project(card, role)
		if piece != null:
			var material: ShaderMaterial = piece.surface_material
			if material.shader == SCENERY_PROJECTION.VILLAGE_CARD_MATERIAL and not snowy_materials.has(material):
				snowy_materials.append(material)

	# Runegate: official gate_snow_mask (kind 9 samples .r). Do not use gate_snow_mask_temp.
	var runegate_card := full_layout.get_node_or_null("Runegate/Card") as Sprite3D
	if runegate_card != null and runegate_card.texture != null:
		_bind_card(runegate_card, 9, card_materials)
		var gate_mask_path := "res://art/village_v2/runegate_fx/gate_snow_mask.png"
		if ResourceLoader.exists(gate_mask_path):
			card_materials[runegate_card.texture].set_shader_parameter("snow_mask_texture", load(gate_mask_path))
		else:
			push_warning("gate_snow_mask missing; Runegate bound without mask")

	var weather_shaders: Dictionary[Shader, bool] = {}
	for landmark in full_layout.landmark_facets:
		for layer: Dictionary in landmark.layers:
			var material := layer.node.material_override as ShaderMaterial
			if material == null or material.shader == null or snowy_materials.has(material):
				continue
			if not weather_shaders.has(material.shader):
				weather_shaders[material.shader] = material.shader.get_shader_uniform_list().any(
					func(entry: Dictionary) -> bool: return String(entry.name) == "snow_cover")
			if weather_shaders[material.shader]:
				snowy_materials.append(material)


func _bind_ground() -> void:
	# Carry the calibration geometry over to the playable map, then give the
	# three ground types their painted tiles and different rates of snow retention.
	var materials: Dictionary[Texture2D, ShaderMaterial] = {}
	var grass := _mipped_tile(preload("res://art/grass.png"))
	var earth := _mipped_tile(preload("res://art/dirt.png"))
	var stone := _mipped_tile(preload("res://art/cobblestone.png"))
	materials[_load_block1_tex("tile_grass.png")] = _terrain_material(TERRAIN, grass, 0.39, 0.90, 0)
	materials[_load_block1_tex("tile_dirt_road.png")] = _terrain_material(TERRAIN, earth, 0.43, 0.55, 1)
	materials[_load_block1_tex("tile_stone_bank.png")] = _terrain_material(TERRAIN, stone, 0.92, 0.64, 2)
	var dirt_edge := _terrain_material(TERRAIN_FRINGE, earth, 0.43, 0.55, 1)
	snow_surface.shader = GROUND_SNOW
	# Ground snow is transparent and does not write depth. Render it with the
	# terrain, not over the later transparent cottage walls and floor at -4/-3.
	snow_surface.render_priority = -10
	for child in full_layout.find_children("*", "MeshInstance3D", true, false):
		var mesh := child as MeshInstance3D
		if voxel_village != null and voxel_village.bind_structure(mesh):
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
	if voxel_village:
		material.shader = VOXEL_VILLAGE.FRINGE if shader == TERRAIN_FRINGE else VOXEL_VILLAGE.TERRAIN
		material.set_shader_parameter("surface_id", surface_id)
	else:
		material.shader = shader
		snowy_materials.append(material)
	material.set_shader_parameter("ground_tile", tile)
	material.set_shader_parameter("tiles_per_unit", tiles_per_unit)
	material.set_shader_parameter("snow_retention", retention)
	return material


func _mipped_tile(texture: Texture2D) -> Texture2D:
	# These tiles are also used by the 2D game; keep their import settings intact.
	var image := texture.get_image()
	if image.has_mipmaps():
		return texture
	if image.is_compressed():
		image.decompress()
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)


func _bind_card(card: Sprite3D, kind: int, materials: Dictionary[Texture2D, ShaderMaterial]) -> void:
	var tex := card.texture
	if not materials.has(tex):
		var material := BUILDING.snow_material(tex, kind)
		material.set_shader_parameter("facet_screen_dither", true)
		materials[tex] = material
		snowy_materials.append(material)
	card.material_override = materials[tex]
	card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func update_occlusion(eye: Vector3, feet: Vector3, delta: float) -> void:
	if voxel_village == null:
		for landmark in full_layout.landmark_facets:
			if landmark.is_visible_in_tree():
				landmark.update_fade(eye, feet, delta)
	var rig := get_parent()
	var height: float = 0.73 * rig.walker_card.scale.y
	projected_scenery.update(eye, feet, height, delta)
	if well != null:
		well.update_occlusion(eye, feet, height, delta)
	if warehouse != null:
		warehouse.update_occlusion(eye, feet, height, delta)
	if workshop != null:
		workshop.update_occlusion(eye, feet, height, delta)
	for house in houses:
		house.update_occlusion(eye, feet, height, delta)


func set_snow_cover(amount: float) -> void:
	if is_equal_approx(amount, snow_cover):
		return
	if (amount > 0.0) != (snow_cover > 0.0):
		for mesh in snow_receivers:
			mesh.material_overlay = snow_surface if amount > 0.0 else null
	snow_cover = amount
	projected_scenery.sync_snow(amount)
	snow_surface.set_shader_parameter("snow_cover", amount)
	for material in snowy_materials:
		material.set_shader_parameter("snow_cover", amount)
