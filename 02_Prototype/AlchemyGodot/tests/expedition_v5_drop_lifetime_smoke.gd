extends SceneTree

var checks := 0
var errors := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, context: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		push_error(context)

func run() -> void:
	if not OS.get_cmdline_user_args().has("--migration-test"):
		quit(2)
		return
	var field = (load("res://scenes/levels/greyford_wilds.tscn") as PackedScene).instantiate()
	field.field_seed = 26
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	var key := Vector2i(1,0)
	var chunk: Dictionary = field._load_chunk(key)
	var target: Vector2 = chunk.start
	field.player.position = field.chunks[Vector2i.ZERO].start
	var drop: Dictionary = field.spawn_material_drop(target,"earth_core",4,false)
	field.add_pickup(target+Vector2(28,0),1)
	check(drop.wilds_expires == 30.0 and field.pickups.back().wilds_expires == 30.0,"both materials and XP begin with the 30 second field deadline")
	field._update_loot(9.0)
	field._retire_chunk(key)
	check(field.material_drops.is_empty() and field.pickups.is_empty()
		and field._remembered_drops[key].size() == 2,"retired terrain stores only drop data, not scene nodes")
	field._load_chunk(key)
	field._update_loot(4.0)
	check(field.material_drops.is_empty() and field.pickups.is_empty(),"distant preloaded chunk does not instantiate stored drops")
	field.player.position = target+Vector2(270,0)
	field._update_loot(0.0)
	check(field.material_drops.size()==1 and field.pickups.size()==1,"both drop types restore when entering their chunk")
	var restored: Dictionary = field.material_drops[0]
	check(restored.wilds_expires == 30.0 and restored.amount == 4 and restored.sprite.position == target,"age, rewards and resting position match original")
	field._update_loot(16.99)
	check(field.material_drops.size()==1 and field.pickups.size()==1,"uncollected items are still present just before the deadline")
	field._update_loot(.02)
	check(field.material_drops.is_empty() and field.pickups.is_empty() and field.xp == 0,"expiration removes visual items without granting XP or loot")
	field.spawn_material_drop(target,"earth_core",1,false)
	field._retire_chunk(key)
	field.player.position = field.chunks[Vector2i.ZERO].start
	field._update_loot(31.0)
	field._load_chunk(key)
	field.player.position = target+Vector2(270,0)
	field._update_loot(0.0)
	check(not field._remembered_drops.has(key) and field.material_drops.is_empty(),"older stored drops are pruned and do not reappear")
	for i in 25:
		field.add_pickup(target + Vector2(float(i),0),1)
	field._retire_chunk(key)
	field._load_chunk(key)
	field._update_loot(0.0)
	check(field.pickups.size() == 12 and field._remembered_drops[key].size() == 13,"a whole pile never rebuilds in one physics step")
	field._update_loot(0.0)
	field._update_loot(0.0)
	check(field.pickups.size()==25 and not field._remembered_drops.has(key),"bounded resurrection preserves every unexpired pickup")
	field._update_loot(31.0)
	# Compare a normal orb to one restored with legacy rune metadata.
	# V0.3 removed the gilded payout; both must pay the base amount once.
	var away: Vector2 = field.player.position
	field.add_pickup(away, 1)
	var start_xp: int = field.xp
	field._update_loot(.016)
	var base_xp: int = field.xp - start_xp
	check(field.pickups.is_empty() and base_xp == 1, "unmodified field pays one XP for a fresh orb")
	field.add_pickup(target, 1)
	field.pickups.back()["_qr_reward"] = 2
	field._retire_chunk(key)
	field._load_chunk(key)
	field._update_loot(0.0)
	check(field.pickups.size() == 1 and field.pickups[0].get("_qr_reward", 0) == 2,
		"legacy orb metadata survives streaming")
	field.player.position = target
	var previous_xp: int = field.xp
	field._update_loot(.016)
	check(field.pickups.is_empty() and field.xp == previous_xp + base_xp, "restored orb matches a fresh orb")
	field._update_loot(.016)
	check(field.xp == previous_xp + base_xp, "restored orb cannot pay twice")
	field.queue_free()
	await process_frame
	print("WILDS DROP LIFETIME %d/%d" % [checks-errors,checks])
	quit(int(errors != 0))
