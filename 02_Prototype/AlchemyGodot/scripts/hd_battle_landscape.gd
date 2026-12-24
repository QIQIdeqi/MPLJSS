extends Node3D
## Renders the generated battle layout. Gameplay collision and spawn positions stay in 2D.

const SCENERY_PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const GRASS := preload("res://art/grass.png")
const OAK := preload("res://art/oak.png")
const PROP_SHADER := preload("res://shaders/hd_battle_prop.gdshader")
const PIXELS_PER_UNIT := 100.0
const GrassField := preload("res://scripts/interactive_grass_field.gd")
const LevelLayout := preload("res://scripts/level_layout.gd")
const GrassSettings := preload("res://levels/grass_settings.gd")
const BACKDROP_EXTENT := 33.0
const BACKDROP_STEP := 0.8
const Stream := preload("res://scripts/infinite_field_layout.gd")
const CATALOG := preload("res://scripts/hd2d/regions/catalog.gd")
const PROPS := preload("res://scripts/hd2d/regions/props.gd")
const RELIEF := preload("res://scripts/hd2d/regions/relief.gd")
const FIELD_SHADER := preload("res://shaders/hd2d/regions_field.gdshader")
const CAMERA_BASE_FAR := 60.0
const CAMERA_MAX_FAR := 200.0
# Beyond this forward depth, render continuous ground rather than streaming more scenery.
const GROUND_DETAIL_DEPTH := 26.0

var generated: Node3D
var ground_noise_scale := 1.0
var snow_cover := 0.0
var snow_materials: Array[ShaderMaterial] = []
var prop_materials: Dictionary[Texture2D, ShaderMaterial] = {}
var projected_scenery := SCENERY_PROJECTION.new()
var backdrop_mesh: ArrayMesh
var backdrop_bounds := Rect2()
var chunk_nodes: Dictionary = {}
var terrain_sets: Dictionary = {}
var streaming := false
var grass_settings: GrassSettings
var grass_fields: Array[GrassField] = []
var streamed_ground: MeshInstance3D
var ground_source: Stream
var ground_chunk_rect := Rect2i()
var ground_chunks: Dictionary[Vector2i, Array] = {}
var practice := false
var objective_prop: Node3D

func rebuild(tiles: Array, props: Array, bounds: Rect2, seed_value := 0, playable_bounds := Rect2()) -> void:
	streaming = false
	chunk_nodes.clear()
	terrain_sets.clear()
	_reset_generated()
	_build_ground(tiles, bounds, seed_value)
	_build_props(props, generated, seed_value, [] if practice else tiles, bounds.get_center() / PIXELS_PER_UNIT)
	_add_grass(generated, tiles, bounds, bounds if not playable_bounds.has_area() else playable_bounds, seed_value)

func _reset_generated() -> void:
	clear_objective()
	if is_instance_valid(generated):
		remove_child(generated)
		generated.queue_free()
	snow_materials.clear()
	prop_materials.clear()
	projected_scenery = SCENERY_PROJECTION.new()
	grass_fields.clear()
	streamed_ground = null
	ground_source = null
	ground_chunk_rect = Rect2i()
	ground_chunks.clear()
	generated = Node3D.new()
	generated.name = "GeneratedBattleLandscape"
	add_child(generated)

func sync_chunks(chunks: Dictionary, props_by_chunk: Dictionary) -> void:
	if not streaming:
		streaming = true
		chunk_nodes.clear()
		terrain_sets.clear()
		_reset_generated()
	for coord: Vector2i in chunk_nodes.keys():
		if chunks.has(coord):
			continue
		var previous: Node3D = chunk_nodes[coord]
		var previous_grass := previous.get_node_or_null("InteractiveGrass") as GrassField
		if previous_grass:
			grass_fields.erase(previous_grass)
		projected_scenery.remove_scope(previous)
		generated.remove_child(previous)
		previous.queue_free()
		chunk_nodes.erase(coord)
	for coord: Vector2i in chunks:
		if not chunk_nodes.has(coord):
			var chunk := Node3D.new()
			chunk.name = "Chunk_%d_%d" % [coord.x, coord.y]
			generated.add_child(chunk)
			chunk_nodes[coord] = chunk
			var seed_value := int(chunks[coord].get("seed", 0)) if chunks[coord] is Dictionary else 0
			var tiles: Array = chunks[coord].get("tiles", []) if chunks[coord] is Dictionary else []
			_build_props(props_by_chunk.get(coord, []), chunk, seed_value, tiles)
			# Prop-only previews pass active coordinates without a terrain layout.
			if chunks[coord] is Dictionary:
				var layout: Dictionary = chunks[coord]
				_add_grass(chunk, layout.tiles, layout.bounds, layout.bounds, layout.seed)

