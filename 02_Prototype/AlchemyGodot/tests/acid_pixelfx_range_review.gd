extends SceneTree

# --fixed-fps 60 --script res://tests/acid_pixelfx_range_review.gd -- --migration-test [--frames=<dir>]
const STAGE := "res://scenes/skill_test_stage.tscn"
const HD_VIEW := preload("res://scripts/hd_battle_view.gd")
const RADIUS := {1: 102.4, 3: 115.2, 5: 128.0}
const STEP := 1.0 / 60.0
const EDGE_OFFSET := 3.0

var stage
var world
var runtime: SkillRuntime
var capture_dir := ""
var failed := false
var frame := 0
var first_hit := -1
var hits: Array[int] = []

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.has("--migration-test"):
		push_error("Use -- --migration-test for isolated range checks")
		quit(1)
		return
	for arg in args:
		if arg.begins_with("--frames="):
			capture_dir = arg.trim_prefix("--frames=")
	if not capture_dir.is_empty() and (DisplayServer.get_name() == "headless" or DirAccess.make_dir_recursive_absolute(capture_dir) != OK):
		push_error("Captures require a renderer and a writable directory")
		quit(1)
		return
	var packed: PackedScene = load(STAGE)
	stage = packed.instantiate()
	stage.field_seed = 22147
	stage.start_in_legacy_demo = true
	root.add_child(stage)
	stage.set_physics_process(false)
	stage.player.set_physics_process(false)
	if not is_instance_valid(stage.hd_view):
		stage.hd_view = HD_VIEW.new()
		stage.add_child(stage.hd_view)
		stage.hd_view.attach(stage)
	world = stage.hd_view.world_view
	world.attack_effects.child_entered_tree.connect(_observe_damage)
	stage.toggle_test_skill(&"sk_corrosive_flask")
	await process_frame
	for rank: int in [1, 3, 5]:
		await _trial(rank, false, true)
	for rank: int in [1, 5]:
		await _trial(rank, false, false)
	await _trial(5, true, true)
	stage.queue_free()
	await process_frame
	print("PIXELFX_RANGE_%s" % ("FAIL" if failed else "PASS"))
	quit(1 if failed else 0)

func _observe_damage(node: Node) -> void:
	if not node is Label3D:
		return
	var point := Vector2(node.position.x, node.position.z) / float(world.UNITS_PER_PIXEL)
	for i in hits.size():
		if point.distance_to(stage.enemies[i].body.position) < 0.1:
			hits[i] += 1
			if first_hit < 0:
				first_hit = frame
			return
	_check(false, "Damage number did not match a practice target")

