extends SceneTree
## Run twice with -- --migration-test --hd2d-art and -- --migration-test --classic-art.
## Uses the production level catalog and real V5 generation, without opening a save.
## Add --region-sweep to repeat the infinite fields and wilderness with eight
## additional seeds, including the west and north sides of the origin.

const ART := preload("res://scripts/hd2d/art_direction.gd")
const CATALOG := preload("res://scripts/hd2d/regions/catalog.gd")
const PROPS := preload("res://scripts/hd2d/regions/props.gd")
const LAND := preload("res://scripts/hd_battle_landscape.gd")
const LEVELS := preload("res://levels/catalog.tres")
const ENTRY := preload("res://scripts/levels/level_entry.gd")
const PRESET := preload("res://levels/preset.gd")
const LAYOUT := preload("res://scripts/level_layout.gd")
const STREAM := preload("res://scripts/infinite_field_layout.gd")
const TERRAIN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const V5 := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const GRANARY := preload("res://scripts/hd2d/abandoned_granary.gd")
const UNIT := 0.01

class Stage extends Node3D:
	var field: Node2D
	var camera: Camera3D

var checks := 0
var failures := 0
var sampled := 0
var completed := 0
var chambers := 0
var bridges := 0
var v5_done := false


func _initialize() -> void:
	_run.call_deferred()


func check(ok: bool, detail: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)
	return ok


func _run() -> void:
	if "--migration-test" not in OS.get_cmdline_user_args():
		push_error("Use -- --migration-test")
		quit(2)
		return
	var count := 0
	for entry: ENTRY in LEVELS.entries:
		if entry.layout is PRESET:
			_battle(entry)
			count += 1
	check(completed == count and count == 2 * CATALOG.THEMES.size() + 1, "normal and Boss layout per theme plus patrol")
	if ART.enabled():
		_extras()
		check(chambers == 3, "all hunter chamber identities exercised")
	_wilds()
	check(v5_done and (not ART.enabled() or bridges >= 2), "wilderness and bridge checks completed")
	if "--region-sweep" in OS.get_cmdline_user_args():
		for terrain_seed in [0, 1, 7, 42, 127, 4096, 8831, 120615]:
			var before := completed
			var cells := sampled
			var failed := failures
			for entry: ENTRY in LEVELS.entries:
				if entry.layout is PRESET and entry.layout.infinite:
					_battle(entry,terrain_seed)
			check(completed == before + CATALOG.THEMES.size() + 1, "infinite maps including patrol at seed %d" % terrain_seed)
			v5_done = false
			_wilds(terrain_seed,true)
			check(v5_done, "wilderness at seed %d" % terrain_seed)
			print("SWEEP seed=", terrain_seed, " maps=",completed-before," cells=",sampled-cells," failures=",failures-failed)
			await process_frame
	await process_frame
	print("HD2D REGIONS %d/%d pass. HD=%s V5 cells=%d" % [checks - failures, checks, ART.enabled(), sampled])
	quit(int(failures > 0))


