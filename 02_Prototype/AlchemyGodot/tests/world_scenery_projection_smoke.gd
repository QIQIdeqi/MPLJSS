extends SceneTree

const WORLD := preload("res://scripts/hd_battle_world.gd")
const ART := preload("res://scripts/hd2d/art_direction.gd")
const CATALOG := preload("res://scripts/hd2d/regions/catalog.gd")
const V5 := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const AREAS := ["greyford_01", "trade_road_02", "manor_03", "pilgrimage_04", "capital_05"]
var checks := 0
var fails := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, words: String) -> bool:
	checks += 1
	if not ok:
		fails += 1
		push_error("FAIL " + words)
	return ok


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var village = load("res://scenes/levels/village_greyford.tscn").instantiate()
	root.add_child(village)
	await process_frame
	var scenery = village.village_view.world_view.scenery
	if ART.enabled():
		_check_hd_village(scenery)
	else:
		_check_painted_village(scenery)
	village.queue_free()
	await process_frame
	for area in AREAS:
		for suffix in ["", "_boss"]:
			var id: String = area + suffix
			var field = load("res://scenes/levels/" + id + ".tscn").instantiate()
			field.field_seed = 77
			root.add_child(field)
			await process_frame
			# Entry chunks belong to one world. Only headless stages need a test renderer.
			var world: WORLD
			if is_instance_valid(field.hd_view):
				world = field.hd_view.world_view
			else:
				world = WORLD.new()
				root.add_child(world)
				world.setup(field, null)
			if suffix.is_empty():
				_check_campaign(field, world, id)
			elif id == "greyford_01_boss":
				_check_granary(field, world, field.player.movement_bounds)
				var projection := world.landscape.projected_scenery
				check(projection.objects.is_empty() and projection.mesh_groups.is_empty() and field.props.is_empty(),
					"granary has no duplicate foreground props")
			elif ART.enabled():
				_check_hd_arena(field, world, area)
			else:
				_check_painted_arena(field, world, id)
			if world.get_parent() == root:
				world.queue_free()
			field.queue_free()
			await process_frame
	await _wilds_granary()
	print("WORLD SCENERY %d/%d checks pass" % [checks - fails, checks])
	quit(1 if fails else 0)


func _check_granary(field, world: WORLD, room: Rect2) -> void:
	var yard := world.granary
	if not check(yard != null and yard.is_visible_in_tree() and yard.bounds == room, "visible granary matches movement area"):
		return
	check(_has_volume(yard, "regions/granary") and _has_volume(yard, "regions/cart")
		and _has_volume(yard, "regions/granary_mill"), "granary, cart and windmill are solid")
	check(world.camera.environment == null and world.sun.is_visible_in_tree()
		and yard.lamps.size() >= 2 and yard.lamps.all(func(lamp): return world.local_lights.has(lamp)),
		"granary uses outdoor environment and lamp budget")
	var card := world.actor_cards.get(field.player.art.get_instance_id()) as Sprite3D
	check(card != null and card.shaded and (not ART.enabled() or card.has_node("InkContact")),
		"granary player receives the outdoor light and contact shading")
	check(card != null and card.material_overlay is ShaderMaterial
			and card.material_overlay.get_shader_parameter("portrait") == field.player.art.texture,
			"occluded pixels follow the player's current frame in the granary")
	world.cycle_time = 0.0
	if field.stage_is_boss:
		world.weather.current = world.WEATHER.Kind.SNOW
	else:
		world.weather.upcoming.push_front(world.WEATHER.Kind.SNOW)
		world.weather.next_weather()
	world.update_view(0.1)
	check(is_equal_approx(world.cycle_time, 0.1) and is_zero_approx(world.dusk_amount),
		"daylight advances in the granary")
	check(world.weather.snow.emitting and world.weather.snow_cover > 0.0 and
			is_equal_approx(yard.material_override.get_shader_parameter("snow_cover"), world.weather.snow_cover),
			"restored snowfall reaches the yard")
	check(world.dry_surface_at(room.get_center() * WORLD.UNITS_PER_PIXEL) == &"dirt",
		"the yard receives weather as dirt")