## Geometry and lookup follow the camera, independently of the 3x3 gameplay window.
## Ground beyond the authored lookup uses the same world-anchored grass layer and lighting.
func update_camera_ground(camera: Camera3D, stream: Stream) -> void:
	if ground_source != stream:
		ground_source = stream
		ground_chunk_rect = Rect2i()
		ground_chunks.clear()
	var extent := camera.get_viewport().get_visible_rect().size
	if extent.x < 2.0 or extent.y < 2.0:
		return
	var camera_origin := camera.get_camera_transform().origin
	var forward := -camera.global_transform.basis.z
	var floor_area := Rect2(Vector2(camera_origin.x, camera_origin.z) * PIXELS_PER_UNIT, Vector2.ZERO)
	var far_depth := CAMERA_BASE_FAR
	for corner: Vector2 in [Vector2.ZERO, Vector2(extent.x, 0.0), extent, Vector2(0.0, extent.y)]:
		var origin := camera.project_ray_origin(corner)
		var direction := camera.project_ray_normal(corner)
		var forward_rate := maxf(0.001, direction.dot(forward))
		var floor_distance := -origin.y / direction.y if direction.y < -0.0001 else INF
		var depth := floor_distance * forward_rate
		far_depth = maxf(far_depth, minf(CAMERA_MAX_FAR, depth + 3.0))
		var detail_point := origin + direction * minf(floor_distance, GROUND_DETAIL_DEPTH / forward_rate)
		floor_area = floor_area.expand(Vector2(detail_point.x, detail_point.z) * PIXELS_PER_UNIT)
	# Nearly level views are legitimate, but must not clip the flat ground before the top rays meet it.
	if absf(camera.far - far_depth) > 0.5:
		camera.far = far_depth
	if not is_instance_valid(streamed_ground):
		streamed_ground = MeshInstance3D.new()
		streamed_ground.name = "StreamedBattleGround"
		streamed_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE * (CAMERA_MAX_FAR * 5.0)
		streamed_ground.mesh = plane
		var material := ShaderMaterial.new()
		material.shader = FIELD_SHADER
		material.set_shader_parameter("ground_noise_scale", ground_noise_scale)
		material.set_shader_parameter("camera_detail_depth", GROUND_DETAIL_DEPTH)
		streamed_ground.material_override = material
		_track_snow(material)
		generated.add_child(streamed_ground)
	streamed_ground.position = Vector3(camera_origin.x, 0.0, camera_origin.z)
	# One additional tile is enough for the shader's neighborhood interpolation along the visible border.
	var cell_size := Vector2(stream.preset.chunk_size) / Vector2(stream.preset.grid)
	floor_area = floor_area.grow(maxf(cell_size.x, cell_size.y))
	var first := stream.coordinate(floor_area.position)
	var last := stream.coordinate(floor_area.end)
	var detail := Rect2i(first, last - first + Vector2i.ONE)
	if detail == ground_chunk_rect:
		return
	var tiles: Array = []
	for coord: Vector2i in ground_chunks.keys():
		if not detail.has_point(coord):
			ground_chunks.erase(coord)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var coord := Vector2i(x, y)
			if not ground_chunks.has(coord):
				ground_chunks[coord] = stream.ground_tiles(coord)
			tiles.append_array(ground_chunks[coord])
	var bounds := Rect2(Vector2(first * stream.preset.chunk_size), Vector2(detail.size * stream.preset.chunk_size))
	_set_ground_surface(streamed_ground.material_override, tiles, bounds)
	ground_chunk_rect = detail