func _battle(entry: ENTRY, terrain_seed := -1) -> void:
	var preset := entry.layout as PRESET
	var label := String(entry.level_id)
	var theme := CATALOG.theme_for(preset)
	check(CATALOG.THEMES.has(String(preset.theme_id)), label + " has a mapped theme")
	if entry.level_id == &"greyford_01_boss":
		_granary(entry)
		return
	for brush in preset.palette:
		if brush.ground:
			check(CATALOG.ground_weights(brush.texture, 0).a == 0, label + " known surface " + brush.display_name)
			continue
		var role: String = CATALOG.BRUSHES.get(brush.texture.resource_path, "")
		if not check(CATALOG.FIT.has(role), label + " brush " + brush.display_name):
			continue
		if ART.enabled():
			var variants: Array = theme.get(role, [CATALOG.model_for(theme, role, 0)])
			for model: String in variants:
				var mesh := PROPS.VOX.mesh(model)
				check(mesh != null and mesh.get_surface_count() == 1 and mesh.get_aabb().get_volume() > 0,
						label + " available solid " + model)
	var key := Vector2i(-1, 2)
	var data: Dictionary
	if preset.infinite:
		var stream := STREAM.new()
		stream.setup(preset, preset.preview_seed if terrain_seed < 0 else terrain_seed, entry.level_id, entry.spawn_position)
		data = stream.build_chunk(key)
	else:
		data = LAYOUT.build(preset, preset.preview_seed, PRESET.MAP_BOUNDS, entry.spawn_position)
	if not check(data.error == "" and not data.props.is_empty(), label + " generated " + data.error):
		return
	var before := hash(data)
	var sources: Array[Sprite2D] = []
	for item: Dictionary in data.props:
		var source := Sprite2D.new()
		source.texture = item.texture
		source.scale = item.size / source.texture.get_size()
		source.position = item.position
		source.offset.y = -source.texture.get_height() * item.foot_fraction
		sources.append(source)
	var land := LAND.new()
	root.add_child(land)
	land.grass_settings = preset
	if preset.infinite:
		land.sync_chunks({key: data}, {key: sources})
		var first := _placements(land.generated)
		land.sync_chunks({}, {})
		check(land.projected_scenery.mesh_groups.is_empty() and land.projected_scenery.objects.is_empty(),
				label + " unload detaches all projection scopes")
		land.sync_chunks({key: data}, {key: sources})
		check(_placements(land.generated) == first, label + " deterministic placements after reload")
	else:
		land.rebuild(data.tiles, sources, PRESET.MAP_BOUNDS, preset.preview_seed)
		var ground := land.generated.get_node("BattleGround") as MeshInstance3D
		var mat := ground.material_override as ShaderMaterial
		if ART.enabled():
			check(mat.shader == LAND.FIELD_SHADER and mat.get_shader_parameter("region") == theme.surface,
					label + " correct regional ground")
			check(_has_model(land.generated, theme.landmark), label + " perimeter landmark")
			for stand: Array in theme.stands:
				check(_has_model(land.generated,stand[0]), label + " court feature " + stand[0])
			var scatter := 0
			for group: MultiMeshInstance3D in land.generated.find_children("*","MultiMeshInstance3D",true,false):
				if group.get_meta("voxel_id","") != theme.scatter:
					continue
				var batch := group.multimesh
				for n in batch.instance_count:
					var floor_box := batch.get_instance_transform(n) * batch.mesh.get_aabb()
					if floor_box.end.y < .014 and floor_box.position.y >= 0.:
						scatter += 1
			check(scatter > 0, label + " fallen material below hazard markings")
		else:
			check(mat.shader == LAND.GROUND_SHADER, label + " original ground")
	if ART.enabled():
		check(land.projected_scenery.objects.is_empty(), label + " all stock brushes resolved")
		check(not land.projected_scenery.mesh_groups.is_empty(), label + " occlusion groups")
		check(land.generated.find_children("*", "Sprite3D", true, false).is_empty(), label + " no stranded cards")
	else:
		check(land.projected_scenery.mesh_groups.is_empty() and not land.projected_scenery.objects.is_empty(),
				label + " original projected props")
	check(hash(data) == before, label + " layout, positions and collision unchanged")
	for sprite in sources:
		sprite.free()
	land.free()
	completed += 1


func _granary(entry: ENTRY) -> void:
	var preset := entry.layout as PRESET
	var data := LAYOUT.build(preset, preset.preview_seed, PRESET.MAP_BOUNDS, entry.spawn_position)
	if not check(data.error == "" and data.tiles.size() == 1 and data.props.is_empty(), "granary uses a single unobstructed floor"):
		return
	var tile: Dictionary = data.tiles.front()
	check(tile.rect == PRESET.MAP_BOUNDS and CATALOG.ground_weights(tile.texture, 0) == Color(0, 1, 0, 0),
			"granary editor layout uses the shared dirt brush")
	check(not tile.grass and tile.surface == &"dirt", "granary floor has no meadow and uses dirt footsteps")
	var before := hash(data)
	var floor_mesh := GRANARY.new()
	root.add_child(floor_mesh)
	var room := preset.playable_bounds()
	floor_mesh.configure(room, UNIT)
	var mat := floor_mesh.material_override as ShaderMaterial
	check(floor_mesh.mesh is ArrayMesh and floor_mesh.get_aabb().size.y > 1.0 and mat != null and mat.shader == GRANARY.INK,
			"granary has a single lit relief mesh for the court and hills")
	for id in ["regions/granary", "regions/granary_mill", "regions/cart", "regions/hay", "common/fence"]:
		var model := PROPS.VOX.mesh(id)
		check(_has_model(floor_mesh, id) and model.get_surface_count() == 1 and model.has_meta("solid_cells"),
				"granary uses baked voxel geometry for " + id)
	var barn := floor_mesh.get_node("granary") as MeshInstance3D
	var box := barn.transform * barn.get_aabb()
	check(box.size.z > 2.0 and box.end.z < -room.size.y * UNIT * 0.5 and barn.material_override == PROPS.VOX.material(),
			"barn and its overhang occupy real depth behind the north edge")
	check(floor_mesh.projection.mesh_groups.size() > 0 and floor_mesh.projection.mesh_groups.all(
			func(group): return group.has_voxels()), "front rails and lamps use solid occlusion")
	check(floor_mesh.find_children("*", "CollisionObject3D", true, false).is_empty()
			and floor_mesh.find_children("*", "Sprite3D", true, false).is_empty(),
			"granary scenery adds no colliders or image cards")
	check(Vector2(floor_mesh.position.x, floor_mesh.position.z).is_equal_approx(room.get_center() * UNIT)
			and mat != null and mat.get_shader_parameter("half_room").is_equal_approx(room.size * UNIT * 0.5),
			"granary projection matches playable bounds")
	check(hash(data) == before, "granary rendering preserves the layout")
	floor_mesh.free()
	completed += 1


