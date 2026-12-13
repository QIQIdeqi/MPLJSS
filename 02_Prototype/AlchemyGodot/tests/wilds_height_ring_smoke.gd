extends SceneTree
## Traverse a real four-chunk loop, not four checks against theoretical edge data.
## Use --fixed-fps 60 -- --migration-test for a fast, isolated physics replay.
const C := preload("res://scripts/expedition_rebuild/terrain_chunk_v5.gd")
const S := preload("res://scripts/expedition_rebuild/terrain_surface_v5.gd")
const Art := preload("res://scripts/expedition_rebuild/scenery_v5.gd")
const Space := preload("res://scripts/expedition_rebuild/grid_space.gd")
const Route := preload("res://scripts/expedition_rebuild/route_grid_v5.gd")
const RING := [Vector2i.ZERO, Vector2i.UP, Vector2i(-1,-1), Vector2i.LEFT]
const ACTIONS := ["move_left","move_right","move_up","move_down"]
var checks := 0
var failures := 0
var coverage := {}
var turns := {}
var samples := 0
var worst_gap := 0.0
var worst_step := 0.0
var varied := 0
var mesh_samples := 0
var decks := 0
var worst_grade := 0.0
var ticks := 0
var collisions := 0
var actual_chunks: Array[Vector2i] = []
var field
var player: CharacterBody2D

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, note: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 12:
			push_error(note)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	for seed_: int in [26, -931, 701]:
		for base: Vector2i in [Vector2i.ZERO, Vector2i(3,2), Vector2i(-3,-2)]:
			verify_loop(seed_, base)
	check(turns.size() == 4 and coverage.size() >= 6, "missing rotations or terrain families")
	check(varied > 0 and decks > 0 and mesh_samples > 0, "missing differing ports, paired decks or rendered edges")
	print("RING STATIC ", checks-failures, "/", checks, " | 9 rings, 36 chunks; rotations=", turns.keys(),
		" biomes=", coverage, " varied=", varied, " profile_samples=", samples, " worst_seam_px=", worst_gap, " max_delta_per_cell=", worst_grade, " mesh_samples=", mesh_samples, " paired_bridges=", decks)
	if failures == 0:
		await walk_loop()
	print("RING TOTAL ", checks-failures, "/", checks)
	quit(int(failures > 0))

func verify_loop(seed_: int, base: Vector2i) -> void:
	var built := {}
	for offset: Vector2i in RING:
		var key := base + offset
		var chunk := C.generate(seed_, key)
		built[key] = chunk
		coverage[chunk.biome] = coverage.get(chunk.biome, 0) + 1
		turns[0 if key == Vector2i.ZERO else posmod(hash([seed_,key,"wind"]),4)] = true
		var space := Space.new()
		space.setup(chunk)
		var nav := Route.build(space, 16.0)
		var start := space.point_cell(chunk.start)
		var label := str([seed_, key, chunk.biome])
		var grid: Dictionary = chunk.grid
		if seed_ == 26 and base == Vector2i.ZERO:
			verify_mesh(chunk)
		if chunk.canyon:
			verify_decks(chunk)
		var heights: PackedFloat32Array = grid.height_px
		var grade := 0.0
		var valid_height := true
		for i in heights.size():
			if not grid.open[i]:
				continue
			valid_height = valid_height and is_finite(heights[i]) and absf(heights[i]) <= S.MAX_RELIEF_PX
			if i % C.W > 0 and grid.open[i-1]:
				grade = maxf(grade, absf(heights[i]-heights[i-1]))
			if i >= C.W and grid.open[i-C.W]:
				grade = maxf(grade, absf(heights[i]-heights[i-C.W]))
		worst_grade = maxf(worst_grade, grade)
		check(grid.elevation_version == 2 and heights.size() == C.W*C.W and valid_height and grade <= 15.0,
			"invalid production grade " + label + str(grade))
		for d: Vector2i in C.CARDINAL:
			var exit: Vector2i = chunk.seams[d].cell - d * 3
			check(not nav.get_id_path(start, exit).is_empty(), "inaccessible port " + label + str(d))
		var targets: Array = chunk.boss_candidates.duplicate()
		for site: Dictionary in chunk.sites + chunk.combat_sites:
			targets.append(site.position)
			targets.append_array(site.get("placements", []))
		for target: Vector2 in targets:
			check(not nav.get_id_path(start, space.point_cell(target)).is_empty(), "inaccessible site " + label + str(target))
	var levels := {}
	for i in range(3,-1,-1):
		var key: Vector2i = base + RING[i]
		var next: Vector2i = base + RING[(i+1)%4]
		var a: Dictionary = built[key]
		var b: Dictionary = built[next]
		var regen := C.generate(seed_, key)
		var label := str([seed_, key, next])
		check(a.grid == regen.grid and a.seams == regen.seams and a.sites == regen.sites,
			"reverse-order regeneration changed height, masks or POIs " + label)
		var direction := next - key
		var edge: Dictionary = a.seams[direction]
		var opposite: Dictionary = b.seams[-direction]
		if not edge.has("height_px") or not opposite.has("height_px"):
			check(false,"missing shared height " + label)
			continue
		levels[edge.height_px] = true
		check(edge.position == opposite.position and edge.width_cells == opposite.width_cells
			and edge.height_px == opposite.height_px and edge.token == opposite.token, "edge contract " + label)
		var tangent := Vector2(-direction.y, direction.x)
		var width := int(edge.width_cells)
		var gap := 0.0
		var grade := 0.0
		var all_walkable := true
		for column in width:
			var lateral := column - (width >> 1)
			for fraction: float in [-0.49, -0.25, 0.0, 0.25, 0.49]:
				var at: Vector2 = edge.position + tangent * (lateral + fraction) * C.CELL
				var left := at - Vector2(direction) * 0.1
				var right := at + Vector2(direction) * 0.1
				for pair: Array in [[a, left], [b, right]]:
					var p := Vector2i(((pair[1] - pair[0].grid.origin) / C.CELL).floor())
					all_walkable = all_walkable and pair[0].grid.open[p.x + p.y * C.W] != 0
				var l := S.sample_grid(a.grid, left)
				var r := S.sample_grid(b.grid, right)
				gap = maxf(gap, absf(l-r))
				grade = maxf(grade, maxf(absf(l-edge.height_px), absf(r-edge.height_px)))
				samples += 1
		worst_gap = maxf(worst_gap, gap)
		check(all_walkable and gap < .001 and grade < .001, "full aperture lip/mask " + label + str([gap, grade]))
	varied += int(levels.size() > 1)

