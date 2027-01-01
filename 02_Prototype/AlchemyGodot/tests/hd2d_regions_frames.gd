extends SceneTree
## Production battle scenes. Set HD_FRAMES to an absolute output directory.
## Optional HD_LEVEL restricts the run to a level ID or "skill_test".
## Use a real renderer and -- --migration-test.

const LEVELS := preload("res://levels/catalog.tres")
const ENTRY := preload("res://scripts/levels/level_entry.gd")
const PRESET := preload("res://levels/preset.gd")
const TERRAIN := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const V5 := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const WORLD := preload("res://scripts/hd_battle_world.gd")
const PROJECTION := preload("res://scripts/projected_scenery/world_projection.gd")
const HERO := preload("res://scripts/lilita.gd")
const WILD_SEED := 26

var destination := ""
var only := ""
var failures := 0
var shots := 0
var occluders := 0
var field
var world: WORLD


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	destination = OS.get_environment("HD_FRAMES").replace("\\", "/")
	only = OS.get_environment("HD_LEVEL")
	if "--migration-test" not in OS.get_cmdline_user_args() or not destination.is_absolute_path() \
			or DisplayServer.get_name() == "headless":
		push_error("Requires a renderer, absolute HD_FRAMES and -- --migration-test")
		quit(2)
		return
	if DirAccess.make_dir_recursive_absolute(destination.path_join("world")) != OK:
		push_error("Cannot open frame directory")
		quit(2)
		return
	if "--full-hd" in OS.get_cmdline_user_args():
		root.size = Vector2i(1920,1080)
		await process_frame
	for entry: ENTRY in LEVELS.entries:
		var label := String(entry.level_id)
		if not entry.layout is PRESET or (not only.is_empty() and only != label):
			continue
		if await _load_stage(entry.scene_path, entry.layout.preview_seed):
			await _shot(label, field.player.position, WORLD.ViewAngle.MID)
			if entry.layout.infinite:
				var at: Vector2 = field.player.position
				if field.has_method("is_campaign_stream"):
					var home: Dictionary = field.chunks[Vector2i.ZERO]
					# Road and manor layouts can have no large central landmark.
					var verge := at + Vector2(160, 260)
					if not home.landmarks.is_empty():
						var landmark: Dictionary = home.landmarks.front()
						verge = landmark.center + Vector2.DOWN * (landmark.bounds.size.y * 0.5 + 91)
					at = _walkable(home, verge)
				else:
					var chunk: Dictionary = field.infinite_layout.active_chunks[Vector2i.ZERO]
					for item: Dictionary in chunk.props:
						if item.role in ["hay", "ruin", "hedge", "stele", "lamp"]:
							at = _near_prop(item.position, chunk.props)
							break
				await _shot(label + "-verge", at, WORLD.ViewAngle.LOW, 21.5 if label == "capital_05" else 2.0)
			else:
				await _shot(label + "-low", field.player.position, WORLD.ViewAngle.LOW)
				if label == "greyford_01_boss":
					await _shot(label + "-dusk", field.player.position, WORLD.ViewAngle.MID, WORLD.DUSK_AT_SECONDS)
					var south := world.granary.bounds.get_center() + Vector2(157, world.granary.bounds.size.y * 0.5 - 18)
					await _shot(label + "-south", south, WORLD.ViewAngle.LOW, WORLD.NIGHT_AT_SECONDS)
					await _shot(label + "-overhead", south, WORLD.ViewAngle.OVERHEAD)
		await _unload()
	if only.is_empty() or only == "skill_test":
		if await _load_stage("res://scenes/skill_test_stage.tscn", 120):
			await _shot("skill_test", field.player.position, WORLD.ViewAngle.MID)
		await _unload()
	if only.is_empty() or only == "greyford_wilds":
		if await _load_stage("res://scenes/levels/greyford_wilds.tscn", WILD_SEED):
			await _wilds()
		await _unload()
	# Dummy audio still runs on its own clock even with --fixed-fps.
	var release := Time.get_ticks_msec() + 180
	while Time.get_ticks_msec() < release:
		OS.delay_msec(4)
		await process_frame
	print("REGIONS FRAMES shots=", shots, " failures=", failures, " solid occluders=", occluders)
	quit(int(failures > 0 or shots == 0))


func _load_stage(path: String, fixed_seed: int) -> bool:
	seed(fixed_seed)
	field = (load(path) as PackedScene).instantiate()
	field.field_seed = fixed_seed
	root.add_child(field)
	current_scene = field
	# Only the view advances. Simulation time, enemy spawns, actor movement,
	# weather, camera and RNG cannot depend on shader compilation time.
	field.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	if not is_instance_valid(field.hd_view) or not is_instance_valid(field.hd_view.world_view):
		failures += 1
		push_error("No battle renderer: " + path)
		return false
	world = field.hd_view.world_view
	world.preview_environment_paused = true
	return true