func _has_model(scope: Node, id: String) -> bool:
	for node in scope.find_children("*", "MeshInstance3D", true, false):
		if node.get_meta("voxel_id", "") == id:
			return true
	return false


func _placements(scope: Node) -> Array:
	var result := []
	for node: MeshInstance3D in scope.find_children("*", "MeshInstance3D", true, false):
		if node.has_meta("voxel_id"):
			result.append([node.get_meta("voxel_id"), node.global_transform])
	for node: MultiMeshInstance3D in scope.find_children("*", "MultiMeshInstance3D", true, false):
		if node.has_meta("voxel_id"):
			result.append([node.get_meta("voxel_id"), node.multimesh.instance_count])
	return result


func _extras() -> void:
	var lists := CATALOG.OUTPOSTS.values() + CATALOG.POST_VARIANTS.values()
	for slots: Array in lists:
		for spec: Array in slots:
			var model: String = spec[0]
			var mesh := PROPS.VOX.mesh(model)
			if not check(mesh != null and mesh.get_surface_count() == 1, "outpost model " + model):
				continue
			var size: Vector3 = spec[1]
			var base := mesh.get_aabb().size
			var width := size.x if size.x > 0 else base.x * size.y / base.y
			var depth := size.z if size.z > 0 else base.z * size.y / base.y
			check(maxf(width + 0.053*depth, depth + 0.053*width) < 1.20, "plinth margin " + model)
	var land := LAND.new()
	root.add_child(land)
	var bounds := PRESET.MAP_BOUNDS
	var custom := preload("res://art/village_v2/block1_sw/tile_stone_bank.png")
	var sprite := Sprite2D.new()
	sprite.texture = custom
	land.practice = true
	land.rebuild([{"texture":custom, "rect":bounds}], [sprite], bounds, 681)
	var ground := land.generated.get_node("BattleGround") as MeshInstance3D
	var mat := ground.material_override as ShaderMaterial
	check(mat.get_shader_parameter("practice") and not mat.get_shader_parameter("arena"), "practice inlay only")
	var meadow := func(_at: Vector2) -> float: return 0.0
	check(not is_finite(LAND._practice_height(Vector2.ZERO, Vector2.ZERO, meadow))
			and LAND._practice_height(Vector2(3.2,0), Vector2.ZERO, meadow) == 0.0,
			"practice pad clear, grass retained at rim")
	var court_tiles := [{"rect":bounds, "grass":true}]
	var seat := bounds.get_center() * UNIT
	check(not is_finite(LAND._meadow_height(seat, court_tiles, bounds, false, true)),
			"boss arena stays clear on an all-grass layout")
	var route := [{"rect":bounds, "grass":false}]
	check(not is_finite(LAND._meadow_height(Vector2(1,1), route, bounds, false, false)),
			"no spreading into non-grass brushes")
	check(land.terrain_sets.size() == 1 and land.projected_scenery.objects.size() == 1,
			"unmapped editor props and textures retain authored art")
	land.show_objective(Vector3.ZERO)
	var supply := land.objective_prop
	land.show_objective(Vector3(3.0, 0.72, 2.0))
	check(land.objective_prop == supply and supply.position == Vector3(3.0, 0.72, 2.0), "supply follows surface")
	land.clear_objective()
	check(land.projected_scenery.mesh_groups.is_empty(), "objective unload")
	sprite.free()
	land.free()
	var host := Node3D.new()
	root.add_child(host)
	var projection := PROPS.PROJECTION.new()
	var floor_at := func(x: float, _z: float) -> float: return x * 0.02
	seed(7643)
	var expected := randi()
	seed(7643)
	for role: String in CATALOG.TRAIL:
		var anchor := Node3D.new()
		host.add_child(anchor)
		anchor.position.x = 0.0 if role == "crate_stack" else 8.0
		var width := 0.96 if role == "crate_stack" else 1.43
		var stamp := CATALOG.stamp(92, Vector2.ZERO, role)
		var ok := V5.VOXELS.trail(anchor, projection, role, Vector2(width, 0.48), floor_at, stamp)
		check(ok and anchor.get_child_count() > 0, "trail " + role)
	check(expected == randi(), "art did not advance gameplay RNG")
	projection.update(Vector3(-0.24, 0.19, 2.0), Vector3(-0.24, 0.0, -1.0), 0.29, 1.0)
	for group in projection.mesh_groups:
		if group.anchor.position.x != 0.0:
			check(group.group_fade.coverage == 1.0, "distant object stays opaque")
			continue
		check(group.group_fade.coverage < 1.0, "sight line hits a single crate")
		for piece: MeshInstance3D in group.anchor.get_children():
			check(piece.has_node("StableShadow") and piece.material_override.shader == PROPS.VOX.FADE,
					"entire stack fades with shadow preserved")
	projection.update(Vector3(-0.24, 0.19, 2.0), Vector3(3.0, 0.0, -1.0), 0.29, 1.0)
	for group in projection.mesh_groups:
		check(group.group_fade.coverage == 1.0, "full recovery")
	host.free()
	for realm in 3:
		var court := Node3D.new()
		root.add_child(court)
		V5.VOXELS.arena(court, Vector2(10.70, 7.70), realm)
		check(court.has_node("RiftCourt") and _has_model(court, "regions/beacon"), "hunter court %d" % realm)
		court.free()
		chambers += 1


