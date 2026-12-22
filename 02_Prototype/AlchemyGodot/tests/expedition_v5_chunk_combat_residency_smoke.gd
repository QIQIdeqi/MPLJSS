extends SceneTree
## Actual Wilds scene: chase across a seam, permanently retire on exit.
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
	field.camera.make_current()
	field.update_camera(0.0)
	field.camera.force_update_scroll()
	enc.sync_active_chunk(HOME)
	var old_pulse: Dictionary = enc._groups[enc._pulse_ids[HOME]]
	var ambient: Dictionary = enc._spawn(old_pulse, old_side, ENEMY.Kind.SKELETON, false, false, 0)
	var authored_id: String = enc._chunk_groups[HOME][0]
	var authored: Dictionary = enc._groups[authored_id]
	authored.state = "active"
	authored.alive = 1
	var survivor: Dictionary = enc._spawn(authored, old_side, ENEMY.Kind.SKELETON, false, false, 0)
	# A visible mob far outside its original camp must face the player.
	survivor.expedition_area = Rect2(new_side - Vector2(1250,50),Vector2(100,100))
	var goal: Vector2 = field._terrain_enemy_goal(survivor,new_side)
	check(goal.x > old_side.x, "the next step goes toward player, not to the old camp")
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
	field.update_camera(0.0)
	field.camera.force_update_scroll()
	enc.advance(1.0/60.0)
	check(not field.enemies.has(ambient) and not field.enemies.has(other) and not field.enemies.has(survivor),
		"offscreen windups and authored units retire immediately")
	check([ambient,other,survivor].all(func(m): return m.body.parked and not m.body.visible and m.body.collision_layer == 0 and m.body.collision_mask == 0 and not m.body.can_process()),
		"old actors cannot finish attacks or walk home")
	check(field.web_shots.size() == 1, "already released stone stays in flight")
	check(authored.alive == 0 and authored.state != "active" and not enc._sleeping_members.has(HOME),
		"despawn leaves no sleeping camp or stuck elite slot")
	check(field.xp == xp_before and field.kills == kills_before and field.pickups.size() == pickups_before
		and field.material_drops.size() == drops_before, "leaving screen grants no rewards")
	field.player.position = old_side
	field.update_camera(0.0)
	field.camera.force_update_scroll()
	enc.advance(1.0/60.0)
	check(residents(enc,authored_id).is_empty(), "crossing back never revives the old actor")
	field.player.position = distant
	field._retire_chunk(HOME)
	field._load_chunk(HOME)
	field.player.position = old_side
	enc.advance(1.0/60.0)
	check(residents(enc, authored_id).is_empty(), "no restoration from sleeping group on reload")

	var rt = field.world_events
	field.player.position = home.sites[0].position
	rt.tick(0.0)
	check(rt.interact() and rt.state == rt.State.ACTIVE and not rt.mobs().is_empty(), "real F launches a World Event group")
	field.update_camera(0.0)
	field.camera.force_update_scroll()
	var target: Dictionary = rt.mobs()[0]
	target.body.position = field.player.position
	target.hp = 2.25
	var role: String = target.event_role
	var quota: int = rt.mobs(role).size()
	enc._cull_outside_view(HOME)
	target.body.position = distant
	enc._cull_outside_view(HOME)
	check(not field.enemies.has(target) and target.body.parked and not target.body.visible and not target.body.can_process(), "offscreen event actor is retired")
	check(rt.mobs(role).size() == quota and rt.mobs(role).any(func(m): return m.hp == 2.25 and m.has("spawn_grace_left"))
		and rt.kill_count == 0 and rt.state == rt.State.ACTIVE, "an event keeps its remaining HP and kill requirement")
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
