extends SceneTree
## Use --migration-test; no real save. Both flight and attraction are the live Field update.
const MOTION := preload("res://scripts/run/loot_motion.gd")
var checks := 0
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func expect(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("LOOT_MOTION_FAIL ", label)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(1)
		return
	var field := (load("res://scenes/levels/greyford_01.tscn") as PackedScene).instantiate()
	field.field_seed = 77
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	await physics_frame
	await physics_frame
	var origin: Vector2 = field.player.position
	field.spawn_event_reward(origin, origin + Vector2(120, 0), "dew", 0.18, 0.42, 56)
	var drop: Dictionary = field.material_drops[0]
	expect(not drop.sprite.visible and drop.sprite.position == origin, "delayed reward starts hidden at the common source")
	field._update_loot(0.12)
	expect(not drop.sprite.visible and field.run_manager.ledger.total() == 0, "standing on the origin does not collect the waiting reward")
	field._update_loot(0.25)
	expect(drop.sprite.visible and drop.height > 40 and drop.sprite.position.x > origin.x and drop.sprite.position.x < origin.x + 120,
		"reward traces a visible arc before landing")
	expect(field.run_manager.ledger.total() == 0, "within magnet range airborne still uncollectable")
	field._update_loot(0.24)
	expect(drop.sprite.position.is_equal_approx(origin + Vector2(120, 0)) and not drop.has("landing") and drop.height == 0.0, "flight ends at logical landing")
	field._update_loot(0.2)
	expect(not drop.has("magnet_speed"), "outside the short range there is no attraction")
	field.player.position = origin + Vector2(36,0)
	field._update_loot(0.07)
	expect(float(drop.get("magnet_speed", 0.0)) > 0.0 and drop.sprite.position.x < origin.x + 120 and drop.height > 0.0,
		"approach starts a visible pull without touching the item")
	expect(field.run_manager.ledger.total() == 0, "material stays uncredited until it arrives")
	var released_at: Vector2 = drop.sprite.position
	field.player.position = origin - Vector2(180, 0)
	field._update_loot(0.07)
	expect(not drop.has("magnet_speed") and drop.height == 0.0 and drop.sprite.position == released_at,
		"leaving pull range puts the reward back on the stationary path")
	field.player.position = origin + Vector2(36,0)
	for i in 45:
		field._update_loot(1.0 / 60.0)
	expect(field.run_manager.ledger.count("dew") == 1 and field.material_drops.is_empty(), "stationary nearby player receives exactly one material")

	# Exercise real 2D geometry, not a synthetic visibility callback. Remove the test wall afterward.
	var hero: Vector2 = field.player.position
	field.add_block(hero + Vector2(43,0), Vector2(10,80), false)
	var barrier: StaticBody2D = field.blocks.back()
	await physics_frame
	await physics_frame
	var coin := hero + Vector2(69,0)
	field.add_pickup(coin, 0)
	field._update_loot(0.16)
	expect(field.coins == 0 and field.pickups[0].sprite.position == coin, "solid wall blocks loot pull")
	field.blocks.erase(barrier)
	barrier.queue_free()
	await physics_frame
	await physics_frame
	field.add_pickup(hero + Vector2(0,64), 1)
	for i in 45:
		field._update_loot(1.0 / 60.0)
	expect(field.coins == 1 and field.xp == 1 and field.pickups.is_empty(), "coin and experience share short magnetic pull")

	# Pending drops serialize at their landing position, not the emitter point; revisits never replay the reward.
	var event_landing := origin + Vector2(-67,20)
	field.spawn_event_reward(origin, event_landing, "fire_powder", 0.22, 0.5, 64)
	field.player.position = Vector2(6200, -2400)
	var chunk: Vector2i = field.chunk_at(event_landing)
	# The campaign now uses V5 residency. Preloading alone cannot restore drops.
	field._retire_chunk(chunk)
	expect(field.material_drops.is_empty(), "unloading removes live flight visuals")
	expect(field._remembered_drops.has(chunk) and field._remembered_drops[chunk].size() == 1
		and field._remembered_drops[chunk][0].position == event_landing, "airborne unit is stored once at its landing point")
	field._load_chunk(chunk)
	expect(field.material_drops.is_empty(), "preloading keeps loot asleep")
	field.player.position = origin
	field._update_loot(0.0)
	expect(field.material_drops.size() == 1 and field.material_drops[0].sprite.position == event_landing
		and not field.material_drops[0].has("landing"), "revisit restores an ordinary landed pickup without replay")
	for i in 35:
		field._update_loot(1.0 / 60.0)
	expect(field.run_manager.ledger.count("fire_powder") == 1 and field.material_drops.is_empty(), "streamed drop retains exact goods")
	field.queue_free()
	await process_frame
	print("LOOT_MOTION checks=%d failures=%d" % [checks, failures])
	quit(int(failures > 0))