func _wilds(terrain_seed := 26, sweep := false) -> void:
	var stage := Stage.new()
	root.add_child(stage)
	var center := TERRAIN.generate(terrain_seed, Vector2i.ZERO)
	var first := _chunk(stage, center, true)
	if ART.enabled():
		for dir: Vector2i in TERRAIN.CARDINAL if sweep else [Vector2i.RIGHT]:
			var neighbour := TERRAIN.generate(terrain_seed, dir)
			var other := _chunk(stage, neighbour, false)
			var sealed := true
			for i in TERRAIN.W:
				var edge := TERRAIN.W - 1
				var a := i * TERRAIN.W + (edge if dir.x > 0 else 0) if dir.x else i + (edge * TERRAIN.W if dir.y > 0 else 0)
				var b := a - (dir.x + dir.y * TERRAIN.W) * edge
				sealed = sealed and absf(first[a] - other[b]) < 0.001
			check(sealed, "identical edge heights at %s for seed %d" % [dir,terrain_seed])
	var covered := {"plain": true}
	var shallow := {}
	for y in range(-5, 6):
		for x in range(-5, 6):
			var key := Vector2i(x, y)
			var name := TERRAIN.biome_at(terrain_seed, key)
			if covered.has(name) and name != "valley":
				continue
			if name == "valley" and covered.has(name) and covered.has("canyon_x") and covered.has("canyon_z") \
					and (not ART.enabled() or shallow.size() == 2):
				continue
			var chunk := TERRAIN.generate(terrain_seed, key)
			if chunk.canyon:
				name = "canyon_x" if chunk.bridge_axis.x else "canyon_z"
			elif name == "valley" and ART.enabled() and not shallow.has(chunk.bridge_axis):
				shallow[chunk.bridge_axis] = true
				_chunk(stage, chunk, false)
				covered[name] = true
				continue
			if not covered.has(name):
				_chunk(stage, chunk, false)
				covered[name] = true
	check(covered.size() == TERRAIN.TYPES.size() + 4, "all wilderness profiles and bridge orientations: " + str(covered))
	if ART.enabled():
		check(shallow.size() == 2, "both orientations of the low river crossing")
	stage.free()
	v5_done = true


