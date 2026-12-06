extends SceneTree
## Exercise width and valid path selection on live loaded field layouts.
const Placement := preload("res://scripts/world_events/placement.gd")
const Events := preload("res://scripts/world_events/catalog.gd")
const Levels := preload("res://levels/catalog.tres")
const EXPECTED_DISTANCES := {Events.Kind.INTERACT: 706.68, Events.Kind.SECTORS: 387.98, Events.Kind.ALTARS: 488.0}

var checks := 0
var failures := 0
var cases := 0
var seam_paths := 0

func _initialize() -> void:
	run.call_deferred()

func verify(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(detail)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	for seed: int in [77, 2026, 4211]:
		for level_id: StringName in Events.POOLS:
			var scene_path := String(Levels.find_level(level_id).scene_path)
			var field: Node2D = load(scene_path).instantiate()
			field.field_seed = seed
			field.stage_active = false
			field.process_mode = Node.PROCESS_MODE_DISABLED
			root.add_child(field)
			current_scene = field
			field.stage_active = true
			for kind: int in Events.POOLS[level_id]:
				if not Placement.has_spaced_sites(kind):
					continue
				var label := "%s/%s/%s" % [level_id, seed, Events.TITLES[kind]]
				var site := _pick_center(field, kind)
				verify(site.is_finite(), label + " has a legal central arena and wider spokes")
				if not site.is_finite():
					continue
				cases += 1
				var live = field.world_events
				field.player.position = site
				field.stream_field()
				live.offer(site)
				live.kind = kind
				live.start()
				var target_count := 2 if kind == Events.Kind.ALTARS else 3
				verify(live.state == live.State.ACTIVE and live.targets.size() == target_count, label + " starts with the full checked plan")
				var geometry_ok := true
				for i: int in live.targets.size():
					var target: Vector2 = live.targets[i]
					var chunk: Vector2i = field.chunk_at(target)
					if field.chunk_at(site) != chunk:
						seam_paths += 1
					var near := (chunk - field.chunk_at(site)).abs() as Vector2i
					geometry_ok = geometry_ok and maxi(near.x, near.y) <= 1 \
						and field.infinite_layout.active_chunks.has(chunk) and Placement.approach_clear(field, site, target)
					for j: int in range(i):
						geometry_ok = geometry_ok and absf(target.distance_to(live.targets[j]) - float(EXPECTED_DISTANCES[kind])) < 0.3
				verify(geometry_ok, label + " pairwise spacing and real loaded collision paths")
				verify(Placement.INTERACT_RING + live.USE_RADIUS < 620.0 and is_equal_approx(live.INTERACTION_SECONDS, 3.0),
					label + " all interaction spots fit inside the unchanged event bounds and reading time")
			field.queue_free()
			await process_frame
	verify(cases == 24 and seam_paths > 0, "test covers 24 real layouts, including streamed seams")
	print("WORLD_EVENT_SPACING checks=%d failures=%d placements=%d seam_paths=%d" % [checks, failures, cases, seam_paths])
	quit(int(failures != 0))

func _pick_center(field: Node2D, kind: int) -> Vector2:
	var chunk: Vector2i = field.chunk_at(field.player.position)
	var size := Vector2(field.layout_preset.chunk_size)
	var bounds := Rect2(Vector2(chunk) * size, size).grow(-180.0)
	var layout: Dictionary = field.infinite_layout.active_chunks[chunk]
	# Prefer the bottom of the usable arena so the tests regularly cover seams.
	for y: int in range(floori(bounds.end.y), ceili(bounds.position.y), -44):
		for x: int in range(ceili(bounds.position.x), floori(bounds.end.x), 44):
			var at := Vector2(x, y)
			if Placement.footprint_clear(layout, at) and Placement.clear_of_existing(field, at) \
					and not Placement.plan_sites(field, at, kind).is_empty():
				return at
	return Vector2.INF