func _unload() -> void:
	current_scene = null
	field.queue_free()
	world = null
	await process_frame
	await process_frame


func _shot(label: String, at: Vector2, angle: WORLD.ViewAngle, hour := 2.0) -> void:
	field.player.position = at
	if field.is_infinite_field():
		field.stream_field()
	field.update_camera(0.0)
	world.cycle_time = hour
	world.update_time_of_day(0.0)
	world.view_angle = angle
	field.hd_view._process(0.0)
	if field.has_method("_resident_keys") and field.arena_gate.is_empty():
		# Use the production camera footprint. An isolated single chunk cuts
		# through the low camera's far rays and can hide a bad stream seam.
		var floor_area: PackedVector2Array = field._camera_residency_view()
		var required: Array = field._resident_keys(at, floor_area)
		for key: Vector2i in required:
			_visit(key)
		for key: Vector2i in field.chunks.keys():
			if not required.has(key):
				field._retire_chunk(key)
	# Drain the near grass patches and settle all fades at this exact pose.
	for i in 26:
		field.hd_view._process(1.0 / 32.0)
	_check_view(label, world.landscape.projected_scenery)
	if world.granary:
		_check_view(label, world.granary.projection)
	for child in world.get_children():
		if child is V5.PaintRoot:
			child._process(1.0)
			if child.is_visible_in_tree():
				_check_view(label, child.projection)
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	var screenshot := root.get_texture().get_image()
	var clean := world.get_viewport().get_texture().get_image()
	var ok := screenshot.save_png(destination.path_join(label + ".png")) == OK
	ok = ok and clean.save_png(destination.path_join("world").path_join(label + ".png")) == OK
	if not ok:
		failures += 1
		push_error("Cannot save " + label)
	shots += 1
	print("REGION ", label, " seed=", field.field_seed, " at=", at,
			" surface=", world.surface_at(at).y, " view=", int(angle),
			" calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			" primitives=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))


func _check_view(label: String, projection: PROJECTION) -> void:
	if projection.mesh_groups.is_empty():
		return
	# Independently trace through the tilted in-game sprite, including the hem.
	# At the manor two crowns can overlap at different heights in the same view.
	var actor: Sprite3D = world.actor_cards[field.player.art.get_instance_id()]
	var points: Array[Vector3] = []
	for fraction in [.16, .33, .51, .73, .89]:
		points.append(actor.to_global(Vector3.UP * actor.pixel_size * HERO.STANDING_HEIGHT * fraction))
	for group in projection.mesh_groups:
		if not group.has_voxels() or not group.blocks(world.camera.global_position, points):
			continue
		occluders += 1
		if group.group_fade.coverage > group.group_fade.occluded_coverage + 0.001:
			failures += 1
			push_error("%s: %s still covers the actor" % [label, group.anchor.name])


func _near_prop(at: Vector2, props: Array) -> Vector2:
	for offset: Vector2 in [Vector2(0, 129), Vector2(-80, 115), Vector2(80, 115), Vector2(0, 165)]:
		var clear := true
		for item: Dictionary in props:
			if item.collision == Vector2.ZERO:
				continue
			var box := Rect2(item.position - item.collision * 0.5, item.collision)
			if box.grow(22.0).has_point(at + offset):
				clear = false
				break
		if clear:
			return at + offset
	return field.spawn_position


func _visit(key: Vector2i, ready: Dictionary = {}) -> Dictionary:
	var chunk: Dictionary = field._load_chunk(key, ready)
	if not field._chunk_art.has(key):
		field._chunk_art[key] = V5.build_chunk(world, chunk, world.UNITS_PER_PIXEL)
	return chunk