func _chunk(stage: Stage, chunk: Dictionary, repeat: bool) -> PackedFloat32Array:
	var label := str(chunk.seed, " ", chunk.key, " ", chunk.biome)
	var untouched := hash(chunk)
	var prep := V5.prepare_ground(chunk, UNIT)
	var levels := PackedFloat32Array()
	if ART.enabled():
		levels = prep.boundary.levels
		var valid := true
		var grid: Dictionary = chunk.grid
		var elevation: PackedFloat32Array = grid.get("height_px", PackedFloat32Array())
		for i in levels.size():
			var y := elevation[i] * UNIT if not elevation.is_empty() else 0.0
			if grid.open[i] and levels[i] >= y:
				valid = false
		sampled += levels.size()
		check(valid and levels.size() == grid.open.size(), label + " no raised blocks on open routes")
	else:
		check(prep.boundary.has("paper") and not prep.boundary.has("levels"), label + " original painted boundary")
	var painter := V5.new()
	var host := painter.begin_chunk(stage, chunk, UNIT, prep)
	while not painter.paint_next():
		pass
	var ground := host.get_node("ContinuousWalkMaskGround") as MeshInstance3D
	check((ground.material_override.shader == V5.WILD_SHADER) == ART.enabled(), label + " active ground variant")
	if ART.enabled():
		check(host.has_node("VoxelEscarpment/StableShadow"), label + " layered cliffs")
		check(host.find_children("SoftGroundCover*", "MeshInstance3D", true, false).is_empty(),
				label + " only the shared interactive voxel grass")
		check(host.find_children("*", "Sprite3D", true, false).is_empty(), label + " complete voxel coverage")
		_cover(chunk,prep,label)
		if CATALOG.OUTPOSTS.has(chunk.biome):
			_outposts(host, chunk, prep, label)
		if chunk.canyon:
			check(prep.chasm.size() == 2 * chunk.grid.open.size(), label + " packed chasm and bridge channels")
			_bridge(host, chunk.grid, chunk.bridge_axis, label, false)
		elif chunk.biome == "valley" and check(not prep.boundary.ford.is_empty(), label + " shallow deck"):
			var ford: Dictionary = prep.boundary.ford
			_bridge(host, ford, chunk.bridge_axis, label, true)
			var legal := true
			for i in ford.bridge.size():
				if (ford.bridge[i] and not chunk.grid.open[i]) or (ford.gorge[i] and chunk.grid.open[i]):
					legal = false
			check(legal and not chunk.grid.bridge.has(1), label + " shallow deck stays on legal ground and does not write the source mask")
			for mark: Dictionary in chunk.landmarks:
				if mark.has("crossing_role"):
					var p := Vector2i(((mark.center-ford.origin)/ford.cell_size).floor())
					check(ford.bridge[p.y*ford.size.x+p.x] == 1, label + " timber under " + mark.crossing_role)
		if repeat:
			var sync := V5.build_chunk(stage, chunk, UNIT)
			check(_placements(host) == _placements(sync), label + " incremental and synchronous render match")
			sync.free()
	check(hash(chunk) == untouched, label + " navigation, encounters and marks unchanged")
	host.free()
	return levels


func _cover(chunk: Dictionary, prep: Dictionary, label: String) -> void:
	var grid: Dictionary = prep.boundary.ford if not prep.boundary.ford.is_empty() else chunk.grid
	var clumps: PackedVector3Array = prep.boundary.clumps
	var again := V5.VOXELS._clumps(chunk,grid,prep.wet,prep.paths,UNIT)
	check(again == clumps and clumps.size() <= CATALOG.COVER_LIMIT*2, label + " stable bounded leaf clumps")
	var legal := true
	var at_ground := true
	var deck: PackedByteArray = grid.get("bridge",PackedByteArray())
	for i in range(0,clumps.size(),2):
		var pt := clumps[i]
		var local := Vector2(pt.x,pt.z)/UNIT
		var cell := Vector2i((local/grid.cell_size).floor())
		var j: int = cell.x+cell.y*grid.size.x
		if not grid.open[j] or prep.wet[j] > 0.10 or prep.paths[j] > 0.18 or (not deck.is_empty() and deck[j]):
			legal = false
		var y := V5.SURFACE.sample_grid(grid,grid.origin+local)*UNIT
		if absf(y-pt.y-0.015) > 0.0005 or clumps[i+1].y > 0.21:
			at_ground = false
	check(legal and at_ground, label + " clumps follow slope and avoid roads, court and wet deck")
	var count := 0
	var stable := true
	for post: Dictionary in prep.boundary.posts:
		if not post.has("shelf"):
			continue
		count += 1
		var cell: Vector2i = post.cell
		for dz in range(-2,3):
			for dx in range(-2,3):
				var j: int = cell.x+dx+(cell.y+dz)*grid.size.x
				if grid.open[j] or not is_equal_approx(prep.boundary.levels[j],float(post.at.y)+0.012):
					stable = false
	check(stable and count <= CATALOG.CAP_LIMIT, label + " secondary silhouettes only on sealed plinths")


