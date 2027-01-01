extends SceneTree
## Controlled kills in the actual campaign scene. Only movement and the
## clock are scripted. Damage, death, drops, pickup and settlement are live.
const CATALOG := preload("res://levels/catalog.tres")
const MATERIALS := preload("res://data/materials/material_data.gd")
var errors := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if not ok:
		errors += 1
		if errors < 5:
			printerr("LOOT_FIELD_FAIL ", label)


func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var scene := load(CATALOG.find_level(&"greyford_01").scene_path) as PackedScene
	var field := scene.instantiate()
	field.field_seed = 77
	field.stage_active = false
	field.process_mode = Node.PROCESS_MODE_DISABLED
	root.add_child(field)
	current_scene = field
	if not field.startup_complete or not field.has_method("is_campaign_stream"):
		printerr("LOOT_FIELD_FAIL startup ", field.startup_error)
		field.free()
		quit(1)
		return
	var expected := {}
	var generated := Vector2i.ZERO
	var start_coins := int(field.save.get_value("village", "coins", 0))
	var initial: Dictionary = field.profile_store.material_inventory.duplicate()
	var rows: Array = field.enemy_config.rows
	var hero: Vector2 = field.player.position
	# Slow build, 100 lethal hits in 15 minutes. Force all physical loot
	# to be in reach without changing the live magnet or ledger.
	for i in 100:
		field.run_time = 4.5 + i * 9.0
		var entry: Dictionary = field.add_enemy_at(rows[i % rows.size()], hero, 1.0, true)
		if entry.is_empty():
			check(false, "enemy unavailable")
			break
		if i in [20,40,60,80]:
			entry.elite = true
			entry.expedition_elite = true
		field.damage_enemy(entry, 1.0)
		check(field.pickups.is_empty() and field.material_drops.is_empty(), "nonlethal hit pays nothing")
		field.damage_enemy(entry, 100000.0)
		field.damage_enemy(entry, 100000.0)
		check(field.kills == i + 1, "one enemy can be defeated only once")
		var xp := 0
		for pickup: Dictionary in field.pickups:
			if pickup.kind == 0:
				generated.y += 1
			else:
				xp += 1
		check(xp == 1, "every kill still yields XP")
		for item: Dictionary in field.material_drops:
			check(item.material_id in MATERIALS.ids() and item.amount == 1, "ordinary skill ingredient")
			expected[item.material_id] = int(expected.get(item.material_id,0)) + 1
			generated.x += 1
		field._update_loot(0.05)
		check(field.coins == generated.y and field.run_manager.ledger.summary() == expected,
			"pickup ledger matches emitted items at kill %d" % (i+1))
		if i == 49:
			var checkpoint: Dictionary = field.capture_run()
			field.loot_budget = field.RUN_LOOT.new()
			field.restore_run(checkpoint)
			check(field.loot_budget.snapshot() == checkpoint.loot_budget, "field restores payout schedule")
	check(generated.x >= 30 and generated.x <= 50 and generated.y >= 200 and generated.y <= 300,
		"physical drop amounts in range")
	check(field.settle_run() and field.settle_run(), "settlement is idempotent")
	check(int(field.save.get_value("village", "coins", 0)) == start_coins + generated.y, "village gold paid once")
	for id: String in expected:
		check(field.profile_store.material_count(id) == int(initial.get(id,0)) + expected[id], "village material paid once " + id)
	print("LOOT_FIELD_","PASS" if errors == 0 else "FAIL"," errors=",errors," kills=",field.kills,
		" generated=",generated," collected=",field.run_manager.ledger.total(),"/",field.coins)
	field.free()
	await process_frame
	quit(0 if errors == 0 else 1)