func verify_mesh(chunk: Dictionary) -> void:
	var prep := Art.prepare_ground(chunk, 0.01)
	var verts: PackedVector3Array = prep.surface[Mesh.ARRAY_VERTEX]
	var border := C.SPAN * 0.005
	var gap := 0.0
	var sides := {}
	for point in verts:
		if not is_equal_approx(absf(point.x), border) and not is_equal_approx(absf(point.z), border):
			continue
		var at: Vector2 = Vector2(point.x,point.z) * 100.0 + chunk.grid.origin + Vector2.ONE * C.SPAN * 0.5
		gap = maxf(gap, absf(point.y*100.0 - S.sample_grid(chunk.grid, at)))
		sides[0 if is_equal_approx(point.x,border) else (1 if is_equal_approx(point.x,-border)
			else (2 if point.z > 0 else 3))] = true
		mesh_samples += 1
	check(sides.size() == 4 and gap < .002, "rendered rim deviates from actual walk height " + str([chunk.key, gap]))

func verify_decks(chunk: Dictionary) -> void:
	var levels := {}
	for mark: Dictionary in chunk.landmarks:
		if mark.has("crossing_role"):
			levels[mark.crossing_role] = S.sample_grid(chunk.grid,mark.center)
	check(levels.has("pinch") and levels.has("pullback") and levels.pinch - levels.pullback >= C.CELL,
		"narrow and broad crossing need distinct tiers " + str([chunk.seed, chunk.key, levels]))
	decks += 1

func stop_input() -> void:
	for action in ACTIONS:
		Input.action_release(action)

func walk_to(to: Vector2) -> void:
	for frame in 24:
		var delta := to - player.position
		if delta.length() < 2.6:
			return
		var d := delta.normalized()
		var weights := [-d.x, d.x, -d.y, d.y]
		for i in 4:
			if weights[i] > 0.0:
				Input.action_press(ACTIONS[i], weights[i])
			else:
				Input.action_release(ACTIONS[i])
		var before: float = field.surface_height_px(player.position)
		await physics_frame
		var after: float = field.surface_height_px(player.position)
		worst_step = maxf(worst_step, absf(before-after))
		ticks += 1
		collisions += player.get_slide_collision_count()
		var key: Vector2i = field.chunk_at(player.position)
		if actual_chunks.is_empty() or key != actual_chunks.back():
			actual_chunks.append(key)
	check(false, "player stalled " + str([player.position, to]))

func walk_loop() -> void:
	field = load("res://scenes/levels/greyford_wilds.tscn").instantiate()
	field.field_seed = 26
	field._seed_prepared = true
	root.add_child(field)
	current_scene = field
	await physics_frame
	# Keep the real player body/controller and collision world. Stop spawns and
	# schedule stream mounts explicitly so machine speed cannot select routes.
	field.set_physics_process(false)
	player = field.player
	var original: Dictionary = field.chunks[Vector2i.ZERO]
	var begin: Vector2 = original.seams[Vector2i.LEFT].position + Vector2.RIGHT * (3.5 * C.CELL)
	field.place_player_for_gate(begin)
	await physics_frame
	var heights := []
	for i in 4:
		var key: Vector2i = RING[i]
		var enter: Vector2i = RING[(i+3)%4] - key
		var leave: Vector2i = RING[(i+1)%4] - key
		stop_input()
		if i == 2:
			field._retire_chunk(Vector2i.ZERO)
			check(not field.chunks.has(Vector2i.ZERO), "first chunk not retired")
		field._load_chunk(key + leave)
		await physics_frame
		var current: Dictionary = field.chunks[key]
		var space = field._chunk_space[key]
		var nav := Route.build(space, 16.0)
		var route := nav.get_id_path(current.seams[enter].cell - enter * 3, current.seams[leave].cell - leave * 3)
		var port: Dictionary = current.seams[leave]
		heights.append(port.height_px)
		check(not route.is_empty(), "controller route blocked " + str(key))
		for cell in route:
			if failures > 0:
				break
			await walk_to(space.cell_center(cell))
		for j in range(-3, 4):
			if failures > 0:
				break
			await walk_to(port.position + Vector2(leave) * C.CELL * (j + .5))
		if failures > 0:
			break
	stop_input()
	var expected := RING.duplicate()
	expected.append(Vector2i.ZERO)
	check(actual_chunks == expected and player.position.distance_to(begin) < 2.6, "did not return to original location")
	check(field.chunks.has(Vector2i.ZERO) and field.chunks[Vector2i.ZERO].grid == original.grid, "retired surface not restored")
	check(heights.max() != heights.min() and worst_step < 3.0 and collisions == 0, "no elevation change or lip/collision")
	print("RING WALK ", actual_chunks, " exits=", heights, " ticks=", ticks, " max_frame_step_px=", worst_step,
		" collisions=", collisions, " return_error_px=", player.position.distance_to(begin))
	field.queue_free()
	for i in 5:
		await process_frame