func _add_grass(parent: Node3D, tiles: Array, bounds: Rect2, extent: Rect2, seed_value: int) -> void:
	if grass_settings == null or grass_settings.grass_density <= 0:
		return
	var grass := GrassField.new()
	grass.name = "InteractiveGrass"
	parent.add_child(grass)
	var stone := int(CATALOG.theme_for(grass_settings).surface) >= 2
	var sample := _meadow_height.bind(tiles, bounds, stone, not streaming and not practice)
	if practice:
		sample = _practice_height.bind(bounds.get_center() / PIXELS_PER_UNIT, sample)
	grass.configure(Rect2(extent.position / PIXELS_PER_UNIT, extent.size / PIXELS_PER_UNIT),
		sample, seed_value, grass_settings.grass_density, grass_settings.grass_height)
	grass_fields.append(grass)


static func _meadow_height(at: Vector2, tiles: Array, bounds: Rect2, stone: bool, court: bool) -> float:
	# Erode a brush's grass footprint from the inside. No blade can spill into
	# an authored route, even when the neighbouring chunk is not yet resident.
	var pixel := at * PIXELS_PER_UNIT
	var tile := LevelLayout.tile_at(pixel, tiles, bounds)
	if not tile.get("grass", false):
		return NAN
	var patch := sin(at.x*3.29 + at.y*1.77)*0.58 + sin(at.y*4.83 - at.x*0.68)*0.34 + cos(at.x*9.15 - at.y*6.1)*0.24
	if patch < (-0.08 if stone else -0.61):
		return NAN
	if court and at.distance_to(bounds.get_center() / PIXELS_PER_UNIT) < 3.39 - patch * 0.17:
		return NAN
	var rect: Rect2 = tile.rect
	var inset := (16.0 if stone else 10.0) - patch * 8.0
	var offset := pixel - rect.get_center()
	if absf(offset.x) > rect.size.x * 0.5 - inset:
		var other := pixel + Vector2(signf(offset.x) * inset, 0)
		if bounds.has_point(other) and not LevelLayout.tile_at(other, tiles, bounds).get("grass", false):
			return NAN
	if absf(offset.y) > rect.size.y * 0.5 - inset:
		var other := pixel + Vector2(0, signf(offset.y) * inset)
		if bounds.has_point(other) and not LevelLayout.tile_at(other, tiles, bounds).get("grass", false):
			return NAN
	return -0.012


static func _practice_height(xz: Vector2, center: Vector2, meadow: Callable) -> float:
	# The practice circle is a laid stone pad. Keep grass on its outside
	# apron so the brass marks and the feet of small targets stay readable.
	if xz.distance_squared_to(center) < 3.03 * 3.03:
		return NAN
	return meadow.call(xz)


func update_grass_actor(at: Vector3, delta: float, wind_strength: float) -> void:
	for grass in grass_fields:
		grass.update_actor(at, delta, snow_cover, wind_strength)


## V5 can detach and re-attach a live chunk around an isolated boss room.
## Keep only resident grass in the shared weather / interaction update.
func add_wild_grass(parent: Node3D, bounds: Rect2, sample: Callable, seed_value: int, quiet_hayfield: bool = false) -> void:
	var grass := GrassField.new()
	grass.name = "InteractiveGrass"
	grass.tree_entered.connect(_connect_grass.bind(grass))
	grass.tree_exiting.connect(_disconnect_grass.bind(grass))
	parent.add_child(grass)
	grass.configure(bounds, sample, seed_value, 8.5 if quiet_hayfield else 14.0, 0.16 if quiet_hayfield else 0.21)


func _connect_grass(grass: GrassField) -> void:
	if not grass_fields.has(grass):
		grass_fields.append(grass)


func _disconnect_grass(grass: GrassField) -> void:
	grass_fields.erase(grass)


