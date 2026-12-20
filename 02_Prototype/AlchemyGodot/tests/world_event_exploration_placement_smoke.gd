extends SceneTree
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
const P := preload("res://scripts/world_events/placement.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func run() -> void:
	var field := LEGACY.make_legacy()
	field.field_seed = 77
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	if field.hd_view == null:
		field.hd_view = field.HD_BATTLE.new()
		field.add_child(field.hd_view)
		field.hd_view.attach(field)
	await process_frame
	var world = field.hd_view.world_view
	var encounter = field.world_events
	var home: Vector2 = field.player.position
	for angle in 3:
		world.view_angle = angle
		world.update_view(0.0)
		check(not P.outside_camera(field, home), "hero footprint is in view for camera %d" % angle)
		var candidate := Vector2.INF
		for direction: Vector2 in [Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.DOWN]:
			candidate = P.choose(field, direction, {}, encounter.rng, P.ARENA, encounter.visited_cells)
			if candidate.is_finite():
				break
		check(candidate.is_finite(), "an offscreen site can be found with camera %d" % angle)
		if candidate.is_finite():
			var layout: Dictionary = field.infinite_layout.active_chunks[field.chunk_at(candidate)]
			check(P.outside_camera(field, candidate) and P.footprint_clear(layout, candidate) and P.is_unvisited(encounter.visited_cells, candidate),
				"chosen site is offscreen, clear, and unvisited")
			var cell := P.visit_cell(candidate)
			encounter.visited_cells[cell] = true
			check(not P.is_unvisited(encounter.visited_cells, candidate + Vector2(10, 0)), "returning near a walked cell cannot create a new offer")
			encounter.visited_cells.erase(cell)
	# Previously visited ground must remain excluded even across a checkpoint.
	var sampled: Vector2 = home + Vector2(-375, -250)
	field.player.position = sampled
	encounter.tick(0.0)
	var checkpoint: Dictionary = encounter.checkpoint()
	encounter.visited_cells.clear()
	encounter.restore_checkpoint(checkpoint)
	check(not P.is_unvisited(encounter.visited_cells, sampled), "the walk trail survives quick alchemy checkpoint restore")
	field.player.position = home
	for cy in range(-12, 13):
		for cx in range(-12, 13):
			encounter.visited_cells[P.visit_cell(home) + Vector2i(cx, cy)] = true
	encounter.walked = encounter.distance_due + 1.0
	encounter.retry_seconds = 0.0
	encounter.heading = Vector2.RIGHT
	encounter.last_position = home - Vector2(5, 0)
	field.player.walked_this_frame = true
	var pending: int = encounter.peek_next_kind()
	var pending_state: Dictionary = encounter.karma_draw.checkpoint()
	encounter.tick(0.016)
	check(encounter.state == encounter.State.NONE and encounter.retry_seconds > 0.0 and encounter.walked >= encounter.distance_due,
		"fully explored surroundings postpone without forcing a spawn or discarding walking progress")
	check(encounter.peek_next_kind() == pending and encounter.karma_draw.checkpoint() == pending_state,
		"failed search does not reroll the event kind or alter its drought history")
	var saved_pending: Dictionary = encounter.checkpoint()
	encounter.restore_checkpoint(saved_pending)
	check(encounter.peek_next_kind() == pending and encounter.karma_draw.checkpoint() == pending_state,
		"pending event and drought history survive the runtime checkpoint")
	field.queue_free()
	await process_frame
	print("WORLD_EVENT_EXPLORATION_PLACEMENT checks=%d failures=%d" % [checks, failures])
	quit(0 if failures == 0 else 1)