func _outposts(host: Node3D, chunk: Dictionary, prep: Dictionary, label: String) -> void:
	var grid: Dictionary = chunk.grid
	var levels: PackedFloat32Array = prep.boundary.levels
	var model: String = CATALOG.OUTPOSTS[chunk.biome][0][0]
	check(not prep.boundary.posts.is_empty() and _has_model(host, model), label + " " + model)
	var stable := true
	var clear := true
	for post: Dictionary in prep.boundary.posts:
		var point: Vector2i = post.cell
		for dz in range(-2, 3):
			for dx in range(-2, 3):
				var index := point.x + dx + (point.y + dz) * TERRAIN.W
				if grid.open[index] or not is_equal_approx(levels[index], float(post.at.y) + 0.012):
					stable = false
		for anchor in host.get_children():
			if not anchor is Node3D or not String(anchor.name).begins_with("Voxel_"):
				continue
			var delta: Vector3 = anchor.position - post.at
			if not delta.is_zero_approx() and Vector2(delta.x, delta.z).length_squared() < 1.45 * 1.45:
				clear = false
	check(stable, label + " every post stands on a sealed and level rock cap")
	check(clear, label + " no trees or outcrops intersect the outpost")
	if chunk.major_event:
		var site: Dictionary = chunk.sites[0]
		var seats := PackedVector2Array([site.position])
		seats.append_array(PackedVector2Array(site.placements))
		var ground := host.get_node("ContinuousWalkMaskGround") as MeshInstance3D
		var sockets: PackedVector3Array = ground.material_override.get_shader_parameter("courts")
		var fitted := sockets.size() == seats.size()
		for i in mini(seats.size(),sockets.size()):
			var center := Vector2(sockets[i].x,sockets[i].y)
			var radius := float(site.hub_radius if i == 0 else site.pad_radius)*(0.91 if i == 0 else 0.73)*UNIT
			if not center.is_equal_approx((seats[i]-grid.origin)*UNIT) or not is_equal_approx(sockets[i].z,radius):
				fitted = false
		check(fitted, label + " every paving inlay follows a real event socket")
		for anchor in seats:
			var cell := Vector2i(((anchor - grid.origin) / grid.cell_size).floor())
			var i := cell.x + cell.y * TERRAIN.W
			check(grid.open[i] and prep.pixels[i*4+1] == 255 and prep.paths[i] == 1.0,
					label + " reserved court has a clear stone floor at " + str(cell))


func _bridge(host: Node3D, grid: Dictionary, along: Vector2i, label: String, low: bool) -> void:
	var seen := PackedByteArray()
	seen.resize(grid.bridge.size())
	var across := Vector2i(along.y, along.x)
	var spans := V5.VOXELS.bridge_spans(grid, along)
	var count := 0
	for plank in spans:
		count += ceili(plank.z / 3.0) if low else 1
		for j in plank.z:
			var cell := Vector2i(plank.x, plank.y) + across * j
			seen[cell.x + cell.y * TERRAIN.W] += 1
	check(seen == grid.bridge, label + " exactly one plank over every deck cell")
	var path := "CausewayTimbers" if low else "HighBridgeTimbers"
	var rendered := 0
	var batches := 0
	var fit := true
	for id: String in CATALOG.DECK:
		var deck := host.get_node_or_null(path + "/Cluster_"+id.get_file()) as MultiMeshInstance3D
		if not deck:
			continue
		batches += 1
		rendered += deck.multimesh.instance_count
		if not low:
			continue
		var width := deck.multimesh.mesh.get_aabb().size
		for i in deck.multimesh.instance_count:
			var transform := deck.multimesh.get_instance_transform(i)
			for x: float in [-0.5, 0.0, 0.5]:
				for z: float in [-0.5, 0.0, 0.5]:
					var p := transform * Vector3(width.x*x, 0, width.z*z)
					var floor_y := V5.SURFACE.sample_grid(grid, grid.origin + Vector2(p.x, p.z) / UNIT) * UNIT
					if p.y < floor_y or p.y > floor_y + 0.014:
						fit = false
	check(rendered == count and batches >= 2 and _has_model(host, "regions/post")
			and _has_model(host, "regions/abutment") and _has_model(host, "regions/rail"),
			label + " weathered deck variations, end stones and solid trusses")
	if low:
		check(fit, label + " causeway follows sloping ground below telegraphs")
	bridges += 1