func set_snow_cover(amount: float) -> void:
	amount = clampf(amount, 0.0, 1.0)
	if is_equal_approx(snow_cover, amount):
		return
	snow_cover = amount
	for material in snow_materials:
		material.set_shader_parameter("snow_cover", snow_cover)
	projected_scenery.sync_snow(snow_cover)

func _build_ground(tiles: Array, bounds: Rect2, seed_value: int) -> void:
	var material := ShaderMaterial.new()
	material.shader = FIELD_SHADER
	material.set_shader_parameter("ground_noise_scale", ground_noise_scale)
	_set_ground_surface(material, tiles, bounds)
	_track_snow(material)
	var field := Rect2(bounds.position / PIXELS_PER_UNIT, bounds.size / PIXELS_PER_UNIT)
	var ground := MeshInstance3D.new()
	ground.name = "BattleGround"
	if backdrop_mesh == null or backdrop_bounds != field:
		backdrop_mesh = RELIEF.arena(field, BACKDROP_EXTENT, BACKDROP_STEP, _mountain_height)
		backdrop_bounds = field
	ground.mesh = backdrop_mesh
	ground.material_override = material
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	generated.add_child(ground)
	PROPS.backdrop(generated, field, CATALOG.theme_for(grass_settings),
			RELIEF.arena_height.bind(BACKDROP_EXTENT, BACKDROP_STEP, _mountain_height), practice, seed_value)

func _set_ground_surface(material: ShaderMaterial, tiles: Array, bounds: Rect2) -> void:
	var tile_size: Vector2 = tiles[0].rect.size if not tiles.is_empty() else bounds.size
	var grid := Vector2i((bounds.size / tile_size).round())
	var lookup := Image.create_empty(grid.x, grid.y, false, Image.FORMAT_RGBAH)
	var textures: Array[Texture2D] = [GRASS]
	for tile: Dictionary in tiles:
		var texture: Texture2D = tile.texture
		if not textures.has(texture):
			textures.append(texture)
	# Keep the texture array independent of dictionary insertion / chunk visitation order.
	textures.sort_custom(func(a: Texture2D, b: Texture2D) -> bool:
		return a != b and (a == GRASS or (b != GRASS and a.resource_path < b.resource_path)))
	var pigments: Dictionary[Texture2D, Color] = {}
	var custom := false
	for i in textures.size():
		var dye := CATALOG.ground_weights(textures[i], i)
		pigments[textures[i]] = dye
		custom = custom or dye.a > 0.0
	for tile: Dictionary in tiles:
		var texture: Texture2D = tile.texture
		var tile_rect: Rect2 = tile.rect
		var cell := Vector2i(((tile_rect.position - bounds.position) / tile_size).round())
		if cell.x >= 0 and cell.y >= 0 and cell.x < grid.x and cell.y < grid.y:
			lookup.set_pixelv(cell, pigments[texture])
	material.set_shader_parameter("region", CATALOG.theme_for(grass_settings).surface)
	material.set_shader_parameter("practice", practice)
	material.set_shader_parameter("arena", not streaming and not practice)
	material.set_shader_parameter("arena_center", bounds.get_center() / PIXELS_PER_UNIT)
	if custom:
		var signature := ""
		for texture in textures:
			signature += str(texture.get_instance_id()) + ":"
		if not terrain_sets.has(signature):
			var images: Array[Image] = []
			for texture in textures:
				images.append(_ground_image(texture))
			var terrain := Texture2DArray.new()
			if terrain.create_from_images(images) != OK:
				push_error("Could not build the battle ground texture array")
				return
			terrain_sets[signature] = terrain
		material.set_shader_parameter("terrain_layers", terrain_sets[signature])
	material.set_shader_parameter("tile_lookup", ImageTexture.create_from_image(lookup))
	material.set_shader_parameter("map_origin", bounds.position / PIXELS_PER_UNIT)
	material.set_shader_parameter("cell_size", tile_size / PIXELS_PER_UNIT)