func _trial(rank: int, split: bool, boundary_probes: bool) -> void:
	stage.set_test_dummy_count(3 if boundary_probes and not split else 5)
	stage.set_test_skill_level(&"sk_corrosive_flask", rank)
	stage.set_test_rune("split" if split else "initial")
	runtime = stage.test_skills().runtime_for(&"sk_corrosive_flask")
	if split:
		stage.enemies[0].body.position = stage.player.position + Vector2(112, -122)
		stage.enemies[1].body.position = stage.player.position + Vector2(120, 124)
		for i in range(2, stage.enemies.size()):
			stage.enemies[i].body.position = stage.player.position + Vector2(600, 124 + i * 4)
	hits.resize(stage.test_dummy_count)
	hits.fill(0)
	first_hit = -1
	runtime.cooldown_left = 0.0
	var radius := float(RADIUS[rank]) * (0.8 if split else 1.0)
	var centers: Dictionary[int, Vector2] = {}
	var placed := false
	for i in 320:
		frame = i + 1
		stage._physics_process(STEP)
		runtime.cooldown_left = 999.0
		for fx in world.attack_effects.get_children():
			if fx.is_queued_for_deletion() or fx.get_meta("event", "") != "zone_start":
				continue
			var side: int = fx.split_side
			if centers.has(side):
				continue
			centers[side] = fx.state.pos
			_check(is_equal_approx(fx.state.radius, radius), "Gameplay radius mismatch at level %d" % rank)
			var floor_mesh := fx.get_node_or_null("PixelFXRangePool") as MeshInstance3D
			if floor_mesh == null or not floor_mesh.mesh is QuadMesh:
				_check(false, "Missing PixelFX ground quad")
				continue
			var quad := floor_mesh.mesh as QuadMesh
			var basis := floor_mesh.global_basis
			var diameter := 2.0 * radius * float(world.UNITS_PER_PIXEL)
			_check(is_equal_approx(quad.size.x * basis.x.length(), diameter) and is_equal_approx(quad.size.y * basis.y.length(), diameter), "Ground effect must cover the full gameplay diameter on both axes")
			_check(absf(basis.z.normalized().dot(Vector3.UP)) > 0.999, "Pool must lie flat on the ground")
			var center3: Vector3 = world.world_at(centers[side])
			_check(Vector2(center3.x, center3.z).distance_to(Vector2(floor_mesh.global_position.x, floor_mesh.global_position.z)) < 0.001, "Pool is displaced from the damage center")
		if boundary_probes and not placed and centers.size() == (2 if split else 1):
			_check(first_hit == -1, "Place edge probes before the first damage tick")
			_place_probes(centers, radius, split)
			placed = true
		if capture_dir.is_empty():
			await process_frame
		else:
			await RenderingServer.frame_post_draw
			if not boundary_probes and first_hit >= 0 and frame == first_hit + 4:
				_capture(rank, centers[0], radius)
		if stage.test_skills().active.is_empty():
			break
	_check(stage.test_skills().active.is_empty(), "Single throw must finish")
	_check(centers.size() == (2 if split else 1) and (placed or not boundary_probes), "Missing genuine zone event")
	var ticks := 7 if rank == 5 else 6
	var expected := [ticks, ticks, 0]
	if split:
		expected = [ticks, 0, ticks, 0, 0]
	elif not boundary_probes:
		expected = [ticks, ticks, ticks, ticks if rank == 5 else 0, 0]
	_check(hits == expected, "Unexpected damage counts: %s vs %s" % [hits, expected])
	print("PIXELFX_RANGE_TRIAL level=%d split=%s probes=%s radius=%.2f centers=%s hits=%s" % [rank, split, boundary_probes, radius, centers, hits])

func _place_probes(centers: Dictionary[int, Vector2], radius: float, split: bool) -> void:
	if not split:
		stage.enemies[1].body.position = centers[0] + Vector2.UP * (radius - EDGE_OFFSET)
		stage.enemies[2].body.position = centers[0] + Vector2.DOWN * (radius + EDGE_OFFSET)
		return
	# Place each pair beyond the overlap so only its own split pool can reach it.
	var outward := centers[1].direction_to(centers[-1])
	_check(not outward.is_zero_approx(), "Expected separate split centers")
	stage.enemies[0].body.position = centers[-1] + outward * (radius - EDGE_OFFSET)
	stage.enemies[1].body.position = centers[-1] + outward * (radius + EDGE_OFFSET)
	stage.enemies[2].body.position = centers[1] - outward * (radius - EDGE_OFFSET)
	stage.enemies[3].body.position = centers[1] - outward * (radius + EDGE_OFFSET)
	stage.enemies[4].body.position = centers[1] + outward.orthogonal() * (2.0 * radius)

func _capture(rank: int, center: Vector2, radius: float) -> void:
	var image: Image = world.get_viewport().get_texture().get_image()
	var focus: Vector2 = stage.player.position + Vector2(128, 0)
	var rect := Rect2i(Vector2i(world.screen_at(focus)) - Vector2i(318, 208), Vector2i(636, 376))
	var path := "%s/five_lv%d" % [capture_dir, rank]
	_check(image.get_region(rect).save_png(path + ".png") == OK, "Could not save capture")
	var feet: Array = []
	var boundary: Array = []
	for enemy in stage.enemies:
		feet.append(_image_xy(enemy.body.position, rect))
	for n in 96:
		boundary.append(_image_xy(center + Vector2.from_angle(TAU * n / 96.0) * radius, rect))
	var meta := FileAccess.open(path + ".json", FileAccess.WRITE)
	_check(meta != null, "Could not save capture geometry")
	if meta:
		meta.store_string(JSON.stringify({"feet": feet, "boundary": boundary, "hits": hits, "frame": frame, "radius": radius}))

func _image_xy(point: Vector2, rect: Rect2i) -> Array:
	var position := Vector2i(world.screen_at(point)) - rect.position
	return [position.x, position.y]

func _check(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error("PIXELFX_RANGE_FAIL: " + message)
