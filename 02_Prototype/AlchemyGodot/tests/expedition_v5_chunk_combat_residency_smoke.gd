extends SceneTree
## Actual Wilds scene: seam combat continuity, then safe disengagement.
const WILDS := "res://scenes/levels/greyford_wilds.tscn"
const ENEMY := preload("res://scripts/field_enemy.gd")
const HOME := Vector2i.ZERO
const EAST := Vector2i(1, 0)
var checks := 0
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error("WILDS_COMBAT_RESIDENCY: " + detail)


func run() -> void:
	var field = (load(WILDS) as PackedScene).instantiate()
	field.field_seed = 26
	field.stage_active = false
	root.add_child(field)
	current_scene = field
	field.set_physics_process(false)
	field.player.set_physics_process(false)
	field.stage_active = true
	var enc = field.encounter
	var home: Dictionary = field.chunks[HOME]
	var east: Dictionary = field._load_chunk(EAST)
	var seam := Vector2.INF
	var edge: Rect2 = home.bounds
	for y in range(18, floori(edge.size.y), 6):
		var a := Vector2(edge.end.x, edge.position.y + y)
		if field.lab_can_walk(a - Vector2(20,0), 10.0) and field.lab_can_walk(a + Vector2(20,0), 10.0):
			seam = a
			break
	check(seam.is_finite() and not east.is_empty(), "real adjacent chunks have a traversable seam")
	if not seam.is_finite():
		quit(1)
		return
	var old_side := seam - Vector2(20, 0)
	var new_side := seam + Vector2(20, 0)
	field.player.position = old_side
	enc.sync_active_chunk(HOME)
	var old_pulse: Dictionary = enc._groups[enc._pulse_ids[HOME]]
	var ambient: Dictionary = enc._spawn(old_pulse, old_side, ENEMY.Kind.SKELETON, false, false, 0)
	var authored_id: String = enc._chunk_groups[HOME][0]
	var authored: Dictionary = enc._groups[authored_id]
	authored.state = "active"
	authored.alive = 1
	var survivor: Dictionary = enc._spawn(authored, authored.center, ENEMY.Kind.SKELETON, false, false, 0)
	survivor.hp = 3.25
	var other: Dictionary = field.add_enemy_at(field.enemy_config.row_for_kind(ENEMY.Kind.SPIDER), old_side)
	field.fire_stone(field.actors.to_global(old_side), Vector2.RIGHT, ENEMY.Kind.SPIDER, 1.0, other.body)
	var xp_before: int = field.xp
	var kills_before: int = field.kills
	var pickups_before: int = field.pickups.size()
	var drops_before: int = field.material_drops.size()
	field.player.position = new_side
	enc.advance(1.0/60.0)
	check(field.chunks.has(HOME) and field.chunks.has(EAST) and old_side.distance_to(new_side) < 1050.0,
		"combat can retire while both terrain chunks and nearby structures stay loaded")
	check(field.enemies.has(ambient) and not ambient.body.is_queued_for_deletion() and ambient.body.visible,
		"an enemy in range keeps chasing across the seam")
	check(field.enemies.has(other) and field.web_shots.size() == 1,
		"ongoing hostile projectiles are not deleted on crossing")
	var held_tiles: Array[Vector2i] = [EAST]
	enc.keep_combat_tiles(held_tiles)
	check(HOME in held_tiles, "combat leases the terrain underneath live actors")
	var distant := Vector2((east.bounds as Rect2).end.x - 180.0, new_side.y)
	ambient.body.begin_windup(field.player.global_position)
	other.body.begin_windup(field.player.global_position)
	field.player.position = distant
	other.body.remaining = .02
	enc.advance(.50)
	other.body.advance(.03, field.player.global_position, field.hurt.bind(other.body), field.fire_stone.bind(other.body))
	check(other.body.state == ENEMY.State.STRIKE and field.web_shots.size() == 2 and field.web_shots[1].stone,
		"outgoing bird still commits its actual attack and emits its stone")
	other.body.advance(other.body.remaining + .02, field.player.global_position,
		field.hurt.bind(other.body), field.fire_stone.bind(other.body))
	check(other.body.state == ENEMY.State.RECOVER, "the same attack reaches its real recovery state")

	enc.advance(.50)
	check(field.enemies.has(ambient) and field.enemies.has(other),
		"windup and recovery are preserved even after leaving pursuit range")
	check(not field.enemies.has(survivor) and survivor.body.is_queued_for_deletion() and authored.state == "active",
		"authored survivor leaves only after losing the player, without marking pack cleared")
	ambient.body.interrupt_windup(ambient.body.attack_token, .01)
	ambient.body.advance(.02, field.player.global_position, field.hurt.bind(ambient.body), Callable())
	other.body.advance(other.body.remaining + .02, field.player.global_position,
		field.hurt.bind(other.body), field.fire_stone.bind(other.body))
	enc.advance(.1)
	check(field.enemies.has(ambient) and ambient.has("wilds_disengaged_at"),
		"finished attacks transition into a short disengage grace")
	field.player.position = new_side
	enc.advance(.1)
	check(field.enemies.has(ambient) and not ambient.has("wilds_disengaged_at"),
		"returning during the grace window resumes the chase")
	field.player.position = distant
	enc.advance(.1)
	enc.advance(.5)
	check(not field.enemies.has(ambient) and not field.enemies.has(other),
		"only now-finished, distant actors are retired")
	check(field.xp == xp_before and field.kills == kills_before and field.pickups.size() == pickups_before
		and field.material_drops.size() == drops_before, "unloading neither awards a kill nor produces a reward")
	field.player.position = old_side
	enc.advance(1.0/60.0)
	var resumed := residents(enc, authored_id)
	check(resumed.size() == 1 and is_equal_approx(resumed[0].hp, 3.25) and authored.alive == 1,
		"return restores exactly the wounded survivor, not a fresh wave")
	field.player.position = distant
	enc.advance(.1)
	enc.advance(.5)
	field._retire_chunk(HOME)
	field._load_chunk(HOME)
	check(residents(enc, authored_id).is_empty(), "geometry prefetch alone cannot respawn off-chunk combat")
	field.player.position = old_side
	enc.advance(1.0/60.0)
	resumed = residents(enc, authored_id)
	check(resumed.size() == 1 and is_equal_approx(resumed[0].hp, 3.25),
		"retire/reload keeps the defeated/remaining split and wounded HP")

	var rt = field.world_events
	field.player.position = home.sites[0].position
	rt.tick(0.0)
	check(rt.interact() and rt.state == rt.State.ACTIVE and not rt.mobs().is_empty(), "real F launches a World Event group")
	var event_mobs: Array = rt.mobs()
	var old_id: String = rt._current.id
	enc.sync_active_chunk(EAST)
	check(rt.state == rt.State.ACTIVE and rt.mobs().size() == event_mobs.size(),
		"changing the streamed key cannot complete or cancel an in-range event")
	field.player.position = distant
	rt.tick(.01)
	check(rt.state == rt.State.RESULT and rt.result == "已离开事件范围" and rt.mobs().is_empty() and not rt._spent.has(old_id)
		and event_mobs.all(func(e: Dictionary) -> bool: return not field.enemies.has(e)),
		"departed event rolls back cleanly instead of forgetting a required mob")
	field.player.position = home.sites[0].position
	enc.advance(1.0/60.0)
	rt.tick(4.0)
	check(rt.interact() and rt.state == rt.State.ACTIVE and not rt.mobs().is_empty() and rt.waves == 1,
		"same event can reopen with a complete first wave after crossing back")
	rt.finish(false, "测试结束")
	enc.suspend_surface()
	check(residents(enc, authored_id).is_empty(), "surface can hibernate on boarding the separate arena")
	field.queue_free()
	await process_frame
	print("WILDS COMBAT RESIDENCY %d/%d" % [checks - failures, checks])
	quit(int(failures != 0))


func residents(enc, group: String) -> Array[Dictionary]:
	return enc.owned_enemies.filter(func(e: Dictionary) -> bool: return e.expedition_group == group)