func _mountain_height(at: Vector2, field: Rect2) -> float:
	var local := at - field.get_center()
	var edge := local.abs() - field.size * 0.5
	var outside := maxf(edge.x, edge.y)
	if outside <= BACKDROP_STEP:
		return 0.0
	var rise := smoothstep(BACKDROP_STEP, 6.0, outside)
	var folds := 0.30 * sin(local.x * 1.4 + local.y * 0.6) + 0.18 * cos(local.y * 2.0 - local.x * 0.8)
	if at.y > field.end.y:
		return rise * (0.38 + folds * 0.48)
	var west := (local - Vector2(-11.4, -8.6)) / Vector2(6.6, 5.2)
	var east := (local - Vector2(10.7, -9.7)) / Vector2(6.0, 5.5)
	var spur := (local - Vector2(-2.3, -8.4)) / Vector2(4.7, 3.8)
	var far := (local - Vector2(1.8, -18.0)) / Vector2(16.0, 6.6)
	var hills := 4.4 * exp(-west.length_squared()) + 5.8 * exp(-east.length_squared())
	hills += 3.4 * exp(-spur.length_squared()) + 7.2 * exp(-far.length_squared())
	return rise * (0.42 + hills + folds)

func _ground_image(texture: Texture2D) -> Image:
	var image := texture.get_image()
	if image == null or image.is_empty():
		image = GRASS.get_image()
	if image.is_compressed():
		image.decompress()
	image.clear_mipmaps()
	image.convert(Image.FORMAT_RGBA8)
	var target_size := GRASS.get_size()
	if image.get_size() != Vector2i(target_size):
		image.resize(int(target_size.x), int(target_size.y), Image.INTERPOLATE_LANCZOS)
	image.generate_mipmaps()
	return image

func _build_props(props: Array, parent: Node3D, seed_value: int, tiles: Array, ring := Vector2.INF) -> void:
	props = PROPS.field_props(parent, projected_scenery, props, CATALOG.theme_for(grass_settings), seed_value, tiles, ring)
	var foot_offsets: Dictionary[Texture2D, float] = {}
	for source: Sprite2D in props:
		var texture := source.texture
		if texture == null:
			continue
		if not foot_offsets.has(texture):
			foot_offsets[texture] = _foot_offset(texture)
		var card := Sprite3D.new()
		card.name = "Prop"
		card.texture = texture
		card.pixel_size = 1.0 / PIXELS_PER_UNIT
		card.offset = Vector2(source.offset.x, foot_offsets[texture])
		card.scale = Vector3(absf(source.scale.x), absf(source.scale.y), 1.0)
		card.flip_h = source.flip_h != (source.scale.x < 0.0)
		card.rotation_degrees.x = -27.0
		card.position = Vector3(source.position.x / PIXELS_PER_UNIT, 0.005, source.position.y / PIXELS_PER_UNIT)
		card.shaded = true
		card.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
		card.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
		card.alpha_scissor_threshold = 0.46
		card.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		if texture != null:
			card.material_override = _prop_material(texture)
		parent.add_child(card, true)
		projected_scenery.project(card, "Prop", _prop_material(texture), true)


func show_objective(at: Vector3) -> void:
	if not is_instance_valid(objective_prop):
		objective_prop = PROPS.mount(self, projected_scenery, "common/crates", at, 0.43, -0.11, 0.54, 0.39)
		objective_prop.name = "DefendedSupplies"
	objective_prop.position = at


func clear_objective() -> void:
	if is_instance_valid(objective_prop):
		projected_scenery.remove_scope(objective_prop)
		objective_prop.queue_free()
		objective_prop = null

func _prop_material(texture: Texture2D) -> ShaderMaterial:
	if not prop_materials.has(texture):
		var material := ShaderMaterial.new()
		material.shader = PROP_SHADER
		material.set_shader_parameter("albedo_texture", texture)
		_track_snow(material)
		prop_materials[texture] = material
	return prop_materials[texture]

func _foot_offset(texture: Texture2D) -> float:
	var image := projected_scenery.geometry.image_for(texture)
	var bottom := image.get_used_rect().end.y
	return float(bottom) - texture.get_height() * 0.5

func _track_snow(material: ShaderMaterial) -> void:
	material.set_shader_parameter("snow_cover", snow_cover)
	snow_materials.append(material)