func _wilds_granary() -> void:
	var field = load("res://scenes/expedition_rebuild/greyford_wilds.tscn").instantiate()
	field.field_seed = 77
	root.add_child(field)
	await process_frame
	var world: WORLD
	if is_instance_valid(field.hd_view):
		world = field.hd_view.world_view
	else:
		world = WORLD.new()
		root.add_child(world)
		world.setup(field, null)
	var outdoor_lamps := world.local_lights.duplicate()
	var sky := world.atmosphere
	field._enter_chamber({"id":"test","key":field.active_key,"style":0,"position":field.player.position,"label":"首领"})
	world.update_view(0.0)
	_check_granary(field, world, field._rift_arena)
	check(world.ground_effect_overlay.position.is_equal_approx(WORLD.world_at(field._rift_arena.get_center())
			+ Vector3.UP * 0.035), "remote warning capture follows the yard")
	field._leave_chamber()
	world.update_view(0.0)
	await process_frame
	var player_card := world.actor_cards.get(field.player.art.get_instance_id()) as Sprite3D
	check(player_card != null and player_card.material_overlay == null, "retreat clears the granary silhouette")
	check(world.granary == null and world.local_lights == outdoor_lamps and world.camera.environment == null
			and world.atmosphere == sky and not world.has_node("AbandonedGranary"), "retreat restores the outdoor scene")
	if world.get_parent() == root:
		world.queue_free()
	field.queue_free()
	await process_frame


func _check_painted_village(scenery) -> void:
	check(scenery.projected_scenery.objects.size() >= 200, "playable village bulk scenery is projected")
	var kinds: Dictionary = {}
	for piece in scenery.projected_scenery.objects:
		kinds[piece.profile] = true
		check(not piece.source.visible and piece.art.visible and piece.transform == piece.source.transform,
			"single visible depth surface, with original anchor: %s" % piece.source.name)
	for profile: StringName in [&"canopy", &"bush", &"plant", &"stone", &"flat"]:
		check(kinds.has(profile), "village includes projected profile " + profile)
	for id in ["FishingHut", "RiversideHouse", "EastHouse", "BankHouse"]:
		check(scenery.full_layout.has_node(id + "/PaintedFacets"), "authored building projection " + id)
	print("VILLAGE_SCENERY projected=", scenery.projected_scenery.objects.size(), " profiles=", kinds.keys())


func _check_painted_arena(field, world: WORLD, id: String) -> void:
	var pieces := world.landscape.projected_scenery.objects
	# Backdrop-only extras use the same pipeline but are not gameplay props.
	var playable := pieces.filter(func(piece): return piece.occludes)
	check(not playable.is_empty(), id + " populates the shared depth renderer")
	check(playable.size() == field.props.size(), id + " maps every authored/generated active prop once")
	check(playable.all(func(piece):
		return not piece.source.visible and (piece.recipe.depth == 0.0 if piece.profile == &"flat" else piece.recipe.depth > 0.0)),
			id + " draws one surface per prop with the intended representation")
	print("STAGE_SCENERY ", id, " layout=", field.props.size(), " projected=", playable.size(), " total=", pieces.size())


func _has_volume(scope: Node3D, model := "") -> bool:
	for piece: MeshInstance3D in scope.find_children("*", "MeshInstance3D", true, false):
		if piece.is_visible_in_tree() and piece.has_meta("voxel_id") and piece.mesh is ArrayMesh \
				and (model.is_empty() or piece.get_meta("voxel_id") == model) and piece.get_aabb().get_volume() > 0.0:
			return true
	return false


func _check_hd_village(scenery) -> void:
	var art = scenery.voxel_village
	if not check(art != null and art.landmarks.size() == 15, "all village landmarks mounted"):
		return
	for id in art.landmarks:
		check(_has_volume(art.landmarks[id]), "visible village model " + id)
	for id in ["FishingHut", "RiversideHouse", "EastHouse", "BankHouse"]:
		var anchor = scenery.full_layout.get_node_or_null(id + "/VoxelLandmark")
		check(anchor != null and art.landmarks.get(id) == anchor and scenery.projected_scenery.mesh_groups.any(
			func(group): return group.anchor == anchor and group.has_voxels()), "building has its own occlusion group " + id)
	var cards: Array = scenery.full_layout.find_children("*", "Sprite3D", true, false)
	check(art.unmatched.is_empty() and not cards.any(func(card):
		return card.is_visible_in_tree() and card.texture != null and card.name != &"ContactShadow"),
		"no duplicate cards underneath village models")
	check(art.pine_count == 23 and art.lamp_count == 7 and art.crop_count == 65, "village vegetation and street lights mounted")