func _wilds() -> void:
	var home := _visit(Vector2i.ZERO)
	await _shot("wilds-00-entry", field.player.position, WORLD.ViewAngle.MID)
	for mark: Dictionary in home.terrain_marks:
		if mark.kind in ["giant_tree", "giant_oak"]:
			var point: Vector2 = mark.center + Vector2(0, mark.bounds.size.y * 0.5 + 91)
			await _shot("wilds-01-elder", _walkable(home, point), WORLD.ViewAngle.LOW)
			break
	var seen := {"plain":true}
	var ramp := false
	var cliff := false
	for y in range(-5, 6):
		for x in range(-5, 6):
			var key := Vector2i(x, y)
			var kind := TERRAIN.biome_at(WILD_SEED, key)
			if kind == "valley":
				if seen.has("valley") and seen.has("bridge-x") and seen.has("bridge-z"):
					continue
			elif seen.has(kind):
				continue
			var chunk := TERRAIN.generate(WILD_SEED, key)
			if chunk.canyon:
				kind = "bridge-x" if chunk.bridge_axis.x else "bridge-z"
			if seen.has(kind):
				continue
			seen[kind] = true
			chunk = _visit(key, chunk)
			if kind.begins_with("bridge") or kind == "valley":
				for mark: Dictionary in chunk.landmarks:
					if not mark.has("crossing_role"):
						continue
					var label := "wilds-" + kind + "-" + String(mark.crossing_role)
					await _shot(label, mark.center, WORLD.ViewAngle.MID)
				if chunk.canyon and not cliff:
					cliff = await _relief(chunk, true)
			else:
				var point: Vector2 = chunk.grid.origin + Vector2.ONE * TERRAIN.SPAN * 0.5
				await _shot("wilds-" + kind, _walkable(chunk, point), WORLD.ViewAngle.MID)
			if not ramp and kind in ["fishbone", "valley", "maze"]:
				ramp = await _relief(chunk, false)
	if not ramp or not cliff or seen.size() != TERRAIN.TYPES.size() + 4:
		failures += 1
		push_error("Missing a terrain sample: " + str(seen))
	var hunting := Vector2i(-5, -5)
	_visit(hunting)
	preload("wilds_hunt_fixture.gd").visit(field, hunting)
	if field.boss_gates.has(hunting):
		var gate: Dictionary = field.boss_gates[hunting]
		var approach: Vector2 = gate.position + Vector2(0, 82)
		field.player.position = approach
		field._sync_gate_art()
		if not field._gate_art.has(hunting):
			failures += 1
			push_error("Hunt arch did not mount")
			return
		var opening = field._gate_art[hunting].get_node("Threshold")
		# The sweep freezes the simulation for reproducible framing. Use
		# the production hinge timing, never a replacement screenshot prop.
		for phase: Array in [[0.0, "closed"], [.53, "partway"], [1.0, "arch"]]:
			opening.seek(phase[0])
			await _shot("wilds-hunt-" + phase[1], approach, WORLD.ViewAngle.MID)
			print("HUNT ARCH time=", phase[0], " opening=", opening.door.fraction,
					" player_blocked=", opening.blocks_feet(gate.position, 14.0))
		await _shot("wilds-hunt-side", approach + Vector2(89, 37), WORLD.ViewAngle.LOW)
		field.player.position = gate.position
		field._enter_chamber(gate)
		await _shot("wilds-hunt-court", field.player.position, WORLD.ViewAngle.LOW)
	else:
		failures += 1
		push_error("Missing a hunt chamber")


func _relief(chunk: Dictionary, cliff: bool) -> bool:
	var grid: Dictionary = chunk.grid
	var heights: PackedFloat32Array = grid.height_px
	var score := -INF
	var spot := Vector2.INF
	var w := TERRAIN.W
	for z in range(13, w - 13):
		for x in range(13, w - 13):
			var i := z * w + x
			if not grid.open[i] or grid.bridge[i]:
				continue
			if cliff and not grid.gorge[i - 4*w]:
				continue
			if not cliff and grid.height_tags[i] != 1:
				continue
			var distance := Vector2(x, z).distance_to(Vector2(w, w) * 0.5)
			var grade := maxf(absf(heights[i+4] - heights[i-4]), absf(heights[i+4*w] - heights[i-4*w]))
			var value := -distance if cliff else grade - distance * 0.42
			var at: Vector2 = grid.origin + Vector2(x+0.5,z+0.5) * TERRAIN.CELL
			if value > score and field.lab_can_walk(at, 26.0):
				score = value
				spot = at
	if not spot.is_finite():
		return false
	await _shot("wilds-cliff" if cliff else "wilds-ramp", spot, WORLD.ViewAngle.MID)
	return true


func _walkable(chunk: Dictionary, desired: Vector2) -> Vector2:
	var at: Vector2 = desired
	var score := INF
	for i in chunk.grid.open.size():
		if not chunk.grid.open[i]:
			continue
		var point: Vector2 = chunk.grid.origin + (Vector2(i % TERRAIN.W, i / TERRAIN.W) + Vector2.ONE * 0.5) * TERRAIN.CELL
		var distance := point.distance_squared_to(desired)
		if distance < score and field.lab_can_walk(point, 28.0):
			score = distance
			at = point
	return at
