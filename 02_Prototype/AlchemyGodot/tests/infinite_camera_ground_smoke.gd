extends SceneTree
## Same real Greyford movement/streaming and production HD camera, even in headless mode.
## Run with -- --migration-test; no real save is used.

const WORLD := preload("res://scripts/hd_battle_world.gd")
const LANDSCAPE := preload("res://scripts/hd_battle_landscape.gd")

var checks := 0
var failures := 0
var uncovered_before := 0
var field
var viewport: SubViewport
var world: WORLD

func _initialize() -> void:
	_run.call_deferred()

func expect(condition: bool, title: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(title)

func _run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		push_error("Terrain regression requires -- --migration-test to protect ordinary progress.")
		quit(1)
		return
	var scene := load("res://scenes/levels/greyford_01.tscn") as PackedScene
	field = scene.instantiate()
	if field.get_script() == null:
		push_error("Could not compile Greyford field script.")
		field.free()
		quit(1)
		return
	field.field_seed = 77
	root.add_child(field)
	await process_frame
	expect(field.is_infinite_field() and field.infinite_layout.active_chunks.size() == 9,
		"real Greyford stage starts with a 3x3 gameplay window")
	if failures > 0:
		quit(1)
		return
	# Keep the actual player controller active. Drive only streaming below, without enemy hits,
	# game timers, or FX competition affecting the reproducible southbound route.
	field.set_physics_process(false)
	for entry: Dictionary in field.enemies:
		entry.body.queue_free()
	field.enemies.clear()
	if is_instance_valid(field.hd_view):
		field.hd_view.queue_free()
		field.hd_view = null
		await process_frame
	field.player.locked = false
	viewport = SubViewport.new()
	viewport.name = "GroundCoverageViewport"
	viewport.own_world_3d = true
	viewport.size = Vector2i(960, 540)
	root.add_child(viewport)
	world = WORLD.new()
	viewport.add_child(world)
	world.setup(field, null)
	world.preview_environment_paused = true
	var start: Vector2 = field.player.position
	var initial_chunk: Vector2i = field.chunk_at(start)
	var last_chunk := initial_chunk
	var origin_ground_coords: Array = field.infinite_layout.active_chunks.keys()
	var crossed := 0
	var walked_frames := 0
	Input.action_press("move_down")
	for frame in 540:
		await physics_frame
		var chunk: Vector2i = field.chunk_at(field.player.position)
		var moved: bool = field.player.walked_this_frame
		walked_frames += int(moved)
		if chunk != last_chunk:
			var before: Vector2i = last_chunk
			crossed += 1
			expect(chunk.y == before.y + 1, "naturally walk south into the next chunk")
			expect(field.stream_field(), "stream the actual gameplay window after crossing")
			world.rebuild()
			expect(field.infinite_layout.active_chunks.size() == 9 and world.landscape.chunk_nodes.size() == 9,
				"only nine gameplay chunks and existing scenery cards remain active")
			expect(not field.infinite_layout.active_chunks.has(before - Vector2i(0, 1)), "rear gameplay chunk is evicted")
			last_chunk = chunk
		if frame % 24 == 0 or not moved:
			world.update_view(1.0 / 60.0)
		if chunk != initial_chunk and (frame % 36 == 0 or frame == 539):
			_check_views()
	Input.action_release("move_down")
	expect(crossed >= 2 and walked_frames > 400 and field.player.position.y - start.y > 1450.0,
		"real WASD controller walks through at least two southern boundaries")
	expect(origin_ground_coords != field.infinite_layout.active_chunks.keys(), "movement genuinely changed gameplay chunk membership")
	expect(uncovered_before > 0, "original 3x3 geometry demonstrably leaves visible areas without ground")
	# A render-only chunk must use the same ground tiles as entering it later.
	var remote: Vector2i = field.chunk_at(field.player.position) - Vector2i(0, 3)
	expect(not field.infinite_layout.active_chunks.has(remote), "terrain comparison samples outside gameplay range")
	expect(field.infinite_layout.ground_tiles(remote) == field.infinite_layout.build_chunk(remote).tiles,
		"camera-only lookup matches deterministic gameplay terrain when that chunk loads")
	if failures == 0:
		print("ALCHEMY_INFINITE_CAMERA_GROUND_PASS checks=%d walked_frames=%d crossed=%d former_uncovered=%d" %
			[checks, walked_frames, crossed, uncovered_before])
	world.queue_free()
	field.queue_free()
	await process_frame
	quit(failures)

func _check_views() -> void:
	for dimensions: Vector2i in [Vector2i(960, 540), Vector2i(1120, 480)]:
		viewport.size = dimensions
		for angle in [WORLD.ViewAngle.LOW, WORLD.ViewAngle.MID, WORLD.ViewAngle.OVERHEAD]:
			world.view_angle = angle
			world.update_view(0.0)
			var camera := world.camera
			var ground := world.landscape.streamed_ground
			var plane := ground.mesh as PlaneMesh
			var bounds := Rect2(Vector2(ground.position.x, ground.position.z) - plane.size * 0.5, plane.size)
			var physical: Rect2 = field.player.movement_bounds
			var detail := world.landscape.ground_chunk_rect
			var detail_bounds := Rect2(Vector2(detail.position * field.layout_preset.chunk_size) / 100.0,
				Vector2(detail.size * field.layout_preset.chunk_size) / 100.0)
			var covered := true
			var detailed := true
			for fy in [0.0, 0.25, 0.5, 0.75, 1.0]:
				for fx in [0.0, 0.25, 0.5, 0.75, 1.0]:
					var at := Vector2(dimensions) * Vector2(fx, fy)
					var origin := camera.project_ray_origin(at)
					var ray := camera.project_ray_normal(at)
					if ray.y >= 0.0:
						covered = false
						continue
					var hit := origin - ray * origin.y / ray.y
					var depth := -(camera.get_camera_transform().affine_inverse() * hit).z
					var xz := Vector2(hit.x, hit.z)
					covered = covered and bounds.has_point(xz) and depth < camera.far
					if not physical.has_point(xz * 100.0):
						uncovered_before += 1
					if depth <= LANDSCAPE.GROUND_DETAIL_DEPTH - 0.01:
						detailed = detailed and detail_bounds.has_point(xz)
			expect(covered, "south stream: camera footprint entirely covered at width %s, angle %s" % [dimensions, angle])
			expect(detailed, "true seeded ground detail extends beyond gameplay culling at width %s, angle %s" % [dimensions, angle])
			expect(world.landscape.chunk_nodes.size() == field.infinite_layout.active_chunks.size(),
				"extra camera ground never loads scenery or gameplay props")