func _check_campaign(field, world: WORLD, id: String) -> void:
	# Both art settings use the campaign terrain theme and chunk-local occlusion.
	if not check(field.has_method("is_campaign_stream") and field.is_campaign_stream(), id + " uses campaign stream"):
		return
	var key: Vector2i = field.chunk_at(field.player.position)
	var art := field._chunk_art.get(key) as V5.PaintRoot
	if not check(art != null and art.get_parent() == world and art.is_visible_in_tree(), id + " entry chunk visible"):
		return
	var chunk: Dictionary = field.chunks[key]
	var floor_mesh := art.get_node_or_null("ContinuousWalkMaskGround") as MeshInstance3D
	if not check(floor_mesh != null and floor_mesh.mesh != null and floor_mesh.is_visible_in_tree(), id + " walk mask mesh"):
		return
	var mat := floor_mesh.material_override as ShaderMaterial
	check(chunk.campaign_region == id and mat != null and mat.shader == V5.WILD_SHADER
		and mat.get_shader_parameter("campaign_surface") == CATALOG.THEMES[id].surface, id + " regional ground")
	var extent := floor_mesh.mesh.get_aabb().size
	var size := Vector2(extent.x, extent.z)
	var center := Vector2(floor_mesh.global_position.x, floor_mesh.global_position.z)
	check(size.is_equal_approx(chunk.bounds.size * WORLD.UNITS_PER_PIXEL)
		and (center - size * 0.5).is_equal_approx(chunk.grid.origin * WORLD.UNITS_PER_PIXEL),
		id + " ground covers the full gameplay grid at its world origin")
	var groups := art.projection.mesh_groups
	check(not groups.is_empty() and groups.all(func(group): return art.is_ancestor_of(group.anchor)),
		id + " occluders belong to the visible chunk")
	for role in ["landmark", "boundary"]:
		var model := "campaign_v5/%s/%s" % [id, role]
		check(groups.any(func(group): return group.has_voxels() and _has_volume(group.anchor, model)),
			model + " has a visible model and a solid occluder")
	print("STAGE_SCENERY ", id, " chunk=", key, " groups=", groups.size())


func _check_hd_arena(field, world: WORLD, area: String) -> void:
	var land := world.landscape
	var groups := land.projected_scenery.mesh_groups
	var theme: Dictionary = CATALOG.THEMES[area]
	check(land.projected_scenery.objects.is_empty() and not groups.is_empty() and _has_volume(land.generated, theme.landmark),
		area + " arena uses solid regional scenery")
	# Tall brushes each own a fade group. Low brushes share instanced meshes.
	var headless := DisplayServer.get_name() == "headless"
	var low_positions: Array[Vector3] = []
	var instances := {}
	for batch: MultiMeshInstance3D in land.generated.find_children("*", "MultiMeshInstance3D", true, false):
		var model: String = batch.get_meta("voxel_id", "")
		if batch.is_visible_in_tree() and (model == theme.scatter or model in theme.bush):
			if headless:
				instances[model] = instances.get(model, 0) + batch.multimesh.instance_count
			else:
				for i in batch.multimesh.instance_count:
					low_positions.append(batch.multimesh.get_instance_transform(i).origin)
	var solids := 0
	var low_counts := {}
	for prop: Sprite2D in field.props:
		var path := prop.texture.resource_path
		var role: String = CATALOG.BRUSHES[path]
		var at := WORLD.world_at(prop.position)
		var model := CATALOG.model_for(theme, role, CATALOG.stamp(field.terrain_seed, prop.position, role))
		if CATALOG.FIT[role].get("low", false):
			if headless:
				var tile := WORLD.LANDSCAPE.LevelLayout.tile_at(prop.position, field.tiles, field.MAP)
				var paved := not tile.is_empty() and CATALOG.ground_weights(tile.texture, 0).b > 0.5
				if paved or prop.position.distance_to(field.MAP.get_center()) < 345.0:
					model = theme.scatter
				low_counts[model] = low_counts.get(model, 0) + 1
			else:
				check(low_positions.filter(func(p): return p.is_equal_approx(at)).size() == 1,
					area + " one low placement at " + str(at))
			continue
		solids += 1
		check(groups.any(func(group):
			return (group.anchor.position.is_equal_approx(at) and group.anchor.get_meta("brush_path", "") == path
				and group.has_voxels() and _has_volume(group.anchor, model))),
				area + " solid prop matches brush and anchor " + path)
	check(solids == groups.size(), area + " one group per solid gameplay prop")
	# The dummy renderer exposes counts but no transforms. Background bushes
	# share models with the gameplay bushes. Only the court scatter is exclusive.
	for model in low_counts:
		var count: int = instances.get(model, 0)
		check(count == low_counts[model] if model == theme.scatter else count >= low_counts[model],
			"%s %s needs %d instances, got %d" % [area, model, low_counts[model], count])
	print("STAGE_SCENERY ", area, "_boss layout=", field.props.size(), " groups=", groups.size())
