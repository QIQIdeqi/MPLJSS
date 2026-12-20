extends SceneTree
## Run with --migration-test: no player save or inventory is written.

var checks: Array[Dictionary] = []
var failures := 0
const LEGACY := preload("res://tests/legacy_battle_fixture.gd")
const GATE := preload("res://tests/event_gate_fixture.gd")
const OUTPUT := "res://Evidence/FiveRegions_20261124/"

func _initialize() -> void:
	run_checks.call_deferred()

func check(ok: bool, message: String) -> void:
	checks.append({"passed": ok, "check": message})
	if not ok:
		failures += 1
		printerr("FIVE_REGION_FLOW_FAIL: " + message)

func run_checks() -> void:
	check(OS.get_cmdline_user_args().has("--migration-test"), "isolated save mode is required")
	var catalog = load("res://levels/catalog.tres")
	check(catalog.validation_errors().is_empty(), "five region catalog validates")
	var campaign: Array = catalog.selectable_levels().filter(func(e): return not e.boss_level_id.is_empty())
	check(campaign.size() == 5, "five original Boss-linked stages still selectable")
	for definition in campaign:
		for seed_value in [1,77,2026,99173]:
			var stream = load("res://scripts/infinite_field_layout.gd").new()
			stream.setup(definition.layout, seed_value, definition.level_id, definition.spawn_position)
			for coord: Vector2i in [Vector2i.ZERO,Vector2i(2,-3),Vector2i(-4,2),Vector2i(-5,-5)]:
				var generated: Dictionary = stream.build_chunk(coord)
				check(generated.error.is_empty(), "%s production palette seed %s chunk %s generates without dropping required counts" % [definition.level_id,seed_value,coord])
		var field := LEGACY.make_legacy(definition.level_id)
		field.field_seed = 77
		field.stage_active = false
		field.process_mode = Node.PROCESS_MODE_DISABLED
		root.add_child(field)
		current_scene = field
		await physics_frame
		await physics_frame
		var label := String(definition.level_id)
		check(field.startup_complete and field.startup_error.is_empty(), label + " starts with real gameplay and HUD")
		if not field.startup_complete:
			field.free()
			continue
		check(field.is_infinite_field() and not field.player.clamp_to_battle_bounds, label + " has no fixed world boundary")
		check(field.chunk_nodes.size() == 9, label + " starts with nine active chunks")
		var first: Dictionary = field.infinite_layout.active_chunks[Vector2i.ZERO].duplicate(true)
		var at: Vector2 = field.player.position
		field.add_pickup(at + Vector2(70, 0), 0)
		field.add_pickup(at + Vector2(80, 0), 1)
		field.spawn_material_drop(at + Vector2(90, 0), "dew", 2, false)
		var coins_before: int = field.coins
		var xp_before: int = field.xp
		field.player.position = Vector2(6400, 3600)
		check(field.stream_field() and field.chunk_nodes.size() == 9, label + " travels beyond the old arena and unloads distant chunks")
		check(field.pickups.is_empty() and field.material_drops.is_empty() and field.dormant_drops[Vector2i.ZERO].size() == 3, label + " stores far loot as data")
		check(field.coins == coins_before and field.xp == xp_before and field.run_manager.ledger.materials.is_empty(), label + " does not auto-collect distant loot")
		field.player.position = at
		check(field.stream_field() and field.infinite_layout.active_chunks[Vector2i.ZERO] == first, label + " revisits the identical layout")
		check(field.dormant_drops.is_empty() and field.pickups.size() == 2 and field.material_drops.size() == 1, label + " restores uncollected loot once")
		check(field.pickups[0].sprite.position.distance_to(at) >= 70.0 and field.material_drops[0].sprite.position == at + Vector2(90,0), label + " retains drop world positions")
		field.player.position = Vector2(6400,3600)
		field.stream_field()
		field.player.position = at
		field.stream_field()
		check(field.pickups.size() == 2 and field.material_drops.size() == 1, label + " does not duplicate loot on a second revisit")
		check(field.world_events != null and not field.world_events.pool.is_empty(), label + " has a regional random event pool")
		if field.field_events:
			check(field.field_events.points.size() == 1 and field.field_events.points.has(field.FIELD_EVENTS.QUICK_POINT),
				label + " retains only the quick alchemy point")
		field.player.position = Vector2(-2560, -1440)
		check(field.stream_field() and field.chunk_at(field.player.position) == Vector2i(-2,-2), label + " supports negative world coordinates")
		field.spawn_enemy()
		await physics_frame
		check(not field.enemies.is_empty(), label + " spawns its configured enemy")
		for enemy in field.enemies:
			check(enemy.hp >= 8.0, label + " uses configured health rather than shared two HP")
			# This fixture disables the scene's physics bodies; movement is exercised by the live MCP run.
			enemy.body.queue_free()
		field.enemies.clear()
		field.until_spawn = 1.0
		field.stage_active = true
		field.run_time = 600.0
		field._physics_process(0.0)
		check(not field.portal_ready, label + " elapsed combat time cannot open gate")
		check(GATE.open(field) and is_instance_valid(field.portal), label + " successful event notifications open the voluntary Boss gate")
		var portal_at: Vector2 = field.portal_position
		field.player.position += Vector2(2600, 0)
		field.stream_field()
		check(field.portal_position == portal_at, label + " keeps the opened portal in world space")
		field.hp = field.MAX_HP - 33.0
		field.coins = 13
		var handoff: Dictionary = field.capture_run()
		var next = field.prepare_stage(definition.boss_level_id, handoff)
		check(next != null and next.stage_is_boss and not next.is_infinite_field(), label + " initializes its independent finite Boss")
		if next != null:
			var boss_definition = catalog.find_level(definition.boss_level_id)
			check(next.hp == field.MAX_HP - 33.0 and next.coins == 13 and next.run_manager.run_id == field.run_manager.run_id, label + " carries health rewards and run identity to Boss")
			check(next.boss.display_name == boss_definition.boss_name and next.boss.max_hp > 0.0, label + " selects corresponding Boss profile")
			next.free()
		field.free()
		await process_frame
	await check_patrol(catalog)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT))
	var report := FileAccess.open(OUTPUT + "flow.json", FileAccess.WRITE)
	report.store_string(JSON.stringify({"checks": checks, "failures": failures}, "\t"))
	report.close()
	print("FIVE_REGION_FLOW_%s checks=%d failures=%d" % ["PASS" if failures == 0 else "FAIL", checks.size(), failures])
	quit(0 if failures == 0 else 1)


func check_patrol(catalog: Resource) -> void:
	var entry = catalog.find_level(&"patrol_c02")
	check(entry != null and entry.boss_level_id.is_empty(), "patrol is intentionally not a Boss-linked campaign stage")
	if not entry: return
	var field: Node2D = (load(entry.scene_path) as PackedScene).instantiate()
	field.field_seed = 77
	field.stage_active = false
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	current_scene = field
	field.stage_active = true
	var events: Variant = field.world_events
	var c = events.C
	# Event result fixture drives the real runtime/progression path rather than
	# pretending Patrol produces a Boss gate.
	for key in [Vector2i.ZERO, Vector2i.RIGHT]:
		var site := GATE.clear_center(field, key, events.Placement.INTERACT_ARENA)
		check(site.is_finite(), "patrol finds a legal investigation socket")
		if not site.is_finite():
			field.queue_free()
			return
		field.player.position = site
		events.offer(site)
		check(events.kind == (c.Kind.INTERACT if key == Vector2i.ZERO else c.Kind.WAVES), "patrol offers investigation then a rescue fight")
		check(events.interact(), "patrol accepts the player interaction at the marked site")
		var direct := field.find_child("NoDrop", true, false) as Button
		if is_instance_valid(direct):
			check(paused, "first patrol encounter offers the optional assay")
			direct.pressed.emit()
			await process_frame
		check(events.state == events.State.ACTIVE, "patrol encounter starts after direct action")
		events.finish(true, "fixture: successful investigation")
		if key == Vector2i.ZERO:
			events.tick(5.1)
			check(not field.patrol_safe() and not field.ended, "one cleared site does not finish patrol")
	check(field.patrol_safe() and not field.portal_ready and not field.ended, "two cleared sites give the rescue beat, not a Boss gate")
	events.tick(5.1)
	check(field.ended and field.run_victory and not field.portal_ready, "patrol rescues the captain through delayed success settlement")
	field.queue_free()
	await process_frame
